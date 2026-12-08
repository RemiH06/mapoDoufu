# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "pandas", "numpy"]
# ///
"""Calle a pie en metros (docs/producto/caminabilidad.md, "Calles en metros").

    uv run --script scripts/caminabilidad/calles.py --paso frentes --marco MARCO --entorno ENTORNO --salida SALIDA [ent ...]

MARCO es la carpeta `marco/2020` de los crudos ambientales (scripts/crudos-ambientales.tsv);
cada estado tarda segundos.

- `frentes`: el censo 2020 (Entorno Urbano, un renglón por frente de manzana) con la línea de
  cada frente del Marco Geoestadístico 2020 (capa `fm`, en EPSG:6372), juntados por manzana y
  número de frente (`CVEFT`). Cada frente da a un tramo de calle (`CVEVIAL` y `CVESEG` dentro
  de su localidad): los dos lados de una calle comparten tramo. Por manzana, los metros de
  frente que son calle y, por elemento, los metros que lo tienen de su lado; del alumbrado,
  además, los metros cuya calle tiene alumbrado de cualquiera de los dos lados (el censo
  pregunta por "este lado de la manzana": un poste en la acera de enfrente cuenta para la
  otra). Salida `SALIDA/frentes_EE.csv`.
"""
from __future__ import annotations

import argparse
import io
import sys
import time
import zipfile
from pathlib import Path

import numpy as np
import pandas as pd

# Abreviaturas de los zips del Entorno Urbano (scripts/crudos-ambientales.tsv).
ABR = {"01": "ags", "02": "bc", "03": "bcs", "04": "cam", "05": "coa", "06": "col", "07": "chs", "08": "chh",
       "09": "cdmx", "10": "dgo", "11": "gto", "12": "gro", "13": "hgo", "14": "jal", "15": "mex", "16": "mich",
       "17": "mor", "18": "nay", "19": "nl", "20": "oax", "21": "pue", "22": "qro", "23": "qroo", "24": "slp",
       "25": "sin", "26": "son", "27": "tab", "28": "tam", "29": "tla", "30": "ver", "31": "yuc", "32": "zac"}
# Los de banqueta a pie: columna propia y la de INEGI (1 sí, 3 no, 8 no aplica, 9 no especificado).
ELEMENTOS = {"banqueta": "BANQUETA", "rampa": "RAMPAS", "paso_peatonal": "PASOPEAT", "alumbrado": "ALUMPUB",
             "arboles": "ARBOLES", "restriccion_peatones": "RESTRICPEAT"}


def _censo(ruta: Path) -> pd.DataFrame:
    with zipfile.ZipFile(ruta) as z:
        nombre = next(n for n in z.namelist() if "VIALIDAD" in n.upper() and n.lower().endswith(".csv"))
        with z.open(nombre) as crudo:
            df = pd.read_csv(io.TextIOWrapper(crudo, encoding="latin-1"), dtype=str,
                             usecols=["ENT", "MUN", "LOC", "AGEB", "MZA", "CVEFT", "ESVIALIDAD", *ELEMENTOS.values()])
    df = df[df.ESVIALIDAD == "1"]
    df["cvegeo"] = df.ENT + df.MUN + df.LOC + df.AGEB + df.MZA
    df["cveft"] = df.CVEFT.astype(int)
    return df.drop(columns=["ENT", "MUN", "LOC", "AGEB", "MZA", "CVEFT", "ESVIALIDAD"])


def _marco(ruta: Path, ent: str) -> pd.DataFrame:
    import pyogrio

    fm = pyogrio.read_dataframe(f"/vsizip/{ruta}/conjunto_de_datos/{ent}fm.shp",
                                columns=["CVEGEO", "CVE_LOC", "CVE_MUN", "CVEVIAL", "CVESEG", "CVEFT"])
    fm["m"] = fm.geometry.length  # EPSG:6372, en metros
    # Un frente puede venir en varias líneas: se suman.
    t = fm.groupby(["CVEGEO", "CVEFT"], as_index=False).agg(
        m=("m", "sum"), tramo=("CVEVIAL", "first"), seg=("CVESEG", "first"), mun=("CVE_MUN", "first"),
        loc=("CVE_LOC", "first"))
    t["tramo"] = ent + t.mun + t["loc"] + t.tramo + t.seg
    return t.rename(columns={"CVEGEO": "cvegeo", "CVEFT": "cveft"}).assign(cveft=lambda d: d.cveft.astype(int))[
        ["cvegeo", "cveft", "m", "tramo"]]


def paso_frentes(a, ent: str) -> None:
    t0 = time.time()
    censo = _censo(a.entorno / f"Censo2020_CEU_{ABR[ent]}_csv.zip")
    marco = _marco(a.marco / f"{ent}_{a.nombres[ent]}.zip", ent)
    f = censo.merge(marco, on=["cvegeo", "cveft"], how="left")
    sin_linea = f.m.isna()
    print(f"{ent}: {len(censo):,} frentes de calle en el censo, {sin_linea.sum():,} sin línea en el Marco "
          f"({100 * sin_linea.mean():.2f} %); {time.time() - t0:.0f} s", flush=True)
    f = f[~sin_linea]
    # Alumbrado de la calle: algún frente del tramo lo tiene.
    alumbrada = f[f.ALUMPUB == "1"].tramo.unique()
    f["alumbrado_calle"] = np.where(f.tramo.isin(alumbrada), "1",
                                    np.where(f.ALUMPUB.isin(["1", "3"]), "3", "9"))
    lados = f.groupby("tramo").size()
    print(f"  tramos: {len(lados):,}; con un lado {100 * (lados == 1).mean():.1f} %, dos {100 * (lados == 2).mean():.1f} %,"
          f" más {100 * (lados > 2).mean():.1f} %")
    salida = pd.DataFrame({"m_calle": f.groupby("cvegeo").m.sum()})
    for clave, col in {**ELEMENTOS, "alumbrado_calle": "alumbrado_calle"}.items():
        si = f.m.where(f[col] == "1", 0).groupby(f.cvegeo).sum()
        validos = f.m.where(f[col].isin(["1", "3"]), 0).groupby(f.cvegeo).sum()
        salida[f"m_{clave}"] = si
        salida[f"m_{clave}_dato"] = validos
    salida = salida.round(0).astype(int).reset_index()
    a.salida.mkdir(parents=True, exist_ok=True)
    salida.to_csv(a.salida / f"frentes_{ent}.csv", index=False)
    print(f"  {len(salida):,} manzanas en {a.salida / f'frentes_{ent}.csv'}; {time.time() - t0:.0f} s")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--paso", required=True, choices=["frentes"])
    ap.add_argument("--marco", type=Path, required=True, help="carpeta con los zips EE_nombre.zip del Marco 2020")
    ap.add_argument("--entorno", type=Path, required=True, help="carpeta con los zips del Entorno Urbano")
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("ent", nargs="*", help="estados; todos si no se dan")
    a = ap.parse_args()
    a.nombres = {p.name[:2]: p.stem[3:] for p in a.marco.glob("??_*.zip")}
    for ent in a.ent or sorted(ABR):
        if ent not in a.nombres:
            sys.exit(f"falta el zip del Marco de {ent} en {a.marco}")
        paso_frentes(a, ent)


if __name__ == "__main__":
    main()
