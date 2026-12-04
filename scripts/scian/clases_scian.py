"""El código SCIAN 2023 de cada clase de DENUE y las clases 2023 que DENUE de Jalisco no
tiene (docs/producto/buscador.md, "Tabla de rubros").

    python scripts/scian/clases_scian.py

Lee `mapo_core/rubros/`: `clases.csv` (los nombres de DENUE), `scian2023.csv` (la
estructura 2023) y `scian2018_2023.csv` (la tabla comparativa de INEGI, de
`equivalencias_a_csv.py`). Escribe `clases_scian.csv` con el código de cada clase y cómo
se obtuvo, y agrega a `clases.csv` las clases 2023 que faltan, con el sector de sus
hermanas (`origen = scian_vecinas`).

Cómo se empata un nombre de DENUE, en este orden:

- `exacto`: es un nombre de clase del SCIAN 2023, sin contar acentos ni signos ("diesel").
- `tabla_inegi`: es un nombre 2018 de la tabla comparativa; si la clase 2018 se partió,
  van todos sus códigos 2023.
- `a_mano`: nombres del SCIAN 2013 que DENUE sigue usando, en `A_MANO`, cada uno porque
  solo cambió la redacción.
- `sin_codigo`: la clase 2013 se repartió entre varias 2023 y no hay una sola que la
  contenga. No se adivina.
"""

import csv
import re
import unicodedata
from collections import Counter
from pathlib import Path

R = Path(__file__).resolve().parents[2] / "mapo_core/src/mapo_core/rubros"

# Nombre de DENUE (SCIAN 2013) -> código 2023, con lo único que cambió en el nombre.
A_MANO = {
    "Pesca y captura de peces, crustáceos, moluscos y otras especies": "114119",  # "otros peces"
    "Confección de prendas de vestir de cuero, piel y de materiales sucedáneos": "315210",  # sin "de"
    "Fabricación de motores de gasolina y sus partes para vehículos automotrices": "336310",  # sin "de gasolina"
    "Maquinado de piezas metálicas para maquinaria y equipo en general": "332710",  # sin "metálicas"
    "Comercio al por menor de bicicletas": "465213",  # "y triciclos"
    "Organización de excursiones y paquetes turísticos para agencias de viajes": "561520",  # "(Operadores de tours)"
    "Centros del sector privado dedicados a la atención y cuidado diurno de ancianos y discapacitados": "624121",
    "Centros del sector público dedicados a la atención y cuidado diurno de ancianos y discapacitados": "624122",
    "Servicios de capacitación para el trabajo prestados por el sector privado para personas desempleadas,"
    " subempleadas o discapacitadas": "624311",
    "Servicios de capacitación para el trabajo prestados por el sector público para personas desempleadas,"
    " subempleadas o discapacitadas": "624312",
}
# Se repartieron: recolección y tratamiento, por sector privado y público (562111 a
# 562222); y las cajas de pensión, entre fondos para el retiro y seguros.
SIN_CODIGO = {
    "Administración de cajas de pensión y de seguros independientes",
    "Manejo de desechos no peligrosos y servicios de remediación a zonas dañadas por desechos no peligrosos",
    "Manejo de residuos peligrosos y servicios de remediación a zonas dañadas por materiales o residuos peligrosos",
}
VECINAS = "scian_vecinas"
# Donde la mayoría de las vecinas engaña: obras y puertos del sector público arrastraban la
# supervisión y los servicios portuarios privados a gobierno, y los taxis caían en renta de
# autos. Revisadas una por una.
CORRECCIONES = {
    "Supervisión de construcción de vías de comunicación": ("inmobiliario_y_construccion", "constructora"),
    "Servicios de carga y descarga para el transporte por agua": ("transporte_y_logistica", "otros_transporte"),
    "Servicios para la navegación por agua": ("transporte_y_logistica", "otros_transporte"),
    "Transporte de pasajeros en taxis de sitio": ("transporte_y_logistica", "otros_transporte"),
    "Transporte de pasajeros en taxis de ruleteo": ("transporte_y_logistica", "otros_transporte"),
    "Hoteles con casino": ("hospedaje", "hotel"),
    "Asociaciones y organizaciones políticas": ("religion_y_asociaciones", "asociacion_civil"),
}


