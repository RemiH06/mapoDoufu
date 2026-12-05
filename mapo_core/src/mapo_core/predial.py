"""Predial de una propiedad de referencia, con las tablas de `predial_tablas.csv`
(docs/producto/dataset-vivienda.md, "TAX: predial").

Una fila por tramo: límite inferior, cuota fija y tasa por pago, y cuántos pagos hay al año
(6 si la tarifa es bimestral, 1 si es anual). La clave es de municipio (5 cifras) o de
estado (2) cuando la tarifa es de una ley estatal para todos sus municipios; la del
municipio manda sobre la del estado.
"""

from __future__ import annotations

import csv
from pathlib import Path

TABLAS = Path(__file__).parent / "predial_tablas.csv"
# Boston usa una tasa por municipio. Aquí el predial suele ser progresivo, así que la
# tasa depende del valor: se fija una propiedad de referencia.
VALOR_FISCAL_REFERENCIA = 1_000_000


def tablas(ruta: Path = TABLAS) -> dict[str, dict]:
    """{clave: {"anio", "pagos", "tramos": [(límite inferior, cuota fija, tasa)]}}.
    Una tabla `millar` es un solo tramo desde 0."""
    salida: dict[str, dict] = {}
    with open(ruta, encoding="utf-8") as f:
        for fila in csv.DictReader(f):
            t = salida.setdefault(fila["municipio"], {"anio": int(fila["anio"]), "pagos": int(fila["pagos"]),
                                                      "tramos": []})
            t["tramos"].append((float(fila["limite_inferior"]), float(fila["cuota_fija"]), float(fila["tasa"])))
    for t in salida.values():
        t["tramos"].sort()
    return salida


def anual(tabla: dict, valor_fiscal: float) -> float:
    """((VF − LI) × T + CF) por pago, por los pagos del año."""
    li, cf, tasa = max((t for t in tabla["tramos"] if t[0] <= valor_fiscal), key=lambda t: t[0])
    return tabla["pagos"] * ((valor_fiscal - li) * tasa + cf)


def tax(tablas: dict[str, dict], cve_ent: str, cve_mun: str) -> tuple[float | None, int | None]:
    """(predial anual por $10,000 de valor, año de la tabla) del municipio, o (None, None)."""
    t = tablas.get(cve_ent + cve_mun) or tablas.get(cve_ent)
    if t is None:
        return None, None
    v = VALOR_FISCAL_REFERENCIA
    return round(anual(t, v) / v * 10_000, 2), t["anio"]
