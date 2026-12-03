"""Fenómenos geológicos registrados por INEGI: el Inventario Nacional de Fenómenos
Geológicos (tercera edición: movimientos en masa, sismos, volcanes, inundaciones;
subsidencia de 2023) y la tasa de erosión de playas del conjunto de erosión costera.
Ver docs/fuentes/riesgo-geologico.md.

Son inventarios de lo observado (puntos y líneas), no polígonos de susceptibilidad: dicen
dónde ha pasado, no dónde puede pasar. Cada registro guarda sus atributos originales.
Los zips vienen en Lambert y UTM de ITRF 2008; `crudos.shapefile_en_zip` los pasa a
grados. Se omiten el conjunto de movimientos en masa 2012-2022 y la subsidencia de 2012:
el inventario de 2023 los incluye y actualiza.
"""

from __future__ import annotations

import datetime as dt
import re
from pathlib import Path

from mapo_core import crudos as c

INVENTARIO = "inegi/geologia/inventario_fenomenos_geologicos_v3.zip"
EROSION = "inegi/geologia/susceptibilidad_erosion_costera_250k.zip"
# (zip, nombre del .shp, capa en Mapo, campo de tipo, campo de clase, campo de magnitud, campo de fecha)
CAPAS = (
    (INVENTARIO, "movimiento_masa_infg_v3", "movimiento_masa", "TIPO", "CLASE", None, "REGISTRO"),
    (INVENTARIO, "sismo_infg_v3", "sismo", None, "INTENSIDAD", "MAGNITUD", "REGISTRO"),
    (INVENTARIO, "aparato_volcanico_infg_v3", "volcan", "TIPO", "COND", None, None),
    (INVENTARIO, "inundacion_infg_v3", "inundacion", "FACTOR", "MAGNITUD", None, "REGISTRO"),
    (INVENTARIO, "subsidencia_linea_infg_2023", "subsidencia_linea", "CAUSA", "INTENSIDAD", None, "ANO"),
    (INVENTARIO, "subsidencia_punto_infg_2023", "subsidencia_punto", "CAUSA", "INTENSIDAD", None, "ANO"),
    (EROSION, "erosion_playa", "erosion_playa", "CONDICION", "CALIF_P", "TASA", None),
)
SIN_DATO = {"", "N", "N/A", "N/D", "NA", "ND"}


def _texto(valor) -> str | None:
    t = c.texto(valor)
    return None if t is None or t.upper() in SIN_DATO else t


def anio(valor) -> int | None:
    """De '09/02/2008', '2008-02-09', '2008' o una fecha; None si no hay año creíble."""
    if isinstance(valor, (dt.date, dt.datetime)):
        return valor.year
    m = re.search(r"(1[5-9]\d{2}|20\d{2})", str(valor or ""))
    return int(m.group(1)) if m else None


def leer(crudos: Path):
    for archivo, shp, capa, tipo, clase, magnitud, fecha in CAPAS:
        for a, g in c.shapefile_en_zip(c.ruta(crudos, archivo), shp):
            if g is None:
                continue
            yield [capa, _texto(a.get(tipo)) if tipo else None, _texto(a.get(clase)) if clase else None,
                   c.numero(a.get(magnitud)) if magnitud else None, anio(a.get(fecha)) if fecha else None,
                   c.jsonb({k: v for k, v in a.items() if _texto(v) is not None}), c.ewkb(g)]


async def cargar(crudos: Path) -> dict:
    n = await c.reemplazar("fuente_fenomenos_geologicos", [
        "capa", "tipo", "clase", "magnitud", "anio", "atributos", "geom"], leer(crudos))
    por = await c.consulta("""SELECT capa, count(*), min(anio), max(anio), max(magnitud)
                              FROM fuente_fenomenos_geologicos GROUP BY 1 ORDER BY 2 DESC""")
    return {"registros": n, "por_capa": {k: {"n": m, "desde": a, "hasta": b, "magnitud_max": x}
                                          for k, m, a, b, x in por}}
