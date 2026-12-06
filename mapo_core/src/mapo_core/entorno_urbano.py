"""Características del Entorno Urbano 2020 de INEGI por manzana (docs/producto/caminabilidad.md,
"Infraestructura peatonal").

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente entorno

El censo recorrió cada frente de manzana de las localidades de 2,500 habitantes y más y de las
cabeceras municipales (febrero de 2020) y anotó si en ese lado hay banqueta, rampa, árboles...
Los microdatos traen un renglón por frente (`TR_VIALIDAD_EU_NN.csv`, en los zips
`entorno/Censo2020_CEU_{abr}_csv.zip`, `scripts/crudos-ambientales.tsv`). Aquí se resumen por
manzana: de sus frentes que son calle y traen dato, el % que tiene cada elemento. Lo rural no
tiene: queda sin renglón, que en pantalla es "sin dato", nunca cero.
"""

from __future__ import annotations

import csv
import io
import zipfile
from collections.abc import Iterator
from pathlib import Path

from mapo_core import crudos as c

CARPETA = "entorno"
# Columna de la tabla y la de INEGI: 1 sí, 3 no, 8 no aplica (es rasgo), 9 no especificado.
ELEMENTOS = {
    "banqueta": "BANQUETA", "guarnicion": "GUARNICION", "rampa": "RAMPAS", "paso_peatonal": "PASOPEAT",
    "semaforo_peatonal": "SEMAFOROPEAT", "alumbrado": "ALUMPUB", "arboles": "ARBOLES",
    "restriccion_peatones": "RESTRICPEAT", "puesto_semifijo": "PUESTOSEMI", "puesto_ambulante": "PUESTOAMBU",
    "transporte_colectivo": "TRANSCOL", "parada": "PARADATRANS", "ciclovia": "CICLOVIA",
}
COLUMNAS = ["cvegeo", "cve_ent", "cve_mun", "ageb", "frentes", "frentes_sin_dato", *ELEMENTOS, "recubrimiento"]
ZIPS = 32
MINIMO_MANZANAS = 1_000_000


def _pct(si: int, validos: int) -> int | None:
    return round(100 * si / validos) if validos else None


def leer(zip_ruta: Path) -> Iterator[list]:
    """Una fila por manzana con frentes que son calle, de un zip de estado."""
    with zipfile.ZipFile(zip_ruta) as z:
        nombre = next((n for n in z.namelist() if "VIALIDAD" in n.upper() and n.lower().endswith(".csv")), None)
        if nombre is None:
            raise c.CrudoFaltante(f"{zip_ruta.name} no trae la tabla de vialidades")
        manzanas: dict[str, list[int]] = {}
        with z.open(nombre) as crudo:
            for f in csv.DictReader(io.TextIOWrapper(crudo, encoding="latin-1", newline="")):
                if f["ESVIALIDAD"] != "1":
                    continue
                clave = f["ENT"] + f["MUN"] + f["LOC"] + f["AGEB"] + f["MZA"]
                # [frentes, sin dato, (sí, válidos) por elemento y por recubrimiento]
                m = manzanas.setdefault(clave, [0] * (4 + 2 * len(ELEMENTOS)))
                m[0] += 1
                m[1] += all(f[col] == "9" for col in ELEMENTOS.values())
                for i, col in enumerate(ELEMENTOS.values()):
                    m[2 + 2 * i] += f[col] == "1"
                    m[3 + 2 * i] += f[col] in ("1", "3")
                # Recubrimiento: 1 pavimento o concreto, 2 empedrado o adoquín, 3 sin recubrir.
                m[-2] += f["RECUCALLE"] in ("1", "2")
                m[-1] += f["RECUCALLE"] in ("1", "2", "3")
    for clave, m in manzanas.items():
        if len(clave) != 16:
            raise c.CrudoFaltante(f"clave de manzana rara en {zip_ruta.name}: {clave!r}")
        yield [clave, clave[:2], clave[2:5], clave[:13], m[0], m[1],
               *(_pct(m[2 + 2 * i], m[3 + 2 * i]) for i in range(len(ELEMENTOS) + 1))]


def _con_tope(filas: Iterator[list]) -> Iterator[list]:
    """Las filas, y un error al final si fueron pocas: dentro del COPY, deshace la carga."""
    n = 0
    for fila in filas:
        n += 1
        yield fila
    if n < MINIMO_MANZANAS:
        raise c.CrudoFaltante(f"solo {n} manzanas con entorno urbano: se esperan más de un millón")


async def cargar(crudos: Path) -> dict:
    zips = sorted((crudos / CARPETA).glob("Censo2020_CEU_*_csv.zip"))
    if len(zips) != ZIPS:
        raise c.CrudoFaltante(f"hay {len(zips)} zips del entorno urbano en {crudos / CARPETA}, se esperan {ZIPS}")
    n = await c.reemplazar("fuente_entorno_manzana", COLUMNAS, _con_tope(fila for z in zips for fila in leer(z)))
    return {"manzanas": n}
