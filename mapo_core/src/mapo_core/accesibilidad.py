"""Accesibilidad a servicios (sesión 26): cuánta gente vive a más de N minutos, a pie
o en auto, de cada servicio. Ver docs/producto/accesibilidad.md.

Reglas: cada servicio por separado y con su grupo de población (primaria: de 6 a
11 años), nunca un índice. El umbral lo mueve quien consulta: se guardan los
minutos de cada lugar y la consulta regresa, por servicio, cuánta gente queda a
m minutos o menos para cada m de 0 a `MAX_MINUTOS`; la pantalla resta.

Los minutos se calculan una vez por estado (`cli accesibilidad`), no al consultar:
son cientos de miles de rutas. Los lugares son los mismos que en /riesgos: el AGEB
urbano con censo (desde un punto dentro) y, donde no hay AGEB, el punto de la
localidad del ITER. Los destinos de cada servicio se guardan con la carga, para
poder decir cuál fue el más cercano; desde la sesión 55, también los del estado vecino
que caen cerca de la orilla (`con_vecinos`).
"""

from __future__ import annotations

import json
import math
import time
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool
from scipy.spatial import cKDTree

from mapo_core import transporte
from mapo_core import zona as zona_comun
from mapo_core.accesibilidad_destinos import MARGEN_VECINOS, cobertura, con_vecinos
from mapo_core.osrm_client import OSRMClient
from mapo_core.zonas import minutos_por_calle, plano

MAX_MINUTOS = 120
# Destinos por lugar, los más cercanos en línea recta (como el buscador).
VECINOS = 10
# El tramo del punto al camino más cercano se suma a paso de peatón (foot.lua: 5 km/h).
ACERCAMIENTO_KMH = 5.0
MODOS = {"pie": "a pie", "auto": "en auto", "tp": "en transporte público"}
# Datos de OSM con que se preparó cada OSRM (docs/fuentes/osrm.md).
RED = {
    "pie": "OSM de Geofabrik del 2026-11-20, perfil foot.lua de OSRM 26.7.3 (5 km/h)",
    "auto": "OSM de Geofabrik del 2026-08-01, perfil car.lua de OSRM 26.7.3 (sin tráfico)",
    "tp": "OSM de Geofabrik del 2026-11-20 a pie a 5 km/h y los GTFS de Mapo, con R5 de Conveyal (r5py)",
}
# En transporte público (sesión 56): solo a donde se va en camión o tren; a una parada se
# llega a pie. Se calcula con r5 fuera de mapo_core (scripts/r5/), ver transporte_r5.py.
CON_TP = ("pie", "auto", "tp")


@dataclass(frozen=True)
class Servicio:
    clave: str
    titulo: str
    grupo: str  # variable del censo y del ITER
    grupo_etiqueta: str
    fuente: str  # clues | denue | sep | estaciones | gtfs
    filtro: dict = field(default_factory=dict)
    modos: tuple[str, ...] = ("pie", "auto")
    # Solo desde AGEB urbanos: la fuente no registra el servicio fuera de ellos.
    solo_agebs: bool = False
    # Solo en los municipios donde la fuente tiene destinos: un GTFS cubre unas
    # ciudades, y fuera de ellas sí hay camiones que no están en ningún feed.
    solo_cobertura: bool = False


