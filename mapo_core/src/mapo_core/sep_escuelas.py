"""Escuelas del Catálogo de Centros de Trabajo de la SEP, con su punto, nivel, turnos y
sostenimiento, y los destinos de escuelas públicas para `/accesibilidad`. Ver
docs/fuentes/sep.md.

El CSV (`cnct2026.csv`) se baja a mano de datos.gob.mx (el servidor bloquea a los
programas) a `<crudos>/sep/`. A diferencia de DENUE trae las escuelas del campo: en
Mezquitic, 218 de básica pública contra 5 de DENUE, las mismas que cuenta la SEP.

Se carga con `cli ambiental --fuente sep` dándole la carpeta de crudos completa
(`--crudos /crudos`, no `/crudos/ambiental`): el archivo está en `sep/`.
"""

from __future__ import annotations

import csv
from pathlib import Path

from mapo_core import crudos as c

ARCHIVO = "sep/cnct2026.csv"
# Lo que es un plantel con alumnos; lo demás (supervisiones, bibliotecas, oficinas) no.
TIPOS_ESCUELA = ("escuela", "plantel (media superior)")
TURNOS = ("c_turno_01", "c_turno_02", "c_turno_03")


def _nivel(r: dict) -> str | None:
    """preescolar, primaria, secundaria (de básica) o media superior; lo demás tal cual."""
    if r["tiponivelsub_c_servicion1"] == "media superior":
        return "media superior"
    return None if r["tiponivelsub_c_servicion2"] == "sin dato" else r["tiponivelsub_c_servicion2"]


def leer(crudos: Path):
    with open(c.ruta(crudos, ARCHIVO), encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            lon, lat = c.numero(r["inmueble_longitud"]), c.numero(r["inmueble_latitud"])
            yield [r["cv_cct"], c.texto(r["c_nombre"]) or r["cv_cct"], r["cv_cct"][:2],
                   c.texto(r["inmueble_c_nom_mun"]), c.texto(r["inmueble_c_nom_loc"]),
                   c.texto(r["inmueble_c_nom_ambito"]), c.texto(r["sostenimiento_c_control"]),
                   c.texto(r["c_tipo"]), _nivel(r), c.texto(r["tiponivelsub_c_servicion3"]),
                   max(1, sum(r[t] not in ("", "sin dato") for t in TURNOS)),
                   c.punto_ewkb(lon, lat) if c.en_mexico(lon, lat) else None]


async def cargar(crudos: Path) -> dict:
    n = await c.reemplazar("fuente_sep_escuelas", [
        "cct", "nombre", "cve_ent", "municipio", "localidad", "ambito", "sostenimiento", "tipo", "nivel",
        "subnivel", "turnos", "geom"], leer(crudos))
    por = await c.consulta("""SELECT nivel, count(*), sum(turnos), count(*) FILTER (WHERE geom IS NULL)
                              FROM fuente_sep_escuelas
                              WHERE tipo = ANY(%s) AND sostenimiento = 'público' AND nivel IS NOT NULL
                              GROUP BY 1 ORDER BY 2 DESC""", (list(TIPOS_ESCUELA),))
    return {"centros": n, "publicas_por_nivel": {k: {"cct": a, "turnos": t, "sin_punto": s} for k, a, t, s in por}}


async def destinos(cur, cve_ent: str, nivel: str) -> tuple[list[dict], str]:
    """Escuelas públicas del nivel en el estado, con su punto; varias claves en el mismo
    edificio (turnos, niveles) cuentan como un destino."""
    await cur.execute(
        """SELECT 's' || round(ST_Y(s.geom)::numeric, 4) || ',' || round(ST_X(s.geom)::numeric, 4) AS id,
                  min(s.nombre) || ' (' || string_agg(s.cct, ', ') || ')' AS nombre,
                  avg(ST_Y(s.geom)) AS lat, avg(ST_X(s.geom)) AS lon, bool_and(ST_Covers(e.geom, s.geom)) AS dentro,
                  max(s.actualizado)::date::text AS cargado
           FROM fuente_sep_escuelas s JOIN entidades e ON e.cve_ent = s.cve_ent
           WHERE s.cve_ent = %(e)s AND s.nivel = %(n)s AND s.sostenimiento = 'público'
             AND s.tipo = ANY(%(t)s) AND s.geom IS NOT NULL
           GROUP BY 1""",
        {"e": cve_ent, "n": nivel, "t": list(TIPOS_ESCUELA)})
    filas = await cur.fetchall()
    cargado = max((f["cargado"] for f in filas), default="sin cargar")
    return filas, f"Catálogo de Centros de Trabajo de la SEP ({ARCHIVO.split('/')[-1]}), cargado el {cargado}"
