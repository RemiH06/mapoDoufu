"""Índice de marginación urbana 2020 de CONAPO por AGEB (docs/fuentes/marginacion-urbana.md).

    uv run scripts/conapo/imu_a_csv.py imu_2020_ageb.zip imu_2020_ageb.csv
    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente marginacion

Cinco grados, de muy bajo a muy alto, con 11 indicadores del censo 2020. En /perfil va
junto al rezago social de CONEVAL, cada uno por su lado: miden cosas parecidas con
indicadores distintos y no se juntan.
"""

import csv
from pathlib import Path

from mapo_core import crudos as c

CSV = "marginacion/imu_2020_ageb.csv"
GRADOS = ("Muy bajo", "Bajo", "Medio", "Alto", "Muy alto")
MINIMO_AGEBS = 45_000  # CONAPO publica 50,790


def leer(ruta: Path) -> list[list]:
    filas = []
    with open(ruta, encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            if r["grado"] not in GRADOS:
                raise c.CrudoFaltante(f"grado desconocido en {r['cvegeo']}: {r['grado']!r}")
            filas.append([r["cvegeo"], r["cve_ent"], r["cve_mun"], float(r["pobtot"]) if r["pobtot"] else None,
                          float(r["indice"]) if r["indice"] else None, r["grado"], r["indicadores"]])
    return filas


async def cargar(crudos: Path) -> dict:
    ruta = crudos / CSV
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: correr scripts/conapo/imu_a_csv.py sobre IMU_2020.zip")
    filas = leer(ruta)
    if len(filas) < MINIMO_AGEBS:
        raise c.CrudoFaltante(f"solo {len(filas)} AGEB: CONAPO publica 50,790")
    n = await c.reemplazar("fuente_marginacion_ageb", [
        "cvegeo", "cve_ent", "cve_mun", "pobtot", "indice", "grado", "indicadores"], filas)
    return {"agebs": n, "por_grado": {g: sum(1 for f in filas if f[5] == g) for g in GRADOS}}