SERVICIOS = {s.clave: s for s in (
    # Atiende a quien llegue, con o sin seguridad social: Secretaría de Salud,
    # IMSS-Bienestar, servicios estatales y municipales.
    Servicio("centro_salud", "Centro de salud", "POBTOT", "personas", "clues",
             {"tipo": "DE CONSULTA EXTERNA", "instituciones": ("SSA", "IMB", "IMO", "SME", "SMM")}, modos=CON_TP),
    # La clínica del IMSS solo atiende a sus afiliados: se cuenta a esa gente.
    Servicio("umf_imss", "Clínica del IMSS", "PDER_IMSS", "personas afiliadas al IMSS", "clues",
             {"tipo": "DE CONSULTA EXTERNA", "instituciones": ("IMS",)}, modos=CON_TP),
    Servicio("hospital_publico", "Hospital público", "POBTOT", "personas", "clues",
             {"tipo": "DE HOSPITALIZACIÓN", "instituciones": ("SSA", "IMB", "IMO", "SME", "SMM", "IMS", "IST")}, modos=CON_TP),
    # Sesión 32: del catálogo de la SEP, que sí trae las escuelas del campo (DENUE solo las
    # de las ciudades); antes solo se calculaban desde AGEB. Ver docs/fuentes/sep.md.
    Servicio("preescolar_publico", "Preescolar pública", "P_3A5", "personas de 3 a 5 años", "sep",
             {"nivel": "preescolar"}, modos=CON_TP),
    Servicio("primaria_publica", "Primaria pública", "P_6A11", "personas de 6 a 11 años", "sep",
             {"nivel": "primaria"}, modos=CON_TP),
    Servicio("secundaria_publica", "Secundaria pública", "P_12A14", "personas de 12 a 14 años", "sep",
             {"nivel": "secundaria"}, modos=CON_TP),
    Servicio("media_superior_publica", "Bachillerato público", "P_15A17", "personas de 15 a 17 años", "sep",
             {"nivel": "media superior"}, modos=CON_TP),
    Servicio("supermercado", "Supermercado", "POBTOT", "personas", "denue",
             {"clases": ("Comercio al por menor en supermercados",)}, modos=CON_TP),
    # A una estación se llega a pie: en auto no dice nada que sirva.
    Servicio("transporte_masivo", "Estación de transporte masivo", "POBTOT", "personas", "estaciones",
             modos=("pie",)),
    # Sesión 27: paradas de los GTFS (docs/fuentes/gtfs.md). La frecuente es donde
    # alguna ruta pasa cada 15 minutos o menos de 7 a 9 de un día hábil.
    Servicio("parada_transporte", "Parada de transporte público", "POBTOT", "personas", "gtfs",
             {"frecuente": False}, modos=("pie",), solo_cobertura=True),
    Servicio("parada_frecuente", "Parada con paso cada 15 minutos o menos", "POBTOT", "personas", "gtfs",
             {"frecuente": True}, modos=("pie",), solo_cobertura=True),
)}


class ErrorDeRed(Exception):
    """OSRM no respondió a un lote ni tras reintentar: no se guarda nada a medias."""


class ConsultaInvalida(ValueError):
    pass


# ---------------------------------------------------------------- carga por estado

_LUGARES_SQL = """
SELECT a.cvegeo AS clave, 'ageb' AS tipo, a.cve_mun, ST_Y(p.punto) AS lat, ST_X(p.punto) AS lon
FROM agebs a JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo
CROSS JOIN LATERAL (SELECT ST_PointOnSurface(a.geom) AS punto) p
WHERE a.cve_ent = %(e)s AND a.geom IS NOT NULL
UNION ALL
SELECT l.cvegeo, 'localidad', l.cve_mun, ST_Y(l.geom), ST_X(l.geom)
FROM localidades l
WHERE l.cve_ent = %(e)s AND coalesce(l.pobtot, 1) > 0
  AND NOT EXISTS (SELECT 1 FROM agebs a WHERE a.geom && l.geom AND ST_Covers(a.geom, l.geom))
"""


async def lugares(pool: AsyncConnectionPool, cve_ent: str) -> list[dict]:
    """Origenes del estado, ordenados por celda de ~5 km para que cada lote de
    OSRM comparta vecinos (matrices chicas)."""
    async with pool.connection() as conn:
        cur = conn.cursor(row_factory=dict_row)
        await cur.execute(_LUGARES_SQL, {"e": cve_ent})
        filas = await cur.fetchall()
    return sorted(filas, key=lambda f: (int(f["lat"] * 20), int(f["lon"] * 20), f["clave"]))


def vecinos_en_linea(origenes: list[dict], dest: list[dict], k: int = VECINOS) -> tuple[np.ndarray, np.ndarray]:
    """(metros al más cercano en línea recta, índices de los k más cercanos)."""
    lat = np.array([o["lat"] for o in origenes], dtype=float)
    lon = np.array([o["lon"] for o in origenes], dtype=float)
    d_lat = np.array([d["lat"] for d in dest], dtype=float)
    d_lon = np.array([d["lon"] for d in dest], dtype=float)
    lat_media = float(lat.mean())
    k = min(k, len(dest))
    distancias, indices = cKDTree(plano(d_lat, d_lon, lat_media)).query(plano(lat, lon, lat_media), k=k)
    distancias = distancias.reshape(len(origenes), k)
    return distancias[:, 0] * 1000, indices.reshape(len(origenes), k)


