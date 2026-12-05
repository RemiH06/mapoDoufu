"""Manzanas del Marco Geoestadístico con su gente del censo 2020, de la API de INEGI
(`geo/mza/{ent}/{mun}`: polígono, población y viviendas habitadas). Sirven para repartir
la gente de una AGEB dentro de una colonia o un dibujo por dónde vive y no por área
(docs/producto/perfil.md, "Cómo se estima una colonia o un dibujo").

Se baja por municipio, de los que hay en `municipios`. Un municipio ya cargado se salta
(`descargas_checkpoint`); volver a bajarlo pide borrar su clave `manzanas:EEMMM`.
"""

from __future__ import annotations

import asyncio
import json

import httpx

from mapo_core.db import esta_hecho, get_pool, marcar_hecho
from mapo_core.geo_downloader import BASE_URL

# Los municipios grandes pasan de 40 mil manzanas y 30 MB.
_TIMEOUT = 300.0
_A_LA_VEZ = 3


def _entero(v) -> int | None:
    try:
        return int(v)
    except (TypeError, ValueError):
        return None


def filas(fc: dict) -> list[tuple]:
    """(cvegeo, cve_ent, cve_mun, ageb, pobtot, tvivhab, geojson) de cada manzana. INEGI
    omite la población donde la reserva: queda None, no cero."""
    salida = []
    for f in fc.get("features", []):
        p = f.get("properties") or {}
        cvegeo = p.get("cvegeo") or ""
        if len(cvegeo) != 16 or not f.get("geometry"):
            continue
        salida.append((cvegeo, cvegeo[:2], cvegeo[2:5], cvegeo[:13], _entero(p.get("pob_total")),
                       _entero(p.get("total_viviendas_habitadas")), json.dumps(f["geometry"])))
    return salida


async def _guardar(conn, cve_ent: str, cve_mun: str, renglones: list[tuple]) -> None:
    async with conn.transaction():
        await conn.execute("CREATE TEMP TABLE IF NOT EXISTS mza_carga (cvegeo text, cve_ent text, cve_mun text,"
                           " ageb text, pobtot int, tvivhab int, g text)")
        await conn.execute("TRUNCATE mza_carga")
        async with conn.cursor() as cur:
            async with cur.copy("COPY mza_carga FROM STDIN") as copia:
                for r in renglones:
                    await copia.write_row(r)
        clave = cve_ent + cve_mun
        # Por el índice de ageb: sus claves son cifras y alguna letra mayúscula.
        await conn.execute("DELETE FROM manzanas WHERE ageb BETWEEN %(c)s || '0' AND %(c)s || 'Z'", {"c": clave})
        await conn.execute("""
            INSERT INTO manzanas (cvegeo, cve_ent, cve_mun, ageb, pobtot, tvivhab, geom)
            SELECT DISTINCT ON (cvegeo) cvegeo, cve_ent, cve_mun, ageb, pobtot, tvivhab,
                   ST_Multi(ST_CollectionExtract(ST_MakeValid(ST_SetSRID(ST_GeomFromGeoJSON(g), 4326)), 3))
            FROM mza_carga""")


async def descargar(cve_ent: str, transport: httpx.AsyncBaseTransport | None = None) -> dict:
    """Manzanas de los municipios cargados de un estado. Un municipio que falla se reporta
    y se sigue; queda sin marcar para el siguiente intento."""
    pool = await get_pool()
    async with pool.connection() as conn:
        cur = await conn.execute("SELECT cve_mun FROM municipios WHERE cve_ent = %(e)s ORDER BY 1", {"e": cve_ent})
        municipios = [m for (m,) in await cur.fetchall()]
    resumen = {"municipios": 0, "manzanas": 0, "fallas": []}
    turno = asyncio.Semaphore(_A_LA_VEZ)

    async def uno(client: httpx.AsyncClient, cve_mun: str) -> None:
        clave = f"manzanas:{cve_ent}{cve_mun}"
        async with turno, pool.connection() as conn:
            if await esta_hecho(conn, clave):
                return
            try:
                r = await client.get(f"/geo/mza/{cve_ent}/{cve_mun}")
                r.raise_for_status()
                renglones = filas(r.json())
            except (httpx.HTTPError, ValueError) as exc:
                resumen["fallas"].append(f"{cve_ent}{cve_mun}: {type(exc).__name__}")
                return
            await _guardar(conn, cve_ent, cve_mun, renglones)
            await marcar_hecho(conn, clave)
            resumen["municipios"] += 1
            resumen["manzanas"] += len(renglones)

    async with httpx.AsyncClient(base_url=BASE_URL, timeout=_TIMEOUT, transport=transport,
                                 headers={"User-Agent": "mapo_core"}) as client:
        await asyncio.gather(*(uno(client, m) for m in municipios))
    return resumen


def peso_sql(a: str, z: str) -> str:
    """Expresión SQL: la parte de la gente de la AGEB `a` que vive en la zona `z` (alias con
    `geom` y, en `a`, `cvegeo`). Suma sus manzanas con gente que caen dentro; una manzana
    partida por el borde cuenta por área. Sin manzanas con gente, cae al reparto por área de
    toda la AGEB."""
    # LEAST ignora los NULL: va afuera del COALESCE para que sin manzanas caiga al área.
    return f"""CASE WHEN ST_Covers({z}.geom, {a}.geom) THEN 1.0 ELSE least(1.0, coalesce(
        (SELECT sum(m.pobtot * CASE
                    WHEN NOT (m.geom && {z}.geom) OR NOT ST_Intersects(m.geom, {z}.geom) THEN 0.0
                    WHEN ST_Covers({z}.geom, m.geom) THEN 1.0
                    ELSE ST_Area(ST_Intersection(m.geom, {z}.geom)) / nullif(ST_Area(m.geom), 0) END)
                / nullif(sum(m.pobtot), 0)
         FROM manzanas m WHERE m.ageb = {a}.cvegeo AND m.pobtot > 0),
        ST_Area(ST_Intersection(ST_MakeValid({a}.geom), {z}.geom)) / nullif(ST_Area({a}.geom), 0)))
    END::float"""
