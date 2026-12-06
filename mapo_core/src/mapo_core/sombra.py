"""Altura de edificios y sombra sobre la banqueta por manzana (docs/producto/caminabilidad.md,
"Edificios y sombra").

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente sombra

El cálculo es de `scripts/caminabilidad/edificios.py --paso sombra` (Open Buildings 2.5D de
Google, 2023, a 4 m), una vez por metrópoli; aquí solo se carga su CSV. Solo los edificios
dan sombra: ni árboles ni relieve.
"""

from __future__ import annotations

import csv
from pathlib import Path

from mapo_core import crudos as c

ARCHIVO = "caminabilidad/sombra_manzanas.csv"
HORAS = ["sombra_jun_09", "sombra_jun_12", "sombra_jun_15", "sombra_dic_09", "sombra_dic_12", "sombra_dic_15"]
COLUMNAS = ["cvegeo", "metropoli", "px_banqueta", "edificio_pct", "altura_media_m", "altura_max_m", *HORAS]
MINIMO = 300_000  # siete metrópolis: cerca de 800 mil manzanas


def leer(ruta: Path) -> list[list]:
    def num(v: str) -> float | None:
        return float(v) if v not in ("", "nan") else None

    with open(ruta, encoding="utf-8", newline="") as f:
        filas = [[r["cvegeo"], r["metropoli"], int(float(r["px_banqueta"])),
                  *(num(r[k]) for k in COLUMNAS[3:])] for r in csv.DictReader(f)]
    if any(len(r[0]) != 16 for r in filas):
        raise c.CrudoFaltante(f"{ruta.name}: hay claves de manzana que no son de 16")
    return filas


async def cargar(crudos: Path) -> dict:
    ruta = crudos / ARCHIVO
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: correr scripts/caminabilidad/edificios.py --paso sombra")
    filas = leer(ruta)
    if len(filas) < MINIMO:
        raise c.CrudoFaltante(f"solo {len(filas)} manzanas con sombra")
    n = await c.reemplazar("fuente_sombra_manzana", COLUMNAS, filas)
    return {"manzanas": n, "metropolis": len({f[1] for f in filas})}