def sumar_frecuentes(origenes: list[dict], dest: list[dict], frecuentes: list[dict],
                     vecinos: np.ndarray) -> np.ndarray:
    """`vecinos` con, además, las paradas frecuentes más cercanas de cada lugar. Las paradas van
    tan juntas que las más cercanas en línea recta pueden quedar todas del otro lado de una
    barranca o una autopista, y la frecuente salía a menos minutos que "cualquier parada"."""
    posicion = {d["id"]: i for i, d in enumerate(dest)}
    frecuentes = [f for f in frecuentes if f["id"] in posicion]
    if not frecuentes:
        return vecinos
    _, v = vecinos_en_linea(origenes, frecuentes)
    return np.hstack([vecinos, np.array([posicion[f["id"]] for f in frecuentes])[v]])


async def cargar_estado(
    pool: AsyncConnectionPool,
    cve_ent: str,
    clientes: dict[str, OSRMClient],
    *,
    servicios: list[str] | None = None,
    estaciones: Path | None = None,
    a_la_vez: int = 6,
    avisar=print,
) -> list[dict]:
    """Calcula y guarda los minutos de todo el estado, servicio por servicio y modo
    por modo. Cada (servicio, modo) se guarda en su propia transacción: si OSRM
    falla a medias, lo ya guardado se queda y lo demás conserva su carga anterior."""
    todos = await lugares(pool, cve_ent)
    if not todos:
        raise ConsultaInvalida(f"el estado {cve_ent} no tiene AGEB ni localidades cargados")
    resumen = []
    for clave in servicios or list(SERVICIOS):
        s = SERVICIOS[clave]
        origenes = [o for o in todos if o["tipo"] == "ageb"] if s.solo_agebs else todos
        if s.solo_cobertura:
            cubiertos = await cobertura(pool, cve_ent)
            origenes = [o for o in origenes if o["cve_mun"] in cubiertos]
            if not origenes:
                avisar(f"{clave}: ningún municipio del estado tiene paradas de un GTFS, no se calcula")
                continue
        coords = [(o["lat"], o["lon"]) for o in origenes]
        dest, propios, fuente, avisos = await con_vecinos(pool, cve_ent, s, estaciones)
        if not dest:
            avisar(f"{clave}: sin destinos ({'; '.join(avisos) or 'ninguno en el estado'}), no se calcula")
            continue
        linea_m, vecinos = vecinos_en_linea(origenes, dest)
        if clave == "parada_transporte":
            frecuentes, *_ = await con_vecinos(pool, cve_ent, SERVICIOS["parada_frecuente"], estaciones)
            vecinos = sumar_frecuentes(origenes, dest, frecuentes, vecinos)
        dest_latlon = np.array([(d["lat"], d["lon"]) for d in dest], dtype=float)
        async with pool.connection() as conn:
            async with conn.transaction():
                await conn.execute("DELETE FROM accesibilidad_destinos WHERE cve_ent = %s AND servicio = %s",
                                   (cve_ent, clave))
                async with conn.cursor() as cur:
                    async with cur.copy("COPY accesibilidad_destinos (cve_ent, servicio, id, nombre, lat, lon)"
                                        " FROM STDIN") as copia:
                        for d in dest:
                            await copia.write_row([cve_ent, clave, d["id"], d["nombre"], d["lat"], d["lon"]])
        for modo in s.modos:
            if modo not in clientes:
                continue
            inicio = time.monotonic()
            tiempos = await minutos_por_calle(clientes[modo], coords, dest_latlon, vecinos, a_la_vez=a_la_vez,
                                              reintentos=3, acercamiento_kmh=ACERCAMIENTO_KMH)
            if tiempos is None:
                raise ErrorDeRed(f"{clave} {modo}: OSRM no respondió; lo calculado antes se conserva")
            sin_ruta = sum(t is None for t, _ in tiempos)
            async with pool.connection() as conn:
                async with conn.transaction():
                    await conn.execute(
                        "DELETE FROM accesibilidad_minutos WHERE cve_ent = %s AND servicio = %s AND modo = %s",
                        (cve_ent, clave, modo))
                    async with conn.cursor() as cur:
                        async with cur.copy("COPY accesibilidad_minutos (cve_ent, servicio, modo, clave, cve_mun,"
                                            " minutos, destino, linea_m) FROM STDIN") as copia:
                            for o, (t, i), lm in zip(origenes, tiempos, linea_m):
                                await copia.write_row([cve_ent, clave, modo, o["clave"], o["cve_mun"], t,
                                                       None if i is None else dest[i]["id"], round(float(lm), 1)])
                    segundos = round(time.monotonic() - inicio, 1)
                    await conn.execute(
                        """INSERT INTO accesibilidad_cargas (cve_ent, servicio, modo, origenes, destinos, sin_ruta,
                                                             fuente, red, segundos)
                           VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                           ON CONFLICT (cve_ent, servicio, modo) DO UPDATE SET origenes = EXCLUDED.origenes,
                             destinos = EXCLUDED.destinos, sin_ruta = EXCLUDED.sin_ruta, fuente = EXCLUDED.fuente,
                             red = EXCLUDED.red, segundos = EXCLUDED.segundos, actualizado = now()""",
                        (cve_ent, clave, modo, len(origenes), propios, sin_ruta, fuente, RED[modo], segundos))
            fila = {"servicio": clave, "modo": modo, "origenes": len(origenes), "destinos": propios,
                    "vecinos": len(dest) - propios, "sin_ruta": sin_ruta, "segundos": segundos, "avisos": avisos}
            avisar(json.dumps(fila, ensure_ascii=False))
            resumen.append(fila)
    return resumen


