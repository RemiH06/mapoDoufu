# /// script
# dependencies = ["pdfplumber"]
# ///
"""Anuario de Morbilidad de la DGE: de los PDF de incidencia por grupo de edad y entidad
federativa a un CSV, para `cli morbilidad` (docs/fuentes/morbilidad.md).

    uv run scripts/morbilidad/pdfs_a_csv.py ~/srv/mapo-crudos/salud/morbilidad morbilidad.csv

Cada PDF (`{clave}_{año}.pdf`, bajados de epidemiologia.salud.gob.mx/anuario/{año}/
incidencia/enfermedad_grupo_edad_entidad_federativa/{clave}.pdf) es una tabla: un renglón
por estado y uno de "TOTAL GLOBAL", con 11 grupos de edad y la incidencia total, tasas por
100 mil habitantes. "A/N" (ausencia de notificación), "S.N." (sin notificación) y "N.A." (no
aplica) se guardan como nota, con la tasa vacía.
"""

import csv
import re
import sys
import unicodedata
from pathlib import Path

import pdfplumber

GRUPOS = ["<1", "1-4", "5-9", "10-14", "15-19", "20-24", "25-44", "45-49", "50-59", "60-64", "65+", "total"]
NOTAS = {"A/N": "ausencia de notificación", "S.N.": "sin notificación", "N.A.": "no aplica", "-": None}
ESTADOS = {
    "AGUASCALIENTES": "01", "BAJA CALIFORNIA": "02", "BAJA CALIFORNIA SUR": "03", "CAMPECHE": "04",
    "COAHUILA": "05", "COAHUILA DE ZARAGOZA": "05", "COLIMA": "06", "CHIAPAS": "07", "CHIHUAHUA": "08",
    "CIUDAD DE MEXICO": "09", "DISTRITO FEDERAL": "09", "DURANGO": "10", "GUANAJUATO": "11", "GUERRERO": "12",
    "HIDALGO": "13", "JALISCO": "14", "MEXICO": "15", "ESTADO DE MEXICO": "15", "MICHOACAN": "16",
    "MICHOACAN DE OCAMPO": "16", "MORELOS": "17", "NAYARIT": "18", "NUEVO LEON": "19", "OAXACA": "20",
    "PUEBLA": "21", "QUERETARO": "22", "QUERETARO DE ARTEAGA": "22", "QUINTANA ROO": "23",
    "SAN LUIS POTOSI": "24", "SINALOA": "25", "SONORA": "26", "TABASCO": "27", "TAMAULIPAS": "28",
    "TLAXCALA": "29", "VERACRUZ": "30", "VERACRUZ DE IGNACIO DE LA LLAVE": "30", "YUCATAN": "31",
    "ZACATECAS": "32", "TOTAL GLOBAL": "00",
}
PIEZA = re.compile(r"^[\d.,]+$|^A/N$|^N\.A\.$|^S\.N\.$|^-$")
CELDA = re.compile(r"^\d+(\.\d{1,2})?$|^A/N$|^N\.A\.$|^S\.N\.$|^-$")
# Las piezas de un mismo número (miles separados con espacio, o un número que el PDF parte
# en dos) quedan a menos de 4 puntos; entre columnas hay unos 20.
JUNTAS = 4.0


def normalizar(texto: str) -> str:
    return " ".join(unicodedata.normalize("NFKD", texto).encode("ascii", "ignore").decode().upper().split())


def renglones(pdf) -> list[list[dict]]:
    """Las palabras de cada página agrupadas por renglón (misma altura, ±2 puntos). Las
    páginas de casos confirmados de los Sistemas Especiales (cólera y meningoencefalitis
    de 2010) se saltan: los demás años solo traen la notificación semanal de casos
    probables, y la serie debe ser la misma."""
    salida = []
    for pagina in pdf.pages:
        if "Sistemas Especiales" in (pagina.extract_text() or ""):
            continue
        renglon, alto = [], None
        for w in sorted(pagina.extract_words(), key=lambda w: (round(w["top"]), w["x0"])):
            if alto is not None and abs(w["top"] - alto) > 2:
                salida.append(sorted(renglon, key=lambda w: w["x0"]))
                renglon = []
            renglon.append(w)
            alto = w["top"] if alto is None or abs(w["top"] - alto) > 2 else alto
        if renglon:
            salida.append(sorted(renglon, key=lambda w: w["x0"]))
    return salida


def celdas(renglon: list[dict]) -> tuple[str, list[str]]:
    """El nombre (las palabras antes del primer número) y los números del renglón, con las
    piezas de cada número juntas."""
    nombre, numeros, fin = [], [], None
    for w in renglon:
        if not numeros and not PIEZA.match(w["text"]):
            nombre.append(w["text"])
        elif numeros and fin is not None and w["x0"] - fin < JUNTAS and PIEZA.match(w["text"]):
            numeros[-1] += w["text"]
        else:
            numeros.append(w["text"])
        fin = w["x1"]
    return " ".join(nombre), [n.replace(",", "") for n in numeros]


def leer(pdf_ruta: Path):
    clave, anio = pdf_ruta.stem.split("_")
    with pdfplumber.open(pdf_ruta) as pdf:
        texto = [ln for pg in pdf.pages if "Sistemas Especiales" not in (pg.extract_text() or "")
                 for ln in (pg.extract_text() or "").splitlines()]
        filas = renglones(pdf)
    primera = next(ln for ln in texto if ln.startswith("Incidencia de"))
    titulo = re.sub(r"^Incidencia de\s+|\s+por grupos de edad.*$", "", primera).strip()
    vistos = set()
    for renglon in filas:
        nombre, numeros = celdas(renglon)
        cve = ESTADOS.get(normalizar(nombre))
        if cve is None or len(numeros) != 12 or not all(CELDA.match(n) for n in numeros):
            continue
        vistos.add(cve)
        for grupo, celda in zip(GRUPOS, numeros, strict=True):
            es_nota = celda in NOTAS
            yield [int(anio), clave, titulo, cve, grupo, None if es_nota else float(celda),
                   NOTAS.get(celda) if es_nota else None]
    if len(vistos) != 33:
        faltan = sorted(set(ESTADOS.values()) - vistos)
        raise SystemExit(f"{pdf_ruta.name}: faltan los renglones de {faltan}")


def main() -> None:
    carpeta, salida = Path(sys.argv[1]), Path(sys.argv[2])
    with open(salida, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["anio", "clave", "enfermedad", "cve_ent", "grupo_edad", "incidencia", "nota"])
        n = 0
        for pdf_ruta in sorted(carpeta.glob("*_*.pdf")):
            for fila in leer(pdf_ruta):
                w.writerow(fila)
                n += 1
    print(f"{n} renglones en {salida}")


if __name__ == "__main__":
    main()
