"""Capas temáticas 1:1 000 000 de INEGI: climas (unidades climáticas, humedad del suelo,
canícula, isotermas, isoyetas y evapotranspiración) y fisiografía (provincias,
subprovincias y sistemas de topoformas). Ver docs/fuentes/inegi-tematico.md.

Se bajan a mano de INEGI a `<crudos>/inegi/clima/` y `<crudos>/inegi/fisiografia/`; los de
fisiografía traen el shapefile dentro de otro zip. Cada objeto guarda su clave, nombre,
valor numérico si lo hay (grados, milímetros) y todos sus atributos. Los rásters de
Climas 1902-2011 y las estaciones de extremos climáticos se quedan en los crudos.
"""

from __future__ import annotations

import tempfile
import zipfile
from pathlib import Path

from mapo_core import crudos as c

# (zip, nombre del .shp, capa, campo de clave, campo de nombre, campo de valor numérico)
CAPAS = (
    # CLAVE es la fórmula de Köppen modificada por García ("(A)C(w1)(w)"); TIPO_C, el nombre.
    ("clima/unidades_climaticas_1m.zip", "unidadesclimaticas", "clima", "CLAVE", "TIPO_C", None),
    ("clima/humedad_suelo_1m.zip", "humedadsuelo", "humedad_suelo", "HUMEDAD", "MESES", None),
    # Solo las áreas con canícula: la capa no trae intensidad ni duración.
    ("clima/canicula_1m.zip", "canicula", "canicula", "CLAVE", None, None),
    ("clima/temperatura_media_anual_1m.zip", "temp", "isoterma", None, None, "TEMP_°C"),
    ("clima/precipitacion_media_anual_1m.zip", "precipitacion", "isoyeta", "CLAVE", None, "CLAVE"),  # mm
    ("clima/evapotranspiracion_1m.zip", "evapotranspiracion", "evapotranspiracion", None, None, "EVAPOTRA"),
    ("fisiografia/provincias_1m.zip", "provincias", "provincia_fisiografica", "CLAVE", "NOMBRE", None),
    ("fisiografia/subprovincias_1m.zip", "subprovincias", "subprovincia_fisiografica", "CLAVE", "NOMBRE", None),
    ("fisiografia/topoformas_1m.zip", "topoformas", "topoforma", "CLAVE", "NOMBRE", None),
)
# Lo que no es una clase de la capa: cuerpos de agua, "P/E" y "S/It" en la fisiografía,
# "CANEVA" en las isoyetas.
FUERA = {"H2O", "P/E", "S/It", "CANEVA", "N/A"}


def _registros(zip_ruta: Path, contiene: str):
    """Los de fisiografía traen el shapefile dentro de otro zip."""
    with zipfile.ZipFile(zip_ruta) as z:
        internos = [n for n in z.namelist() if n.lower().endswith(".zip")]
        if not internos:
            yield from c.shapefile_en_zip(zip_ruta, contiene)
            return
        with tempfile.TemporaryDirectory() as tmp:
            yield from c.shapefile_en_zip(Path(z.extract(internos[0], tmp)), contiene)


def _campo(a: dict, nombre: str | None):
    """El campo por nombre, sin distinguir mayúsculas (`TEMP_°C` llega con el ° roto)."""
    if nombre is None:
        return None
    if nombre in a:
        return a[nombre]
    return next((v for k, v in a.items() if k.upper().startswith(nombre.split("_")[0].upper())), None)


def leer(crudos: Path):
    for archivo, contiene, capa, clave, nombre, valor in CAPAS:
        for a, g in _registros(c.ruta(crudos, "inegi/" + archivo), contiene):
            k = c.texto(_campo(a, clave))
            if g is None or k in FUERA or c.texto(_campo(a, valor)) in FUERA:
                continue
            yield [capa, k, c.texto(_campo(a, nombre)), c.numero(_campo(a, valor)),
                   c.jsonb({x: v for x, v in a.items() if c.texto(v) is not None}), c.ewkb(g)]


async def cargar(crudos: Path) -> dict:
    n = await c.reemplazar("fuente_inegi_tematico", ["capa", "clave", "nombre", "valor", "atributos", "geom"],
                           leer(crudos))
    por = await c.consulta("""SELECT capa, count(*), count(DISTINCT coalesce(clave, valor::text)), min(valor), max(valor)
                              FROM fuente_inegi_tematico GROUP BY 1 ORDER BY 1""")
    return {"objetos": n, "por_capa": {k: {"n": m, "clases": d, "min": a, "max": b} for k, m, d, a, b in por}}
