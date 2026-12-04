# /// script
# dependencies = ["pdfplumber"]
# ///
"""SCIAN 2023: de la estructura en PDF de INEGI (estructura2023.pdf) a un CSV con código,
nivel y nombre de cada categoría, para completar `mapo_core/rubros/clases.csv`
(docs/producto/buscador.md).

    uv run scripts/scian/estructura_a_csv.py estructura2023.pdf scian2023.csv

INEGI arma el catálogo navegable con JavaScript y no publica tabla; el PDF sí trae la
estructura completa. Cada renglón es un código (sector de 2 dígitos, o "31-33", hasta
clase de 6) y su nombre, que puede seguir en el renglón siguiente. La "T" pegada al final
marca las categorías comunes a México, Estados Unidos y Canadá. Después del español viene
la versión en inglés: se toma la primera aparición de cada código.
"""

import csv
import re
import sys

import pdfplumber

CODIGO = re.compile(r"^(\d{2}(?:-\d{2})?|\d{3,6})\s+(.+)$")
NIVELES = {2: "sector", 3: "subsector", 4: "rama", 5: "subrama", 6: "clase"}


def main() -> None:
    entrada, salida = sys.argv[1], sys.argv[2]
    categorias: dict[str, list] = {}
    actual = None
    with pdfplumber.open(entrada) as pdf:
        for pagina in pdf.pages:
            # El pie de página va girado al margen: leído como texto se pegaba al nombre de
            # la última clase de la página ("Campos de golf .loñapsE ne nóisreV...").
            derecha = pagina.filter(lambda o: o.get("upright", True))
            for linea in (derecha.extract_text() or "").splitlines():
                linea = linea.strip()
                if m := CODIGO.match(linea):
                    codigo, nombre = m.groups()
                    actual = None if codigo in categorias else codigo
                    if actual:
                        categorias[codigo] = [codigo, NIVELES[len(codigo.split("-")[0]) if "-" not in codigo else 2],
                                              nombre]
                elif actual and linea and not linea[0].isdigit():
                    categorias[actual][2] += " " + linea
    with open(salida, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["codigo", "nivel", "nombre", "trilateral"])
        for codigo, nivel, nombre in categorias.values():
            # La última página lleva el pie derecho, y se pegaba a la última clase.
            nombre = " ".join(nombre.split()).split(" Instituto Nacional de Estadística y Geografía")[0]
            trilateral = nombre.endswith("T") and not nombre.endswith(" T")
            w.writerow([codigo, nivel, nombre[:-1].rstrip() if trilateral else nombre, "si" if trilateral else "no"])
    por = {}
    for _, nivel, _ in categorias.values():
        por[nivel] = por.get(nivel, 0) + 1
    print(por)


if __name__ == "__main__":
    main()