def normalizar(texto: str) -> str:
    sin = "".join(c for c in unicodedata.normalize("NFD", texto.lower()) if unicodedata.category(c) != "Mn")
    return " ".join(re.sub(r"[^a-z0-9]+", " ", sin).split())


def leer(nombre: str) -> list[dict]:
    with open(R / nombre, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def codigos(clases: list[dict], clases_2023: dict[str, str], tabla: list[dict]) -> list[dict]:
    por_2018: dict[str, list[str]] = {}
    for v in tabla:
        por_2018.setdefault(normalizar(v["nombre_2018"]), [])
        if v["codigo_2023"] not in por_2018[normalizar(v["nombre_2018"])]:
            por_2018[normalizar(v["nombre_2018"])].append(v["codigo_2023"])
    salida = []
    for c in clases:
        nombre = c["clase_actividad"]
        if nombre in A_MANO:
            codigo, empate = [A_MANO[nombre]], "a_mano"
        elif nombre in SIN_CODIGO:
            codigo, empate = [], "sin_codigo"
        elif normalizar(nombre) in clases_2023:
            codigo, empate = [clases_2023[normalizar(nombre)]], "exacto"
        elif normalizar(nombre) in por_2018:
            codigo, empate = por_2018[normalizar(nombre)], "tabla_inegi"
        else:
            raise SystemExit(f"Sin empate: {nombre}. Agregarla a A_MANO o SIN_CODIGO.")
        salida.append({"clase_actividad": nombre, "codigo_2023": "|".join(codigo), "empate": empate})
    return salida


def vecinas(codigo: str, con_codigo: dict[str, dict]) -> list[dict]:
    """Las clases ya clasificadas más cercanas por código: misma subrama, rama, subsector
    o sector."""
    for largo in (5, 4, 3, 2):
        hermanas = [c for k, c in con_codigo.items() if k[:largo] == codigo[:largo]]
        if hermanas:
            return hermanas
    return []


def faltantes(clases: list[dict], estructura: list[dict], empates: list[dict], rubros_otros: dict[str, str]):
    por_nombre = {c["clase_actividad"]: c for c in clases}
    con_codigo = {k: por_nombre[e["clase_actividad"]] for e in empates for k in e["codigo_2023"].split("|") if k}
    nuevas = []
    for r in estructura:
        if r["nivel"] != "clase" or r["codigo"] in con_codigo or r["nombre"] in por_nombre:
            continue
        hermanas = vecinas(r["codigo"], con_codigo)
        if not hermanas:
            raise SystemExit(f"Sin clases vecinas: {r['codigo']} {r['nombre']}. Agregarla a mano.")
        sector = Counter(h["sector"] for h in hermanas).most_common(1)[0][0]
        rubros = {h["rubro"] for h in hermanas if h["sector"] == sector}
        rubro = rubros.pop() if len(rubros) == 1 else rubros_otros.get(sector, "")
        sector, rubro = CORRECCIONES.get(r["nombre"], (sector, rubro))
        publico = "si" if "sector público" in r["nombre"] else "no"
        nuevas.append({"clase_actividad": r["nombre"], "sector": sector, "rubro": rubro,
                       "sector_publico": publico, "origen": VECINAS})
    return nuevas


def main() -> None:
    clases = [c for c in leer("clases.csv") if c["origen"] != VECINAS]
    estructura = leer("scian2023.csv")
    clases_2023 = {normalizar(r["nombre"]): r["codigo"] for r in estructura if r["nivel"] == "clase"}
    empates = codigos(clases, clases_2023, leer("scian2018_2023.csv"))
    sectores_buscables = {s["sector"] for s in leer("sectores.csv") if s["buscable"] == "si"}
    otros = {r["sector"]: r["rubro"] for r in leer("rubros.csv")
             if r["rubro"].startswith("otros_") and r["sector"] in sectores_buscables}
    nuevas = faltantes(clases, estructura, empates, otros)

    with open(R / "clases_scian.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, ["clase_actividad", "codigo_2023", "empate"], lineterminator="\n")
        w.writeheader()
        w.writerows(empates)
    with open(R / "clases.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, ["clase_actividad", "sector", "rubro", "sector_publico", "origen"], lineterminator="\n")
        w.writeheader()
        w.writerows(clases + nuevas)
    print(Counter(e["empate"] for e in empates), f"{len(nuevas)} clases 2023 nuevas")


if __name__ == "__main__":
    main()
