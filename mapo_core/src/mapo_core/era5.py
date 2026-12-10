"""Clima de ERA5 (Copernicus) por estado y municipio. Ver docs/fuentes/era5.md.

Los crudos los baja `scripts/era5/bajar.py` a `<crudos>/clima/era5/`:

- `era5-land/<variable>_<año>.nc`: ERA5-Land, promedio mensual a 0.1°, 1995 a 2024.
  Se guarda mes por mes en `fuente_era5_mensual`.
- `era5-hora/<variable>_<año>.nc`: ERA5, promedio mensual de cada hora del día a 0.25°,
  2015 a 2024. Se guarda el promedio de los años por mes y hora (UTC) en
  `fuente_era5_hora`: el régimen de viento, temperatura y nubosidad a lo largo del día.

Cada zona (los 32 estados y los municipios cargados) promedia las celdas cuyo centro cae
dentro, sin sus islas lejanas deshabitadas (`zona.sin_islas_sql`: Socorro entraba en
Tecomán), sin pesos (dentro de un estado el área de una celda cambia menos de 2 %). Una
zona más chica que una celda toma la celda más cercana a su centro, y `celdas` lo dice
(0). Es reanálisis: describe el clima de la celda, no lo que mide una estación.
"""

from __future__ import annotations

import calendar
import datetime as dt
from pathlib import Path

import numpy as np
import rasterio

from mapo_core import crudos as c
from mapo_core.db import get_pool
from mapo_core.zona import sin_islas_sql

CARPETA = "clima/era5"
# archivo -> (variable en Mapo, conversión del valor crudo)
LAND = {
    "2m_temperature": ("temperatura", "kelvin"),        # °C
    "total_precipitation": ("precipitacion", "lluvia"), # mm en el mes
    "10m_u_component_of_wind": ("viento_u", None),      # m/s, hacia el este
    "10m_v_component_of_wind": ("viento_v", None),      # m/s, hacia el norte
}
HORA = {
    "2m_temperature": ("temperatura", "kelvin"),
    "10m_u_component_of_wind": ("viento_u", None),
    "10m_v_component_of_wind": ("viento_v", None),
    "instantaneous_10m_wind_gust": ("rafaga", None),  # el promedio mensual no trae la de post-proceso
    "total_cloud_cover": ("nubes", "fraccion"),  # % del cielo cubierto
}


def convertir(valor: np.ndarray, conversion: str | None, fecha: dt.date) -> np.ndarray:
    """ERA5-Land mensual da la lluvia como promedio diario en metros: el total del mes
    son esos metros por los días del mes, en milímetros."""
    if conversion == "kelvin":
        return valor - 273.15
    if conversion == "fraccion":
        return valor * 100
    if conversion == "lluvia":
        return valor * 1000 * calendar.monthrange(fecha.year, fecha.month)[1]
    return valor


def leer(archivo: Path, conversion: str | None):
    """[(fecha UTC, matriz convertida)] y la transformación de la malla."""
    with rasterio.open(archivo) as d:
        salida = []
        for banda in range(1, d.count + 1):
            fecha = dt.datetime.fromtimestamp(int(d.tags(banda)["NETCDF_DIM_valid_time"]), dt.UTC)
            salida.append((fecha, convertir(d.read(banda).astype("float64"), conversion, fecha.date())))
        return salida, d.transform, (d.height, d.width)


def promedio(matriz: np.ndarray, celdas: np.ndarray) -> float | None:
    """Promedio de las celdas con valor; None si todas son mar o faltan."""
    valores = matriz.ravel()[celdas]
    valores = valores[~np.isnan(valores)]
    return float(valores.mean()) if valores.size else None


