# /// script
# dependencies = ["pdfplumber"]
# ///
"""SCIAN 2018 a 2023: de las tablas comparativas de INEGI (tablaxv.pdf) a un CSV con cada
vínculo entre una clase 2023 y una 2018, para empatar los nombres 2018 que todavía usa
DENUE con su código 2023 (`mapo_core/rubros/clases.csv`, docs/producto/buscador.md).

    uv run scripts/scian/equivalencias_a_csv.py tablaxv.pdf scian2018_2023.csv

Se lee la Tabla comparativa I (2023 a 2018), que trae solo las clases que cambiaron de
código, de nombre o de contenido. Cada renglón es una clase 2023 (código y nombre a la
izquierda) con una o varias clases 2018 a la derecha; si la 2018 entra solo en parte, va
"p 1/2" y, entre paréntesis al final de su nombre, qué parte. El texto se lee por
posición de cada palabra: el código 2023 empieza en x≈60, la parte en ≈287 y el código
2018 en ≈326. Los nombres siguen en los renglones de abajo. El texto girado de las
orillas (títulos de página) se descarta.
"""

import csv
import re
import sys

import pdfplumber

X_PARTE, X_DERECHA = 284, 320
CODIGO = re.compile(r"^\d{6}$")
SECTOR = re.compile(r"^(\d{2}|\d{2}-\d{2})$")


def renglones(pagina) -> list[list[dict]]:
    """Las palabras derechas de la página, agrupadas por renglón (misma altura)."""
    palabras = [w for w in pagina.extract_words(keep_blank_chars=False) if w.get("upright", True)]
    filas: list[list[dict]] = []
    for w in sorted(palabras, key=lambda w: (round(w["top"]), w["x0"])):
        if filas and abs(filas[-1][0]["top"] - w["top"]) < 3:
            filas[-1].append(w)
        else:
            filas.append([w])
    return [sorted(f, key=lambda w: w["x0"]) for f in filas]


def leer(ruta: str) -> list[dict]:
    vinculos: list[dict] = []
    actual_2023 = None  # [codigo, nombre]
    dentro = False
    with pdfplumber.open(ruta) as pdf:
        for pagina in pdf.pages:
            texto = pagina.extract_text() or ""
            if "TABLA COMPARATIVA II" in texto:
                break
            if "TABLA COMPARATIVA I." not in texto:
                continue
            for fila in renglones(pagina):
                palabras = [w["text"] for w in fila]
                if palabras[:3] == ["Código", "Nombre", "Parte"]:
                    dentro = True
                    continue
                if not dentro or palabras[0].startswith("TABLA") or palabras[:2] == ["SCIAN", "México"]:
                    continue
                if SECTOR.match(palabras[0]) and fila[0]["x0"] < X_PARTE and palabras[1].isupper():
                    continue  # título de sector
                izq = [w for w in fila if w["x0"] < X_PARTE]
                parte = [w for w in fila if X_PARTE <= w["x0"] < X_DERECHA]
                der = [w for w in fila if w["x0"] >= X_DERECHA]
                if izq and CODIGO.match(izq[0]["text"]):
                    actual_2023 = [izq[0]["text"], " ".join(w["text"] for w in izq[1:])]
                elif izq and actual_2023:
                    actual_2023[1] += " " + " ".join(w["text"] for w in izq)
                if der and CODIGO.match(der[0]["text"]):
                    vinculos.append({
                        "codigo_2023": actual_2023[0], "nombre_2023": actual_2023,
                        "parte": " ".join(w["text"] for w in parte).replace("p ", ""),
                        "codigo_2018": der[0]["text"], "nombre_2018": " ".join(w["text"] for w in der[1:]),
                    })
                elif der and vinculos:
                    vinculos[-1]["nombre_2018"] += " " + " ".join(w["text"] for w in der)
    for v in vinculos:
        v["nombre_2023"] = v["nombre_2023"][1]
        # Una nota al pie queda como número suelto al final ("...reciclados) 2").
        nombre = re.sub(r"\s+\d{1,2}$", "", re.sub(r"\s+", " ", v["nombre_2018"]).strip())
        # "Transmisión de programas de radio (cadenas de radio)": la parte va entre paréntesis.
        m = re.match(r"^(.*?)\s*\((.*)\)$", nombre) if v["parte"] else None
        v["nombre_2018"], v["detalle"] = (m.group(1), m.group(2)) if m else (nombre, "")
    return vinculos


def main() -> None:
    vinculos = leer(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8", newline="") as f:
        campos = ["codigo_2018", "nombre_2018", "parte", "detalle", "codigo_2023", "nombre_2023"]
        w = csv.DictWriter(f, campos, lineterminator="\n")
        w.writeheader()
        for v in vinculos:
            w.writerow({k: v[k] for k in campos})
    print(f"{len(vinculos)} vínculos, {len({v['codigo_2023'] for v in vinculos})} clases 2023,"
          f" {len({v['codigo_2018'] for v in vinculos})} clases 2018")


if __name__ == "__main__":
    main()
