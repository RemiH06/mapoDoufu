"""Precios de gasolina y diésel por estado, de los reportes de las estaciones a la CRE
(sesión 29i). Ver docs/fuentes/combustible.md.

La CRE publica dos XML nacionales sin llave (Acuerdo A/041/2018): el padrón de
estaciones con su punto y el último precio que reportó cada una. El código de lectura
viene de Gaiarda (`gaiarda/fuentes/cre/api.py`). Se guardan la mediana y los cuartiles
por estado y producto, no cada estación: la logística solo necesita "cuánto cuesta el
litro por aquí", y un cuartil dice cuánto varía.
"""

from __future__ import annotations

import statistics
import xml.etree.ElementTree as ET
from datetime import date

import httpx
from psycopg_pool import AsyncConnectionPool

ESTACIONES_URL = "https://publicacionexterna.azurewebsites.net/publicaciones/places"
PRECIOS_URL = "https://publicacionexterna.azurewebsites.net/publicaciones/prices"
PRODUCTOS = ("regular", "premium", "diesel")
# Precios fuera de esto son errores de captura (0, 2.5, 245): el litro anda en 20 a 30.
RANGO_VALIDO = (10.0, 60.0)
FUENTE = "CRE, precios al público reportados por las estaciones de servicio"


class ArchivoInvalido(Exception):
    pass


def leer_estaciones(xml: bytes) -> dict[str, tuple[float, float]]:
    """place_id -> (lon, lat). Las estaciones sin punto (permisos nuevos) no entran."""
    salida = {}
    for place in ET.fromstring(xml).findall("place"):
        try:
            salida[place.get("place_id", "")] = (float(place.findtext("location/x")), float(place.findtext("location/y")))
        except (TypeError, ValueError):
            continue
    return salida


def leer_precios(xml: bytes) -> dict[str, dict[str, float]]:
    """place_id -> {producto: precio}, solo los que caen en `RANGO_VALIDO`."""
    salida = {}
    for place in ET.fromstring(xml).findall("place"):
        precios = {}
        for gp in place.findall("gas_price"):
            try:
                valor = float(gp.text)
            except (TypeError, ValueError):
                continue
            if gp.get("type") in PRODUCTOS and RANGO_VALIDO[0] <= valor <= RANGO_VALIDO[1]:
                precios[gp.get("type")] = valor
        if precios:
            salida[place.get("place_id", "")] = precios
    return salida


def _resumen(valores: list[float]) -> dict:
    valores = sorted(valores)
    q = statistics.quantiles(valores, n=4) if len(valores) >= 4 else [valores[0], statistics.median(valores), valores[-1]]
    return {"mediana": round(statistics.median(valores), 2), "p25": round(q[0], 2), "p75": round(q[2], 2),
            "estaciones": len(valores)}


async def bajar() -> tuple[bytes, bytes]:
    async with httpx.AsyncClient(timeout=120, headers={"User-Agent": "mapo-core"}) as cliente:
        estaciones = await cliente.get(ESTACIONES_URL)
        precios = await cliente.get(PRECIOS_URL)
    estaciones.raise_for_status()
    precios.raise_for_status()
    return estaciones.content, precios.content


async def cargar(pool: AsyncConnectionPool, xml_estaciones: bytes, xml_precios: bytes, fecha: date) -> dict:
    """Une estaciones y precios por place_id, ubica cada estación en su estado y guarda
    mediana y cuartiles por estado y producto, más el nacional (`cve_ent` = '00')."""
    estaciones = leer_estaciones(xml_estaciones)
    precios = leer_precios(xml_precios)
    unidas = [(pid, *estaciones[pid], p) for pid, p in precios.items() if pid in estaciones]
    if len(unidas) < 5_000:
        raise ArchivoInvalido(f"solo {len(unidas)} estaciones con punto y precio: la CRE publica más de 12,000")

    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("CREATE TEMP TABLE est (pid text, lon float8, lat float8) ON COMMIT DROP")
            async with conn.cursor() as cur:
                async with cur.copy("COPY est (pid, lon, lat) FROM STDIN") as copia:
                    for pid, lon, lat, _ in unidas:
                        await copia.write_row([pid, lon, lat])
            cursor = await conn.execute(
                """SELECT est.pid, e.cve_ent FROM est JOIN entidades e
                     ON e.geom && ST_SetSRID(ST_MakePoint(est.lon, est.lat), 4326)
                    AND ST_Intersects(e.geom, ST_SetSRID(ST_MakePoint(est.lon, est.lat), 4326))""")
            estado_de = dict(await cursor.fetchall())

            por_estado: dict[tuple[str, str], list[float]] = {}
            for pid, _lon, _lat, p in unidas:
                for producto, valor in p.items():
                    por_estado.setdefault(("00", producto), []).append(valor)
                    if pid in estado_de:
                        por_estado.setdefault((estado_de[pid], producto), []).append(valor)

            await conn.execute("DELETE FROM fuente_combustible_precios")
            async with conn.cursor() as cur:
                await cur.executemany(
                    """INSERT INTO fuente_combustible_precios (cve_ent, producto, mediana, p25, p75, estaciones, fecha)
                       VALUES (%(cve_ent)s, %(producto)s, %(mediana)s, %(p25)s, %(p75)s, %(estaciones)s, %(fecha)s)""",
                    [{"cve_ent": e, "producto": pr, "fecha": fecha, **_resumen(v)} for (e, pr), v in por_estado.items()])
    nacional = {pr: _resumen(v)["mediana"] for (e, pr), v in por_estado.items() if e == "00"}
    return {"estaciones_con_precio": len(precios), "con_punto": len(unidas), "ubicadas_en_estado": len(estado_de),
            "estados": len({e for e, _ in por_estado} - {"00"}), "mediana_nacional": nacional, "fecha": str(fecha)}


async def precio(conn, lon: float, lat: float, producto: str) -> dict | None:
    """El precio del estado donde cae el punto, o el nacional si el estado no tiene
    estaciones con ese producto. `None` si la fuente no está cargada."""
    if producto not in PRODUCTOS:
        raise ValueError(f"producto desconocido: {producto}")
    cursor = await conn.execute(
        """SELECT p.cve_ent, coalesce(e.nombre, 'México'), p.mediana, p.p25, p.p75, p.estaciones, p.fecha
           FROM fuente_combustible_precios p LEFT JOIN entidades e USING (cve_ent)
           WHERE p.producto = %(producto)s
             AND (p.cve_ent = '00' OR p.cve_ent = (
                  SELECT cve_ent FROM entidades
                  WHERE geom && ST_SetSRID(ST_MakePoint(%(lon)s, %(lat)s), 4326)
                    AND ST_Intersects(geom, ST_SetSRID(ST_MakePoint(%(lon)s, %(lat)s), 4326)) LIMIT 1))
           ORDER BY p.cve_ent = '00'
           LIMIT 1""",
        {"producto": producto, "lon": lon, "lat": lat},
    )
    fila = await cursor.fetchone()
    if fila is None:
        return None
    cve_ent, lugar, mediana, p25, p75, n, fecha = fila
    return {"producto": producto, "cve_ent": cve_ent, "lugar": lugar, "mediana": mediana, "p25": p25, "p75": p75,
            "estaciones": n, "fecha": str(fecha), "fuente": FUENTE}
