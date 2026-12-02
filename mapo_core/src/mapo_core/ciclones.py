"""Ciclones tropicales de HURDAT2 (Centro Nacional de Huracanes de NOAA): Atlántico desde
1851 y Pacífico nororiental desde 1949, un punto cada 6 horas por ciclón, con su viento,
presión, estado y la marca de toque en tierra. Ver docs/fuentes/ciclones.md.

Los crudos (`<crudos>/riesgo/ciclones/hurdat2-*.txt`) se bajan de nhc.noaa.gov/data/hurdat.
La categoría Saffir-Simpson se calcula del viento máximo sostenido (nudos) solo cuando el
estado es huracán (`HU`); un ciclón extratropical con viento fuerte no es huracán.
"""

from __future__ import annotations

import datetime as dt
from pathlib import Path

from mapo_core import crudos as c

CARPETA = "riesgo/ciclones"
# Umbrales de viento (nudos) de las categorías 1 a 5 de Saffir-Simpson.
SAFFIR_SIMPSON = (64, 83, 96, 113, 137)


def categoria(estado: str, viento_kt: int | None) -> int | None:
    if estado != "HU" or viento_kt is None:
        return None
    return sum(viento_kt >= umbral for umbral in SAFFIR_SIMPSON)


def _coordenada(texto: str) -> float:
    """'20.2N' -> 20.2; '106.3W' -> -106.3."""
    texto = texto.strip()
    valor = float(texto[:-1])
    return -valor if texto[-1] in "SW" else valor


def _entero(texto: str) -> int | None:
    n = int(texto.strip())
    return None if n == -999 else n


def leer(archivo: Path):
    cuenca = "pacifico" if "nepac" in archivo.name else "atlantico"
    ciclon = nombre = None
    for linea in archivo.read_text(encoding="utf-8").splitlines():
        partes = [p.strip() for p in linea.split(",")]
        if len(partes) < 8:  # encabezado: EP011949, UNNAMED, 7,
            ciclon, nombre = partes[0], partes[1].title()
            continue
        fecha = dt.datetime.strptime(partes[0] + partes[1], "%Y%m%d%H%M").replace(tzinfo=dt.UTC)
        estado, viento = partes[3], _entero(partes[6])
        lat, lon = _coordenada(partes[4]), _coordenada(partes[5])
        yield [ciclon, nombre, cuenca, fecha, partes[2] or None, estado, viento, _entero(partes[7]),
               categoria(estado, viento), c.punto_ewkb(lon, lat)]


async def cargar(crudos: Path) -> dict:
    archivos = sorted((crudos / CARPETA).glob("hurdat2-*.txt"))
    cuencas = {"nepac" in a.name for a in archivos}
    if cuencas != {True, False}:
        raise c.CrudoFaltante(f"Faltan los HURDAT2 del Atlántico y del Pacífico en {crudos / CARPETA}")
    puntos = await c.reemplazar("fuente_ciclones_puntos", [
        "ciclon", "nombre", "cuenca", "fecha_hora", "registro", "estado", "viento_kt", "presion_mb",
        "categoria", "geom"], (f for a in archivos for f in leer(a)))
    por = await c.consulta("""SELECT cuenca, count(DISTINCT ciclon), min(fecha_hora)::date, max(fecha_hora)::date
                              FROM fuente_ciclones_puntos GROUP BY 1""")
    return {"puntos": puntos, "archivos": [a.name for a in archivos],
            "por_cuenca": {k: {"ciclones": n, "desde": str(a), "hasta": str(b)} for k, n, a, b in por}}