async def asignar(transform, forma: tuple[int, int]) -> dict[tuple[str, str], tuple[np.ndarray, int]]:
    """Por zona, los índices de las celdas cuyo centro cae dentro, o la más cercana a su
    centro si ninguna cae (y entonces 0 celdas)."""
    alto, ancho = forma
    filas, columnas = np.mgrid[0:alto, 0:ancho]
    lon = transform.c + (columnas + 0.5) * transform.a
    lat = transform.f + (filas + 0.5) * transform.e
    pool = await get_pool()
    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("CREATE TEMP TABLE era5_celdas (i INTEGER, geom geometry(Point, 4326)) ON COMMIT DROP")
            async with conn.cursor().copy("COPY era5_celdas (i, geom) FROM STDIN") as copia:
                for i, (x, y) in enumerate(zip(lon.ravel(), lat.ravel(), strict=True)):
                    await copia.write_row([i, c.punto_ewkb(float(x), float(y))])
            await conn.execute("CREATE INDEX ON era5_celdas USING gist (geom)")
            cur = await conn.execute(f"""
                WITH zonas AS (SELECT 'estado' AS nivel, cve_ent AS clave, {sin_islas_sql("geom")} AS geom
                               FROM entidades
                               UNION ALL SELECT 'municipio', cvegeo, {sin_islas_sql("geom")} FROM municipios)
                SELECT z.nivel, z.clave, array_agg(e.i) FILTER (WHERE e.i IS NOT NULL),
                       (SELECT e2.i FROM era5_celdas e2 ORDER BY e2.geom <-> ST_PointOnSurface(z.geom) LIMIT 1)
                FROM zonas z LEFT JOIN era5_celdas e ON ST_Contains(z.geom, e.geom)
                GROUP BY z.nivel, z.clave, z.geom""")
            filas_zona = await cur.fetchall()
    return {(nivel, clave): (np.array(dentro), len(dentro)) if dentro else (np.array([cercana]), 0)
            for nivel, clave, dentro, cercana in filas_zona}


def _archivos(carpeta: Path, variables: dict) -> list[tuple[Path, str, str | None]]:
    salida = []
    for prefijo, (variable, conversion) in variables.items():
        salida += [(p, variable, conversion) for p in sorted(carpeta.glob(f"{prefijo}_*.nc"))]
    if not salida:
        raise c.CrudoFaltante(f"No hay NetCDF en {carpeta}: correr scripts/era5/bajar.py")
    return salida


async def cargar(crudos: Path) -> dict:
    raiz = crudos / CARPETA
    resumen = {}

    # Mes por mes (ERA5-Land).
    archivos = _archivos(raiz / "era5-land", LAND)
    _, transform, forma = leer(archivos[0][0], None)
    zonas = await asignar(transform, forma)
    filas = []
    for archivo, variable, conversion in archivos:
        for fecha, matriz in leer(archivo, conversion)[0]:
            for (nivel, clave), (celdas, n) in zonas.items():
                filas.append([nivel, clave, variable, fecha.year, fecha.month, promedio(matriz, celdas), n])
    resumen["mensual"] = await c.reemplazar("fuente_era5_mensual", [
        "nivel", "clave", "variable", "anio", "mes", "valor", "celdas"], filas)
    del filas

    # Promedio de los años por mes y hora (ERA5 por hora del día).
    archivos = _archivos(raiz / "era5-hora", HORA)
    _, transform, forma = leer(archivos[0][0], None)
    zonas = await asignar(transform, forma)
    # Los años con dato van en una máscara de bits: un set por zona, variable, mes y hora
    # (3.6 millones con la nubosidad) no cabía en la memoria de las pruebas.
    sumas: dict[tuple, list] = {}
    for archivo, variable, conversion in archivos:
        for fecha, matriz in leer(archivo, conversion)[0]:
            for zona, (celdas, n) in zonas.items():
                valor = promedio(matriz, celdas)
                if valor is not None:
                    s = sumas.setdefault((*zona, variable, fecha.month, fecha.hour), [0.0, 0, 0, n])
                    s[0] += valor
                    s[1] += 1
                    s[2] |= 1 << (fecha.year - 1900)
    resumen["hora"] = await c.reemplazar("fuente_era5_hora", [
        "nivel", "clave", "variable", "mes", "hora_utc", "valor", "anios", "celdas"],
        ([*k, s[0] / s[1], s[2].bit_count(), s[3]] for k, s in sumas.items()))
    resumen["zonas"] = len(zonas)
    return resumen