# ---------------------------------------------------------------- consulta

def modo_valido(modo) -> str:
    if modo not in MODOS:
        raise ConsultaInvalida(f"modo es uno de {', '.join(MODOS)}")
    return modo


def _valor(d: dict, clave: str) -> int | None:
    v = (d or {}).get(clave)
    if isinstance(v, int):
        return v
    return int(v) if isinstance(v, str) and v.isdigit() else None


def curva(filas: list[tuple[int | None, float | None]]) -> dict:
    """filas = (personas, minutos). `dentro[m]` = personas a m minutos o menos.
    Personas `None` es un dato reservado por INEGI: se cuenta aparte, no como cero."""
    por_minuto = [0] * (MAX_MINUTOS + 1)
    total = reservados = sin_ruta = 0
    for personas, minutos in filas:
        if personas is None:
            reservados += 1
            continue
        total += personas
        if minutos is None:
            sin_ruta += personas
        elif minutos <= MAX_MINUTOS:
            por_minuto[max(0, math.ceil(minutos))] += personas
    return {"total": total, "reservados": reservados, "sin_ruta": sin_ruta,
            "dentro": np.cumsum(por_minuto).tolist()}


def metodo(s: Servicio, modo: str) -> str:
    extra = ""
    if s.fuente == "gtfs":
        extra = (" Las paradas del GTFS en el mismo punto (a unos 10 m) cuentan como una."
                 + (f" Frecuente: alguna ruta pasa {transporte.pasadas_frecuente()} veces o más de 7 a 9 de la mañana"
                    f" de un miércoles (cada {transporte.FRECUENTE_MIN} minutos o menos); los feeds con frecuencia de"
                    " relleno no cuentan." if s.filtro.get("frecuente") else
                    f" También se mide a las {VECINOS} paradas frecuentes más cercanas.")
                 + " Solo en los municipios con paradas en algún GTFS.")
    origen = ("Toda la gente de un AGEB urbano cuenta en un punto dentro de él (censo 2020); las localidades sin"
              " AGEB no se calculan, porque DENUE casi no registra sus escuelas." if s.solo_agebs else
              "Toda la gente de un AGEB urbano cuenta en un punto dentro de él; donde no hay AGEB, en el punto"
              " de su localidad (censo 2020).")
    if modo == "tp":
        return ("Minutos en transporte público con R5 (Conveyal) desde ese punto, con las rutas y horarios de los"
                " GTFS que tocan el estado y la calle de OSM a 5 km/h: la mediana de las salidas de 7 a 9 de la"
                " mañana del día de referencia de cada feed (un miércoles), con la espera y los transbordos. Si a"
                " pie se llega antes, cuenta a pie; si en 120 minutos no se llega, también. Solo cuentan las rutas"
                " de un GTFS (las concesionadas que no están en ninguno, no). " + origen
                + f" También cuentan los destinos de otro estado a menos de {MARGEN_VECINOS}° de la caja del estado."
                " Solo en los municipios con paradas en algún GTFS.")
    return (f"Minutos {MODOS[modo]} por calle con OSRM desde ese punto a los {VECINOS} destinos más cercanos en"
            f" línea recta; se toma el menor. El tramo del punto al camino se suma a {ACERCAMIENTO_KMH:.0f} km/h."
            f" {origen} También cuentan los destinos de otro estado a menos de {MARGEN_VECINOS}° (unos 16 km) de la"
            f" caja del estado.{extra}")


