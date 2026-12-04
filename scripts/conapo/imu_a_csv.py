# /// script
# dependencies = ["pandas", "xlrd"]
# ///
"""Índice de marginación urbana 2020 de CONAPO por AGEB (IMU_2020.zip, un .xls) a un CSV
que lee `mapo_core/marginacion_urbana.py` (docs/fuentes/marginacion-urbana.md).

    uv run scripts/conapo/imu_a_csv.py imu_2020_ageb.zip imu_2020_ageb.csv

`mapo_core` no lee .xls (formato viejo de Excel); este paso queda fuera de la imagen,
como los otros PDF y Excel difíciles. La clave de AGEB se lee como texto: trae letras
("010010001006A") y ceros a la izquierda.
"""

import json
import sys
import zipfile

import pandas as pd

INDICADORES = ["P6A14NAE", "SBASC", "PSDSS", "OVSDE", "OVSEE", "OVSAE", "OVPT", "OVSREF", "OVSINT", "OVSCEL",
               "OVHAC"]


def main() -> None:
    entrada, salida = sys.argv[1], sys.argv[2]
    with zipfile.ZipFile(entrada) as z:
        d = pd.read_excel(z.open("IMU_2020.xls"), sheet_name="IMU_2020", dtype={"CVE_AGEB": str})
    filas = pd.DataFrame({
        "cvegeo": d["CVE_AGEB"].str.strip(),
        "cve_ent": d["CVE_AGEB"].str[:2],
        "cve_mun": d["CVE_AGEB"].str[2:5],
        "pobtot": d["POB_TOTAL"],
        "indice": d["IM_2020"],
        "indice_normalizado": d["IMN_2020"],
        "grado": d["GM_2020"].str.strip(),
        "indicadores": [json.dumps({k.lower(): (None if pd.isna(v) else round(float(v), 3)) for k, v in r.items()})
                        for r in d[INDICADORES].to_dict("records")],
    })
    if filas["cvegeo"].str.len().ne(13).any():
        raise SystemExit("hay claves de AGEB que no son de 13 caracteres")
    filas.to_csv(salida, index=False)
    print(f"{len(filas)} AGEB; por grado: {filas['grado'].value_counts().to_dict()}")


if __name__ == "__main__":
    main()
