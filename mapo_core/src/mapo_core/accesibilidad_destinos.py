"""De dónde salen los destinos de cada servicio de accesibilidad (accesibilidad.py): CLUES,
DENUE, el catálogo de la SEP, las paradas de los GTFS o el archivo de estaciones de
transporte masivo, con sus descartes, y desde la sesión 55 los del estado vecino cerca de la
orilla. Ver docs/producto/accesibilidad.md."""

from __future__ import annotations

import csv
import datetime
from pathlib import Path
from typing import TYPE_CHECKING

from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool

from mapo_core import rubros, sep_escuelas, transporte

if TYPE_CHECKING:
    from mapo_core.accesibilidad import Servicio

# Destinos de otro estado que cuentan (sesión 55): los que caen en la caja del estado con
# este margen, el mismo del OSRM a pie de cada estado (scripts/osrm/accesibilidad_estados.sh),
# así que a pie también tienen calles. En la orilla el más cercano puede estar del otro lado.
MARGEN_VECINOS = 0.15
# Unidades que no son un lugar fijo de consulta general.
TIPOLOGIAS_FUERA = ("UNIDAD MÓVIL", "UNIDAD DE ESPECIALIDADES MÉDICAS (UNEMES)")


def _clases(rubros_publicos: tuple[str, ...]) -> list[str]:
    return sorted(c for c, x in rubros.clases().items() if x.rubro in rubros_publicos and x.sector_publico)


async def destinos(pool: AsyncConnectionPool, cve_ent: str, s: Servicio,
                   estaciones: Path | None = None) -> tuple[list[dict], str, list[str]]:
    """(destinos, fuente con fecha, avisos). Un destino fuera de su lugar (del estado; en el CLUES, de su
    municipio) es una coordenada mal capturada: se descarta y se dice. Las estaciones son del país."""
    avisos: list[str] = []
    async with pool.connection() as conn:
        cur = conn.cursor(row_factory=dict_row)
        if s.fuente == "clues":
            await cur.execute(
                # La coordenada tiene que caer a 1 km o menos del municipio que declara, o en
                # uno cuyo nombre lleve la unidad: el CLUES a veces trae mal la clave
                # ("UMF 82 Unión de Tula" con la clave de otro municipio) y a veces la
                # coordenada ("UMF 55 Guadalajara" en Tuxcueca). Ver docs/fuentes/clues.md.
                """SELECT c.clues AS id, c.nombre || ' (' || c.cve_institucion || ')' AS nombre, c.lat, c.lon,
                          ST_DWithin(m.geom::geography, c.geom::geography, 1000) OR EXISTS (
                            SELECT 1 FROM municipios m2 WHERE m2.cve_ent = c.cve_ent AND ST_Covers(m2.geom, c.geom)
                              AND upper(unaccent(c.nombre)) LIKE '%%' || upper(unaccent(m2.nombre)) || '%%'
                          ) AS dentro, c.corte
                   FROM fuente_clues c JOIN municipios m ON m.cve_ent = c.cve_ent AND m.cve_mun = c.cve_mun
                   WHERE c.cve_ent = %(e)s AND c.tipo = %(tipo)s AND c.estatus = 'EN OPERACION'
                     AND c.cve_institucion = ANY(%(inst)s) AND c.geom IS NOT NULL
                     AND c.unidad_movil = '' AND c.tipologia <> ALL(%(fuera)s)""",
                {"e": cve_ent, "tipo": s.filtro["tipo"], "inst": list(s.filtro["instituciones"]),
                 "fuera": list(TIPOLOGIAS_FUERA)})
            filas = await cur.fetchall()
            corte = filas[0]["corte"] if filas else "sin cargar"
            fuente = (f"CLUES de la Secretaría de Salud (DGIS), corte {corte}; en operación y fijas de"
                      f" {', '.join(s.filtro['instituciones'])}")
        elif s.fuente == "denue":
            clases = list(s.filtro.get("clases") or _clases(s.filtro["rubros"]))
            await cur.execute(
                """SELECT d.id, coalesce(d.nombre, '') AS nombre, d.lat::float8 AS lat, d.lon::float8 AS lon,
                          ST_Covers(e.geom, ST_SetSRID(ST_MakePoint(d.lon, d.lat), 4326)) AS dentro,
                          d.actualizado::date::text AS cargado
                   FROM fuente_denue_negocios d JOIN entidades e ON e.cve_ent = d.cve_ent
                   WHERE d.cve_ent = %(e)s AND d.clase_actividad = ANY(%(clases)s)
                     AND d.lat IS NOT NULL AND d.lon IS NOT NULL""",
                {"e": cve_ent, "clases": clases})
            filas = await cur.fetchall()
            fuente = f"DENUE de INEGI, cargado el {filas[0]['cargado'] if filas else 'sin cargar'}"
        elif s.fuente == "sep":
            filas, fuente = await sep_escuelas.destinos(cur, cve_ent, s.filtro["nivel"])
        elif s.fuente == "gtfs":
            # Los feeds que dan una parada por ruta repiten el punto: se juntan a ~10 m.
            await cur.execute(
                """SELECT 'p' || round(p.lat::numeric, 4) || ',' || round(p.lon::numeric, 4) AS id,
                          min(p.nombre) AS nombre, avg(p.lat) AS lat, avg(p.lon) AS lon, true AS dentro,
                          string_agg(DISTINCT p.feed, ',') AS feeds
                   FROM transporte_paradas p JOIN transporte_feeds f USING (feed)
                   WHERE p.cve_ent = %(e)s AND p.feed <> 'osm'
                     AND (NOT %(frecuente)s OR (f.frecuencia_util AND p.pasadas_ruta_max >= %(minimo)s))
                   GROUP BY 1""",
                {"e": cve_ent, "frecuente": s.filtro["frecuente"], "minimo": transporte.pasadas_frecuente()})
            filas = await cur.fetchall()
            feeds = sorted({f for r in filas for f in r["feeds"].split(",")})
            await cur.execute(
                "SELECT feed, fecha_ref::text AS ref FROM transporte_feeds WHERE feed = ANY(%(f)s) ORDER BY feed",
                {"f": feeds})
            fuente = "GTFS " + "; ".join(f"{r['feed']} (frecuencias del {r['ref']})" for r in await cur.fetchall())
        else:
            if estaciones is None:
                return [], "", ["sin archivo de estaciones (--estaciones)"]
            with open(estaciones, encoding="utf-8", newline="") as fh:
                crudas = list(csv.DictReader(fh))
            await cur.execute(
                """SELECT ST_Covers(e.geom, ST_SetSRID(ST_MakePoint(x.lon, x.lat), 4326)) AS dentro
                   FROM unnest(%(lon)s::float8[], %(lat)s::float8[]) AS x(lon, lat), entidades e
                   WHERE e.cve_ent = %(e)s""",
                {"e": cve_ent, "lon": [float(r["lon"]) for r in crudas], "lat": [float(r["lat"]) for r in crudas]})
            crudas = [r for r, f in zip(crudas, await cur.fetchall()) if f["dentro"]]
            filas = [{"id": f"{r['red']}|{r['nombre'] or r['lat'] + ',' + r['lon']}", "dentro": True,
                      "nombre": f"{r['nombre']} ({r['red']})", "lat": float(r["lat"]), "lon": float(r["lon"])}
                     for r in crudas]
            fecha = datetime.date.fromtimestamp(estaciones.stat().st_mtime).isoformat()
            de = " y ".join(sorted({"GTFS" if r["origen"] == "gtfs" else "OpenStreetMap" for r in crudas}))
            fuente = f"{de} ({estaciones.name}, {fecha}): {', '.join(sorted({r['red'] for r in crudas}))}"
    fuera = [f for f in filas if not f["dentro"]]
    if fuera:
        avisos.append(f"{len(fuera)} con la coordenada fuera de su lugar, descartados: "
                      + ", ".join(sorted(f["id"] for f in fuera)[:20]))
    # Un mismo id puede repetirse en las estaciones (dos líneas en la misma parada).
    unicos = {f["id"]: f for f in filas if f["dentro"]}
    return list(unicos.values()), fuente, avisos


