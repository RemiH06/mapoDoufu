# /// script
# dependencies = ["pdfplumber"]
# ///
"""Tarifas vigentes de CAPUFE, del PDF oficial a JSON, para `cli casetas`
(docs/fuentes/casetas.md).

    uv run scripts/casetas/tarifas_pdf.py Tarifas-vigentes-2026.pdf tarifas_capufe.json

El PDF (pot.capufe.mx, transparencia, "Tarifas vigentes") trae la red FONADIN, el
Fideicomiso 358 (Guadalajara-Colima), la red concesionada y los puentes, con la
fecha en que entró en vigor cada tarifa. No trae claves de plaza: nombre y tramo
comparten celda, y se separan por la posición de las palabras (el tramo empieza
en la misma x en toda la página). Los renglones con número al margen son el total
de un camino, no una plaza, salvo en la página de puentes, donde cada puente lo es.
"""

import json
import re
import sys
from collections import Counter

import pdfplumber

CLASES = ["motocicleta", "automovil", "autobus_2_ejes", "autobus_3_ejes", "autobus_4_ejes", "camion_2_ejes",
          "camion_3_ejes", "camion_4_ejes", "camion_5_ejes", "camion_6_ejes", "camion_7_ejes", "camion_8_ejes",
          "camion_9_ejes", "automovil_eje_excedente", "camion_eje_excedente"]
MESES = {"ene": 1, "feb": 2, "mar": 3, "abr": 4, "may": 5, "jun": 6, "jul": 7, "ago": 8, "sep": 9, "oct": 10,
         "nov": 11, "dic": 12}
RE_NUM = re.compile(r"^\d{1,3}(,\d{3})*$")
RE_SENTIDO = re.compile(r"^\((D|I\d)\)$")


def fecha(palabras: list[str]) -> str | None:
    """"Abr 13/2026" o "Julio 01 2023" a AAAA-MM-DD."""
    texto = " ".join(palabras).replace("/", " ")
    m = re.match(r"^([A-Za-zé]+)\.?\s+(\d{1,2})\s+(\d{4})$", texto)
    if not m or m.group(1)[:3].lower() not in MESES:
        return None
    return f"{m.group(3)}-{MESES[m.group(1)[:3].lower()]:02d}-{int(m.group(2)):02d}"


ENCABEZADOS = {"M": "motocicleta", "A": "automovil", "B2": "autobus_2_ejes", "B3": "autobus_3_ejes",
               "B4": "autobus_4_ejes", "C2": "camion_2_ejes", "C3": "camion_3_ejes", "C4": "camion_4_ejes",
               "C5": "camion_5_ejes", "C6": "camion_6_ejes", "C7": "camion_7_ejes", "C8": "camion_8_ejes",
               "C9": "camion_9_ejes", "EEA": "automovil_eje_excedente", "EEC": "camion_eje_excedente"}


def columnas_de(renglones: list[list[dict]]) -> list[tuple[float, str]]:
    """(centro x, clase) de cada columna de tarifa, del renglón "PARTIR DE M A B2..."."""
    for r in renglones:
        textos = {w["text"] for w in r}
        if {"B2", "C2"} <= textos:
            cols = [((w["x0"] + w["x1"]) / 2, ENCABEZADOS[w["text"]]) for w in r if w["text"] in ENCABEZADOS]
            # "EEA EEC" a veces es una sola palabra centrada sobre dos columnas.
            for w in r:
                if w["text"] == "EEA" and not any(c == "camion_eje_excedente" for _, c in cols):
                    pass
            return cols
    return []


def leer(ruta: str) -> list[dict]:
    salida = []
    with pdfplumber.open(ruta) as pdf:
        for pagina in pdf.pages:
            texto = pagina.extract_text() or ""
            red = next((l.split(":")[0].strip() for l in texto.splitlines()[:3] if "TARIFAS" in l), None)
            # La página 11 también nombra a los puentes internacionales (peatones y
            # triciclos), pero sus renglones de vehículos son de caminos.
            puentes = any(l.startswith("PUENTES NACIONALES EN VIGOR") for l in texto.splitlines()[:6])
            # Renglones: palabras a menos de 3 pt de alto entre sí (un mismo renglón
            # trae tops de 84 y 85; redondear los partía).
            renglones: list[list[dict]] = []
            for w in sorted(pagina.extract_words(), key=lambda w: w["top"]):
                if renglones and w["top"] - renglones[-1][0]["top"] <= 3:
                    renglones[-1].append(w)
                else:
                    renglones.append([w])
            # Renglones de datos: los que traen el mes de vigencia.
            filas = []
            for r in renglones:
                ws = sorted(r, key=lambda w: w["x0"])
                i = next((k for k, w in enumerate(ws) if w["text"][:3].lower() in MESES and k + 1 < len(ws)
                          and re.match(r"^\d", ws[k + 1]["text"])), None)
                if i is not None:
                    filas.append((ws, i))
            if not filas:
                continue
            # Donde empieza el tramo: la x más común de una palabra que sigue a un hueco.
            arranques = Counter(round(ws[k]["x0"]) for ws, i in filas for k in range(1, i)
                                if ws[k]["x0"] - ws[k - 1]["x1"] > 12)
            x_tramo = arranques.most_common(1)[0][0] - 2 if arranques else None
            # Cada tarifa va a la columna de encabezado más cercana: hay caminos sin
            # camiones, con huecos en esas columnas.
            columnas = columnas_de(renglones)
            for ws, i in filas:
                antes = ws[:i]
                # La fecha llega hasta el año: "Abr 13/2026" o "Julio 01 2023".
                j = i + 1
                while j < len(ws) and not re.search(r"\d{4}$", ws[j - 1]["text"]):
                    j += 1
                vigencia = fecha([w["text"] for w in ws[i:j]])
                tarifas: dict[str, float] = {}
                for w in ws[j:]:
                    if RE_NUM.match(w["text"]) and columnas:
                        x, clase = min(columnas, key=lambda c: abs(c[0] - (w["x0"] + w["x1"]) / 2))
                        if abs(x - (w["x0"] + w["x1"]) / 2) < 12:
                            tarifas.setdefault(clase, float(w["text"].replace(",", "")))
                if "automovil" not in tarifas or not vigencia:
                    print("renglón no leído:", " ".join(w["text"] for w in ws), file=sys.stderr)
                    continue
                if antes and antes[0]["text"].isdigit():
                    if not puentes:
                        continue  # total de un camino
                    antes = antes[1:]  # en los puentes es un ordinal, no la clave
                sentido = next((RE_SENTIDO.match(w["text"]).group(1) for w in antes if RE_SENTIDO.match(w["text"])), None)
                antes = [w for w in antes if not RE_SENTIDO.match(w["text"])]
                nombre = [w["text"] for w in antes if x_tramo is None or w["x0"] < x_tramo or puentes]
                tramo = [w["text"] for w in antes if x_tramo is not None and w["x0"] >= x_tramo and not puentes]
                salida.append({
                    "plaza": " ".join(nombre), "sentido": sentido, "tramo": " ".join(tramo) or " ".join(nombre),
                    "red": "Puentes nacionales" if puentes else red, "vigente_desde": vigencia,
                    "tarifas": {c: tarifas.get(c) for c in CLASES},
                })
    return salida


if __name__ == "__main__":
    filas = leer(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(filas, f, ensure_ascii=False, indent=1)
    print(len(filas), "tramos;", len({f["plaza"] for f in filas}), "plazas;",
          Counter(f["red"] for f in filas))
