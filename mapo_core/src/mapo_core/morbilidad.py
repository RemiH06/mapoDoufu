"""Enfermedades de origen hídrico por estado: incidencia del Anuario de Morbilidad de la
Dirección General de Epidemiología, 2010 en adelante. Ver docs/fuentes/morbilidad.md.

El CSV lo arma `scripts/morbilidad/pdfs_a_csv.py` de los PDF del anuario y queda en
`<crudos>/salud/morbilidad/morbilidad.csv`. Son tasas por 100 mil habitantes de casos
probables notificados (Sistema de Notificación Semanal), por estado y grupo de edad: no
son casos confirmados. "Ausencia de notificación" no es cero.
"""

from __future__ import annotations

import csv
from pathlib import Path

from mapo_core import crudos as c

ARCHIVO = "salud/morbilidad/morbilidad.csv"
GRUPOS = {"<1", "1-4", "5-9", "10-14", "15-19", "20-24", "25-44", "45-49", "50-59", "60-64", "65+", "total"}


def leer(crudos: Path) -> list[list]:
    ruta = c.ruta(crudos, ARCHIVO)
    with open(ruta, encoding="utf-8", newline="") as f:
        filas = list(csv.DictReader(f))
    salida = []
    for r in filas:
        if r["grupo_edad"] not in GRUPOS or len(r["cve_ent"]) != 2:
            raise c.CrudoFaltante(f"renglón inesperado en {ARCHIVO}: {r}")
        salida.append([int(r["anio"]), r["clave"], r["enfermedad"], r["cve_ent"], r["grupo_edad"],
                       c.numero(r["incidencia"]), r["nota"] or None])
    estados = {f[3] for f in salida}
    if len(estados) != 33:
        raise c.CrudoFaltante(f"{ARCHIVO}: {len(estados)} claves de estado, se esperaban 32 y el nacional (00)")
    return salida


async def cargar(crudos: Path) -> dict:
    filas = leer(crudos)
    n = await c.reemplazar("fuente_morbilidad_estatal", [
        "anio", "clave", "enfermedad", "cve_ent", "grupo_edad", "incidencia", "nota"], filas)
    return {"renglones": n, "anios": sorted({f[0] for f in filas}), "enfermedades": len({f[1] for f in filas}),
            "sin_notificacion": sum(f[6] is not None for f in filas)}