async def con_vecinos(pool: AsyncConnectionPool, cve_ent: str, s: Servicio,
                      estaciones: Path | None = None) -> tuple[list[dict], int, str, list[str]]:
    """(destinos, cuántos son propios, fuente, avisos): los del estado y, después, los de los
    estados vecinos que caen en su caja con `MARGEN_VECINOS`. Cada vecino pasa por las mismas
    reglas de `destinos` con su propio estado (sus descartados los avisa su carga). Sin
    destinos propios no se agregan: un servicio que el estado no registra (un GTFS, un
    sistema de transporte masivo que no entra) no se calcula, aunque el vecino lo tenga."""
    propios, fuente, avisos = await destinos(pool, cve_ent, s, estaciones)
    if not propios:
        return propios, 0, fuente, avisos
    async with pool.connection() as conn:
        cur = await conn.execute(
            """SELECT ST_XMin(c), ST_YMin(c), ST_XMax(c), ST_YMax(c),
                      array(SELECT v.cve_ent FROM entidades v WHERE v.cve_ent <> e.cve_ent AND v.geom && c
                            ORDER BY v.cve_ent)
               FROM entidades e CROSS JOIN LATERAL (SELECT ST_Expand(ST_Envelope(e.geom), %s) AS c) x
               WHERE e.cve_ent = %s""", (MARGEN_VECINOS, cve_ent))
        oeste, sur, este, norte, vecinos = await cur.fetchone()
    vistos = {d["id"] for d in propios}
    ajenos: list[dict] = []
    fuentes = [fuente]
    de: list[str] = []
    for v in vecinos:
        suyos, fuente_v, _ = await destinos(pool, v, s, estaciones)
        cerca = [d for d in suyos if oeste <= d["lon"] <= este and sur <= d["lat"] <= norte
                 and d["id"] not in vistos]
        if cerca:
            vistos.update(d["id"] for d in cerca)
            ajenos += cerca
            de.append(v)
            fuentes.append(fuente_v)
    if ajenos:
        avisos.append(f"{len(ajenos)} de estados vecinos ({', '.join(de)}) en la caja del estado"
                      f" con {MARGEN_VECINOS}° de margen")
    return propios + ajenos, len(propios), "; ".join(dict.fromkeys(fuentes)), avisos


async def cobertura(pool: AsyncConnectionPool, cve_ent: str) -> set[str]:
    """Municipios del estado con paradas de algún GTFS."""
    async with pool.connection() as conn:
        cur = await conn.execute(
            "SELECT DISTINCT cve_mun FROM transporte_paradas WHERE cve_ent = %s AND feed <> 'osm' AND cve_mun IS NOT NULL",
            (cve_ent,))
        return {r[0] for r in await cur.fetchall()}
