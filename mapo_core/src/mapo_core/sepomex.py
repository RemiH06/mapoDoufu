"""Polígonos de código postal de SEPOMEX (Correos de México), uno por estado: leerlos
del shapefile, cargarlos y medirlos contra el CP que declara DENUE
(docs/fuentes/zonas.md, "Códigos postales de SEPOMEX")."""

from __future__ import annotations

import io
import json
import re
import zipfile
from pathlib import Path

import shapefile

from mapo_core.zona import ZonaInvalida


# Campos con el CP en los shapefiles de SEPOMEX: el conjunto de datos.gob.mx trae
# `d_cp`; los otros son por si cambia de nombre entre estados o versiones.
CAMPOS_CP = ("d_cp", "cp", "codigo_postal", "d_codigo")


# La Lambert de INEGI (EPSG:6372) por sus parámetros: los archivos de SEPOMEX de 2026
# la declaran con datum "D_unknown" sobre el elipsoide WGS84 en vez de ITRF 2008. Con
# los mismos parámetros, la diferencia entre los dos elipsoides es de milímetros.
_LAMBERT_INEGI = {"standard_parallel_1": 17.5, "standard_parallel_2": 29.5, "latitude_of_origin": 12.0,
                  "central_meridian": -102.0, "false_easting": 2500000.0, "false_northing": 0.0}


def _srid(prj: str) -> int:
    if "PROJCS" not in prj and "GEOGCS" in prj:
        return 4326
    params = {k.lower(): float(v) for k, v in re.findall(r'PARAMETER\["(\w+)",\s*(-?[\d.]+)\]', prj)}
    if "Lambert" in prj and all(params.get(k) == v for k, v in _LAMBERT_INEGI.items()):
        return 6372
    raise ZonaInvalida(f"proyección desconocida, revisar antes de cargar: {prj[:120]}")


# SEPOMEX nombra los archivos por abreviatura (CP_Jal.zip); también se acepta la clave (CP_14.zip).
ABREVIATURAS_ESTADO = {
    "ags": "01", "bc": "02", "bcs": "03", "camp": "04", "coah": "05", "col": "06", "chis": "07",
    "chih": "08", "cdmx": "09", "dgo": "10", "gto": "11", "gro": "12", "hgo": "13", "jal": "14",
    "mex": "15", "mich": "16", "mor": "17", "nay": "18", "nl": "19", "oax": "20", "pue": "21",
    "qro": "22", "qroo": "23", "slp": "24", "sin": "25", "son": "26", "tab": "27", "tamps": "28",
    "tlax": "29", "ver": "30", "yuc": "31", "zac": "32",
}


def _estado_del_archivo(ruta: Path) -> str:
    m = re.search(r"(\d{2})", ruta.stem)
    if m and 1 <= int(m.group(1)) <= 32:
        return m.group(1)
    sufijo = ruta.stem.split("_", 1)[-1].lower()
    if sufijo in ABREVIATURAS_ESTADO:
        return ABREVIATURAS_ESTADO[sufijo]
    raise ZonaInvalida(f"{ruta.name}: el nombre debe llevar el estado, como CP_14.zip o CP_Jal.zip")


def leer_codigos_postales(ruta: Path):
    """(cp, geojson, srid) de un CP_XX.zip de SEPOMEX."""
    with zipfile.ZipFile(ruta) as z:
        nombres = z.namelist()
        shp = next((n for n in nombres if n.lower().endswith(".shp")), None)
        if shp is None:
            raise ZonaInvalida(f"{ruta.name} no trae un .shp")
        base = shp[:-4]
        buscar_ext = lambda ext: next((n for n in nombres if n.lower() == (base + ext).lower()), None)  # noqa: E731
        cpg = buscar_ext(".cpg")
        r = shapefile.Reader(shp=io.BytesIO(z.read(shp)), dbf=io.BytesIO(z.read(buscar_ext(".dbf"))),
                             shx=io.BytesIO(z.read(buscar_ext(".shx"))),
                             encoding=z.read(cpg).decode().strip() if cpg else "latin-1")
        prj = buscar_ext(".prj")
        srid = _srid(z.read(prj).decode(errors="replace")) if prj else 4326
    campos = [f[0] for f in r.fields[1:]]
    campo = next((c for c in campos if c.lower() in CAMPOS_CP), None)
    if campo is None:
        raise ZonaInvalida(f"{ruta.name}: ningún campo de CP entre {campos}")
    indice = campos.index(campo)
    for i in range(len(r)):
        cp = str(r.record(i)[indice] or "").strip()
        if re.fullmatch(r"\d{4}", cp):
            cp = "0" + cp  # la Ciudad de México empieza con 0 y a veces se pierde
        forma = r.shape(i)
        if re.fullmatch(r"\d{5}", cp) and forma.points:
            yield cp, json.dumps(forma.__geo_interface__), srid


async def cargar_codigos_postales(pool, ruta: Path) -> dict:
    """Carga (o reemplaza) los CP de un estado y dice cuántos negocios de DENUE del
    estado caen dentro del polígono del CP que declaran: la prueba con datos reales."""
    cve_ent = _estado_del_archivo(ruta)
    filas = list(leer_codigos_postales(ruta))
    if not filas:
        raise ZonaInvalida(f"{ruta.name} no trae ningún CP con polígono")
    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("DELETE FROM codigos_postales WHERE cve_ent = %(e)s", {"e": cve_ent})
            async with conn.cursor() as cur:
                await cur.executemany(
                    """INSERT INTO codigos_postales (cp, cve_ent, geom)
                       VALUES (%(cp)s, %(e)s, ST_Multi(ST_CollectionExtract(ST_MakeValid(
                               ST_Transform(ST_SetSRID(ST_GeomFromGeoJSON(%(gj)s), %(srid)s), 4326)), 3)))
                       ON CONFLICT (cp) DO UPDATE SET geom = ST_Multi(ST_Union(codigos_postales.geom, EXCLUDED.geom)),
                                                      actualizado = now()""",
                    [{"cp": cp, "e": cve_ent, "gj": gj, "srid": srid} for cp, gj, srid in filas])
            cur = await conn.execute(
                """WITH n AS (SELECT codigo_postal AS cp, ST_SetSRID(ST_MakePoint(lon, lat), 4326) AS p
                              FROM fuente_denue_negocios
                              WHERE cve_ent = %(e)s AND lat IS NOT NULL AND codigo_postal ~ '^[0-9]{5}$')
                   SELECT count(*) AS negocios,
                          count(*) FILTER (WHERE EXISTS (SELECT 1 FROM codigos_postales c
                                                         WHERE c.cp = n.cp AND ST_Covers(c.geom, n.p))) AS en_su_cp,
                          (SELECT count(*) FROM codigos_postales WHERE cve_ent = %(e)s) AS cps
                   FROM n""", {"e": cve_ent})
            negocios, en_su_cp, cps = await cur.fetchone()
    return {"cve_ent": cve_ent, "poligonos": len(filas), "cps": cps, "denue_negocios": negocios,
            "denue_en_su_cp": en_su_cp,
            "denue_parte": round(en_su_cp / negocios, 3) if negocios else None}