async def lugares_de_zona(cur, z: dict, tolerancia: float) -> list[dict]:
    """Los lugares de una zona (zona.py): cada AGEB urbano con censo cuyo punto de dentro
    cae en ella, con su polígono simplificado, y cada localidad sin AGEB con su punto.
    `nombre` es el de la localidad (un AGEB no tiene); `d`, el renglón del censo o del ITER; `lat` y `lon`, el punto que cuenta; `km2`, el
    área del AGEB (None en una localidad). `cur` lleva dict_row. También los usa metas.py."""
    sql, params = zona_comun.geom_sql(z)
    # La zona partida en pedazos chicos: punto en polígono contra un municipio entero
    # tardaba más de un segundo con decenas de miles de destinos.
    zonas_sql = (f"WITH z AS MATERIALIZED ({sql}),"
                 " zs AS MATERIALIZED (SELECT ST_Subdivide(geom, 128) AS g FROM z)")
    dentro = "EXISTS (SELECT 1 FROM zs WHERE zs.g && {p} AND ST_Intersects(zs.g, {p}))"
    await cur.execute(
        f"""{zonas_sql}
           SELECT a.cvegeo AS clave, a.cve_ent, a.cve_mun, NULL AS nombre, 'ageb' AS tipo, c.datos_json AS d,
                  ST_AsGeoJSON(ST_SimplifyPreserveTopology(a.geom, %(tol)s), 5) AS gj,
                  ST_Y(pt.p) AS lat, ST_X(pt.p) AS lon, (ST_Area(a.geom::geography) / 1e6)::float AS km2
           FROM agebs a JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo
                CROSS JOIN LATERAL (SELECT ST_PointOnSurface(a.geom) AS p OFFSET 0) pt
           WHERE a.geom && (SELECT geom FROM z) AND {dentro.format(p="pt.p")}
           UNION ALL
           SELECT l.cvegeo, l.cve_ent, l.cve_mun, l.nombre, 'localidad', l.datos, ST_AsGeoJSON(l.geom, 5),
                  ST_Y(l.geom), ST_X(l.geom), NULL
           FROM localidades l
           WHERE l.geom && (SELECT geom FROM z) AND {dentro.format(p="l.geom")} AND coalesce(l.pobtot, 1) > 0
             AND NOT EXISTS (SELECT 1 FROM agebs a WHERE a.geom && l.geom AND ST_Covers(a.geom, l.geom))""",
        {**params, "tol": tolerancia})
    return await cur.fetchall()


