"""Calle a pie en metros por manzana (docs/producto/caminabilidad.md, "Calles en metros").

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente frentes

El cálculo es de `scripts/caminabilidad/calles.py --paso frentes`, por estado: el Entorno Urbano
2020 con las líneas de los frentes del Marco Geoestadístico 2020. Aquí solo se carga su CSV, ya
junto.
"""

from __future__ import annotations

import csv
from pathlib import Path

from mapo_core import crudos as c

ARCHIVO_FRENTES = "caminabilidad/frentes_manzanas.csv"
ELEMENTOS = ("banqueta", "rampa", "paso_peatonal", "alumbrado", "arboles", "restriccion_peatones", "alumbrado_calle")
COLUMNAS_FRENTES = ["cvegeo", "m_calle", *(f"m_{e}{s}" for e in ELEMENTOS for s in ("", "_dato"))]
MINIMO_FRENTES = 1_000_000  # como el entorno urbano: el país


def leer(ruta: Path) -> list[list]:
    """Filas del CSV en el orden de `COLUMNAS_FRENTES`: la clave y los metros, enteros."""
    with open(ruta, encoding="utf-8", newline="") as f:
        filas = [[r["cvegeo"], *(int(r[k]) for k in COLUMNAS_FRENTES[1:])] for r in csv.DictReader(f)]
    if any(len(r[0]) != 16 for r in filas):
        raise c.CrudoFaltante(f"{ruta.name}: hay claves de manzana que no son de 16")
    return filas


async def cargar_frentes(crudos: Path) -> dict:
    ruta = crudos / ARCHIVO_FRENTES
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: correr scripts/caminabilidad/calles.py --paso frentes y juntar")
    filas = leer(ruta)
    if len(filas) < MINIMO_FRENTES:
        raise c.CrudoFaltante(f"solo {len(filas):,} manzanas en {ruta.name}: se esperan {MINIMO_FRENTES:,} o más")
    return {"manzanas": await c.reemplazar("fuente_frentes_manzana", COLUMNAS_FRENTES, filas)}

