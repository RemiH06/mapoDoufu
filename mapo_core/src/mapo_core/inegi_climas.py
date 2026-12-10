"""Climas 1902-2011 de INEGI (rásters a 250 m) resumidos por estado y municipio
(docs/fuentes/inegi-climas.md), para el papel "Clima y ambiente" de /perfil.

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente inegi_climas

INEGI los publica como un zip de zips, un GeoTIFF nacional por variable, calculados con el
Atlas Climático Digital de la UNAM. Mapo no sirve rásteres públicos (plan-nacional.md):
se guardan solo sus resúmenes por zona, como ERA5. De una variable continua, el promedio,
el mínimo y el máximo de los pixeles de la zona; de una categórica (el mes más cálido, la
época de lluvias), la parte de la zona en cada clase. Un pixel cuenta si su centro cae
dentro (`all_touched=False`); una zona más chica que un pixel toma el más cercano. Los
rásters vienen en ITRF2008 (EPSG:8999), que para esto es lo mismo que WGS84.
"""

import json
import tempfile
import zipfile
from pathlib import Path

import numpy as np
import rasterio
from rasterio.mask import mask
from shapely import wkb

from mapo_core import crudos as c
from mapo_core.db import get_pool
from mapo_core.zona import sin_islas_sql

ZIP = "inegi/clima/climas_1902-2011.zip"
MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre",
         "noviembre", "diciembre"]
# variable de Mapo -> (archivo de INEGI, etiquetas si es categórica)
VARIABLES = {
    "temperatura_media": ("temperatura_anual", None),            # °C
    "temperatura_mes_calido": ("temperatura_maxima", None),      # °C del mes más cálido
    "temperatura_mes_frio": ("temperatura_minima", None),        # °C del mes más frío
    "lluvia_anual": ("precipitacion_anual", None),               # mm
    "lluvia_mes_lluvioso": ("precipitacion_maxima", None),       # mm del mes más lluvioso
    "lluvia_mes_seco": ("precipitacion_minima", None),           # mm del mes más seco
    "lluvia_invernal": ("precipitacion_invernal", None),         # % de la lluvia del año
    "indice_lang": ("indice_de_lang", None),                     # lluvia anual entre temperatura media
    "mes_calido": ("mes_de_temperatura_maxima", dict(enumerate(MESES, 1))),
    "mes_frio": ("mes_de_temperatura_minima", dict(enumerate(MESES, 1))),
    "mes_lluvioso": ("mes_de_precipitacion_maxima", dict(enumerate(MESES, 1))),
    "mes_seco": ("mes_de_precipitacion_minima", dict(enumerate(MESES, 1))),
    "epoca_lluvias": ("epoca_de_lluvia", {0: "invierno", 1: "verano", 2: "intermedia"}),
    "oscilacion": ("oscilacion_termica", {0: "poca oscilación", 1: "extremoso", 2: "muy extremoso",
                                          3: "isotermal"}),
    "marcha_ganges": ("marcha_ganges", {0: "sin marcha tipo Ganges", 1: "con marcha tipo Ganges"}),
}


def extraer(origen: Path, destino: Path) -> dict[str, Path]:
    """Los GeoTIFF de cada variable, sacados del zip de zips a una carpeta temporal."""
    rutas = {}
    with zipfile.ZipFile(origen) as externo:
        for variable, (archivo, _) in VARIABLES.items():
            base = f"{archivo}_1902-2011"
            interno = destino / f"{base}.zip"
            interno.write_bytes(externo.read(f"{base}.zip"))
            with zipfile.ZipFile(interno) as z:
                miembro = f"{base}/conjunto_de_datos/{base}.tif"
                rutas[variable] = Path(z.extract(miembro, destino))
            interno.unlink()
    return rutas


def resumen(datos: np.ndarray, etiquetas: dict | None) -> dict | None:
    """Promedio, mínimo y máximo, o la parte de cada clase, de los pixeles válidos."""
    if datos.size == 0:
        return None
    if etiquetas is None:
        return {"valor": float(datos.mean()), "minimo": float(datos.min()), "maximo": float(datos.max()),
                "clases": None, "celdas": int(datos.size)}
    valores, cuantos = np.unique(datos, return_counts=True)
    clases = {etiquetas.get(int(v), str(int(v))): round(100 * int(n) / datos.size, 1)
              for v, n in sorted(zip(valores, cuantos, strict=True), key=lambda x: -x[1])}
    return {"valor": None, "minimo": None, "maximo": None, "clases": clases, "celdas": int(datos.size)}


def de_zona(fuente, geometria, etiquetas: dict | None) -> dict | None:
    try:
        recorte, _ = mask(fuente, [geometria], crop=True, filled=False)
    except ValueError:  # la zona queda fuera del ráster
        return None
    banda = recorte[0]
    datos = banda.compressed() if np.ma.isMaskedArray(banda) else banda.ravel()
    if datos.size == 0:  # más chica que un pixel: el del centro
        punto = geometria.representative_point()
        fila, columna = fuente.index(punto.x, punto.y)
        valor = fuente.read(1, window=((fila, fila + 1), (columna, columna + 1)))
        datos = valor[valor != fuente.nodata].ravel() if fuente.nodata is not None else valor.ravel()
        r = resumen(datos, etiquetas)
        return r and {**r, "celdas": 0}
    return resumen(datos, etiquetas)


async def zonas() -> list[tuple[str, str, object]]:
    pool = await get_pool()
    async with pool.connection() as conn:
        # Sin sus islas lejanas deshabitadas, como ERA5 (zona.sin_islas_sql).
        cur = await conn.execute(f"""
            SELECT 'estado', cve_ent, ST_AsBinary({sin_islas_sql("geom")}) FROM entidades WHERE geom IS NOT NULL
            UNION ALL SELECT 'municipio', cvegeo, ST_AsBinary({sin_islas_sql("geom")})
            FROM municipios WHERE geom IS NOT NULL""")
        return [(nivel, clave, wkb.loads(bytes(g))) for nivel, clave, g in await cur.fetchall()]


async def cargar(crudos: Path) -> dict:
    origen = crudos / ZIP
    if not origen.exists():
        raise c.CrudoFaltante(f"No está {origen}: bajarlo de INEGI (Climas 1902-2011, ráster)")
    todas = await zonas()
    filas = []
    with tempfile.TemporaryDirectory() as tmp:
        rutas = extraer(origen, Path(tmp))
        for variable, ruta in rutas.items():
            etiquetas = VARIABLES[variable][1]
            with rasterio.open(ruta) as fuente:
                for nivel, clave, geometria in todas:
                    r = de_zona(fuente, geometria, etiquetas)
                    if r:
                        filas.append([nivel, clave, variable, r["valor"], r["minimo"], r["maximo"],
                                      json.dumps(r["clases"], ensure_ascii=False) if r["clases"] else None,
                                      r["celdas"]])
    n = await c.reemplazar("fuente_inegi_climas", [
        "nivel", "clave", "variable", "valor", "minimo", "maximo", "clases", "celdas"], filas)
    return {"filas": n, "zonas": len(todas), "variables": len(VARIABLES)}
