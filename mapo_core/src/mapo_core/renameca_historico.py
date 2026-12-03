"""RENAMECA, todos los monitoreos (2012-2025): cada resultado de cada muestreo, para tener
la calidad del agua año por año. Ver docs/fuentes/renameca.md.

`scripts/renameca/xlsb_a_csv.py` convierte el .xlsb de Conagua (bajado a mano) a
`<crudos>/agua/renameca_monitoreos/{sitios,parametros}.csv` y `resultados.csv.gz`. Un
resultado puede ser un número, un límite ("<0.0002": bajo el límite de detección;
">24196": por encima del máximo que el método cuenta) o un texto ("AUSENTE"). El límite se
guarda en `valor` con `censura` ('<' o '>'): no es una medición, y nunca se promedia como
si lo fuera. La tabla resumida 2012-2025 de siempre sigue en `fuente_renameca_sitios`.
"""

from __future__ import annotations

import csv
import gzip
import re
from pathlib import Path

from mapo_core import crudos as c

CARPETA = "agua/renameca_monitoreos"
CENSURA = re.compile(r"^([<>])\s*([\d.]+)$")


def resultado(texto: str) -> tuple[float | None, str | None, str | None]:
    """(valor, censura, texto)."""
    t = (texto or "").strip()
    if (n := c.numero(t)) is not None:
        return n, None, None
    if m := CENSURA.match(t):
        return float(m.group(2)), m.group(1), None
    return None, None, t or None


def leer_sitios(crudos: Path):
    with open(c.ruta(crudos, f"{CARPETA}/sitios.csv"), encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            lon, lat = c.numero(r["LONGITUD"]), c.numero(r["LATITUD"])
            yield [r["CLAVE SITIO"], c.texto(r["NOMBRE DEL SITIO"]), c.texto(r["CUENCA"]), c.texto(r["CLAVE ACUÍFERO"]),
                   c.texto(r["ACUÍFERO"]), c.texto(r["ESTADO"]), c.texto(r["MUNICIPIO"]), c.texto(r["CUERPO DE AGUA"]),
                   c.texto(r["TIPO DE CUERPO DE AGUA"]), c.texto(r["SUBTIPO CUERPO AGUA"]),
                   c.punto_ewkb(lon, lat) if c.en_mexico(lon, lat) else None]


def leer_parametros(crudos: Path):
    with open(c.ruta(crudos, f"{CARPETA}/parametros.csv"), encoding="utf-8", newline="") as f:
        vistos = set()
        for r in csv.DictReader(f):
            clave = c.texto(r["CLAVE PARÁMETRO"])
            if clave and clave not in vistos:
                vistos.add(clave)
                yield [clave, c.texto(r["NOMBRE PARÁMETRO"]), c.texto(r["UNIDAD DE MEDIDA"])]


def leer_resultados(crudos: Path):
    with gzip.open(c.ruta(crudos, f"{CARPETA}/resultados.csv.gz"), "rt", encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            valor, censura, texto = resultado(r["valor"])
            fecha = r["fecha"] if re.fullmatch(r"\d{4}-\d{2}-\d{2}", r["fecha"]) else None
            anio = int(r["anio"]) if r["anio"].isdigit() else (int(fecha[:4]) if fecha else None)
            yield [r["clave_sitio"], r["clave_monitoreo"], fecha, anio, r["parametro"], valor, censura, texto]


async def cargar(crudos: Path) -> dict:
    sitios = await c.reemplazar("fuente_renameca_historico_sitios", [
        "clave", "nombre", "cuenca", "clave_acuifero", "acuifero", "estado", "municipio", "cuerpo_agua", "tipo",
        "subtipo", "geom"], leer_sitios(crudos))
    parametros = await c.reemplazar("fuente_renameca_parametros", ["clave", "nombre", "unidad"],
                                    leer_parametros(crudos))
    resultados = await c.reemplazar("fuente_renameca_resultados", [
        "clave_sitio", "clave_monitoreo", "fecha", "anio", "parametro", "valor", "censura", "texto"],
        leer_resultados(crudos))
    por = await c.consulta("""SELECT anio, count(DISTINCT clave_sitio), count(DISTINCT clave_monitoreo)
                              FROM fuente_renameca_resultados GROUP BY 1 ORDER BY 1""")
    return {"sitios": sitios, "parametros": parametros, "resultados": resultados,
            "por_anio": {a: {"sitios": s, "muestreos": m} for a, s, m in por}}