async def zona(pool: AsyncConnectionPool, z: dict, modo: str) -> dict | None:
    """Una zona de la zona común (zona.py): por servicio, la curva de su grupo de
    población, y el plano con los minutos de cada lugar. Un lugar es de la zona si su
    punto (el de dentro del AGEB, o el de la localidad) cae en ella. None si la zona no
    toca nada cargado. Los minutos son por estado: los lugares de un estado sin calcular
    se cuentan aparte (`sin_calcular`), nunca como lejos."""
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
        if resuelta is None or not resuelta["estados"]:
            return None
        if motivo := zona_comun.demasiado_grande(resuelta["km2"]):
            raise ConsultaInvalida(motivo)
        estados = resuelta["estados"]
        sql, params = zona_comun.geom_sql(z)
        cur = conn.cursor(row_factory=dict_row)
        # Con miles de AGEB (un estado) el plano pesaría megas: se simplifica más.
        tolerancia = 0.0001 if resuelta["km2"] < 5_000 else 0.0004
        lugares_zona = await lugares_de_zona(cur, z, tolerancia)
        zonas_sql = (f"WITH z AS MATERIALIZED ({sql}),"
                     " zs AS MATERIALIZED (SELECT ST_Subdivide(geom, 128) AS g FROM z)")
        dentro = "EXISTS (SELECT 1 FROM zs WHERE zs.g && {p} AND ST_Intersects(zs.g, {p}))"
        # Por municipio primero (idx_acc_minutos_mun): por clave sola recorría la tabla.
        de_lugares = sorted({(u["cve_ent"], u["cve_mun"]) for u in lugares_zona})
        await cur.execute(
            """SELECT servicio, clave, minutos, destino FROM accesibilidad_minutos
               WHERE (cve_ent, cve_mun) IN (SELECT * FROM unnest(%(e)s::text[], %(m)s::text[]))
                 AND modo = %(modo)s AND clave = ANY(%(claves)s)""",
            {"e": [e for e, _ in de_lugares], "m": [m for _, m in de_lugares], "modo": modo,
             "claves": [u["clave"] for u in lugares_zona]})
        minutos: dict[str, dict[str, tuple]] = {}
        for r in await cur.fetchall():
            minutos.setdefault(r["servicio"], {})[r["clave"]] = (r["minutos"], r["destino"])
        await cur.execute(
            """SELECT cve_ent, servicio, origenes, destinos, sin_ruta, fuente, red,
                      actualizado::date::text AS calculado
               FROM accesibilidad_cargas WHERE cve_ent = ANY(%(es)s) AND modo = %(modo)s""",
            {"es": estados, "modo": modo})
        cargas: dict[str, dict[str, dict]] = {}
        for r in await cur.fetchall():
            cargas.setdefault(r["servicio"], {})[r["cve_ent"]] = r
        municipios = [(m["cve_ent"], m["cve_mun"]) for m in resuelta["municipios"]]
        # En transporte público solo cuentan los feeds con frecuencias de verdad (como en el
        # plano): con las de relleno, r5 inventaría la espera (accesibilidad_tp.py).
        util = modo == "tp"
        await cur.execute(
            """SELECT DISTINCT p.cve_ent || p.cve_mun AS mun
               FROM transporte_paradas p JOIN transporte_feeds f USING (feed)
               WHERE p.feed <> 'osm' AND (NOT %(util)s OR f.frecuencia_util)
               AND (p.cve_ent, p.cve_mun) IN (SELECT * FROM unnest(%(e)s::text[], %(m)s::text[]))""",
            {"e": [e for e, _ in municipios], "m": [m for _, m in municipios], "util": util})
        muns_gtfs = {f["mun"] for f in await cur.fetchall()}
        con_gtfs = bool(muns_gtfs)
        muns = [e + m for e, m in municipios]
        limites = await zona_comun.limites(conn, muns)
        # Para citar al productor de cada GTFS, no a Mapo.
        await cur.execute(
            """SELECT DISTINCT f.feed, f.titulo, f.productor, f.pagina, f.licencia, f.fecha_ref::text AS fecha_ref
               FROM transporte_feeds f JOIN transporte_paradas p USING (feed)
               WHERE p.cve_ent = ANY(%(es)s) AND f.feed <> 'osm' AND (NOT %(util)s OR f.frecuencia_util)
               ORDER BY f.feed""", {"es": estados, "util": util})
        feeds_gtfs = await cur.fetchall()
        usados = sorted({d for por_lugar in minutos.values() for _, d in por_lugar.values() if d})
        await cur.execute(
            f"""{zonas_sql}
               SELECT * FROM (
                 SELECT d.servicio, d.id, d.nombre, d.lat, d.lon, {dentro.format(p="pt.p")} AS en_zona
                 FROM accesibilidad_destinos d
                      CROSS JOIN LATERAL (SELECT ST_SetSRID(ST_MakePoint(d.lon, d.lat), 4326) AS p OFFSET 0) pt
                 WHERE d.cve_ent = ANY(%(es)s)) q
               WHERE en_zona OR id = ANY(%(ids)s)""",
            {**params, "es": estados, "ids": usados})
        # Un destino de la orilla se guarda con cada estado que lo usa (con_vecinos): uno solo.
        puntos = list({(p["servicio"], p["id"]): p for p in await cur.fetchall()}.values())

    servicios = []
    for s in SERVICIOS.values():
        if modo not in s.modos:
            continue
        por_estado = cargas.get(s.clave, {})
        # Las paradas y todo en transporte público: solo donde hay un GTFS.
        de_gtfs = s.solo_cobertura or modo == "tp"
        sin_cobertura = de_gtfs and not con_gtfs
        base = {"clave": s.clave, "titulo": s.titulo, "grupo": s.grupo, "grupo_etiqueta": s.grupo_etiqueta,
                "calculado": bool(por_estado) and not sin_cobertura, "sin_cobertura": sin_cobertura}
        if not por_estado or sin_cobertura:
            servicios.append(base)
            continue
        por_lugar = minutos.get(s.clave, {})
        cuenta = lambda u: (u["cve_ent"] in por_estado and (u["tipo"] == "ageb" or not s.solo_agebs)  # noqa: E731
                            and (not de_gtfs or u["cve_ent"] + u["cve_mun"] in muns_gtfs))
        cubiertos = [u for u in lugares_zona if cuenta(u)]
        curva_de = lambda us: curva(  # noqa: E731
            [(_valor(u["d"], s.grupo), por_lugar.get(u["clave"], (None, None))[0]) for u in us])
        c = curva_de(cubiertos)
        # La misma cuenta por municipio, para la matriz: `lugares` en 0 es "aquí no se calcula".
        por_mun = {}
        for mun in muns:
            suyos = [u for u in cubiertos if u["cve_ent"] + u["cve_mun"] == mun]
            con_gtfs_mun = not de_gtfs or mun in muns_gtfs
            otros = [_valor(u["d"], s.grupo) for u in lugares_zona
                     if u["cve_ent"] + u["cve_mun"] == mun and not cuenta(u)]
            por_mun[mun] = {**curva_de(suyos), "lugares": len(suyos) if con_gtfs_mun else 0,
                            "sin_calcular": sum(v for v in otros if v is not None)}
        # La gente de los lugares que no se calculan se dice aparte, nunca como lejos.
        fuera = [_valor(u["d"], s.grupo) for u in lugares_zona if not cuenta(u)]
        una = next(iter(por_estado.values()))
        servicios.append({**base, **c, "fuente": una["fuente"], "red": una["red"], "solo_agebs": s.solo_agebs,
                          "sin_calcular": sum(v for v in fuera if v is not None),
                          "sin_calcular_lugares": len(fuera),
                          "estados_sin_calcular": [e for e in estados if e not in por_estado],
                          "municipios": por_mun,
                          "fecha": max(r["calculado"] for r in por_estado.values()),
                          "destinos_estado": sum(r["destinos"] for r in por_estado.values()),
                          "metodo": metodo(s, modo),
                          "destinos_zona": sum(1 for p in puntos if p["servicio"] == s.clave and p["en_zona"]),
                          **({"feeds": feeds_gtfs} if de_gtfs else {})})

    lugares_gj = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "geometry": json.loads(u["gj"]),
         "properties": {"c": u["clave"], "t": u["tipo"], "p": _valor(u["d"], "POBTOT"),
                        "m": {k: v[u["clave"]][0] for k, v in minutos.items() if u["clave"] in v}}}
        for u in lugares_zona]}
    destinos_gj = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "geometry": {"type": "Point", "coordinates": [round(p["lon"], 6), round(p["lat"], 6)]},
         "properties": {"s": p["servicio"], "n": p["nombre"]}}
        for p in puntos]}
    poblacion = {m: [v for u in lugares_zona if u["cve_ent"] + u["cve_mun"] == m
                     and (v := _valor(u["d"], "POBTOT")) is not None] for m in muns}
    for m in resuelta["municipios"]:
        valores = poblacion[m["cve_ent"] + m["cve_mun"]]
        m["poblacion"] = sum(valores) if valores else None
    resuelta["poblacion"] = sum(v for u in lugares_zona if (v := _valor(u["d"], "POBTOT")) is not None)
    resuelta["limites"] = zona_comun.limites_geojson(limites)
    return {
        "zona": resuelta,
        "modo": modo,
        "max_minutos": MAX_MINUTOS,
        "lugares": len(lugares_zona),
        "agebs": sum(u["tipo"] == "ageb" for u in lugares_zona),
        "servicios": servicios,
        "plano": lugares_gj,
        "destinos": destinos_gj,
    }
