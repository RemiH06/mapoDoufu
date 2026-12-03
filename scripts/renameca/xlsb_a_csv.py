# /// script
# dependencies = ["pyxlsb"]
# ///
"""RENAMECA, todos los monitoreos: del .xlsb de Conagua a tres CSV para `cli ambiental
--fuente renameca_historico` (docs/fuentes/renameca.md).

    uv run scripts/renameca/xlsb_a_csv.py TODOS_LOS_MONITOREOS.xlsb <carpeta de salida>

El libro trae tres hojas: SITIOS (clave, nombre, cuenca, acuífero, estado, municipio, cuerpo
de agua, latitud y longitud), RESULTADOS (un renglón por muestreo y una columna por
parámetro, unas 490) y SIMBOLOGÍA (nombre y unidad de cada parámetro). Los resultados se
pasan a formato largo: un renglón por muestreo y parámetro con valor, sin las celdas
vacías. La fecha viene como número de serie de Excel.
"""

import csv
import datetime as dt
import gzip
import sys
from pathlib import Path

from pyxlsb import open_workbook

EXCEL_0 = dt.date(1899, 12, 30)


def texto(v) -> str:
    if v is None:
        return ""
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    return str(v).strip()


def main() -> None:
    libro, salida = Path(sys.argv[1]), Path(sys.argv[2])
    salida.mkdir(parents=True, exist_ok=True)
    with open_workbook(libro) as wb:
        for hoja, archivo in (("SITIOS", "sitios.csv"), ("SIMBOLOGÍA", "parametros.csv")):
            with wb.get_sheet(hoja) as s, open(salida / archivo, "w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                for fila in s.rows():
                    w.writerow([texto(c.v) for c in fila])
        n = 0
        with wb.get_sheet("RESULTADOS") as s, gzip.open(salida / "resultados.csv.gz", "wt", newline="",
                                                        encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["clave_sitio", "clave_monitoreo", "fecha", "anio", "parametro", "valor"])
            filas = s.rows()
            encabezado = [texto(c.v) for c in next(filas)]
            fijas = {"CLAVE SITIO", "CLAVE DE MONITOREO", "NOMBRE DEL SITIO", "TIPO CUERPO DE AGUA",
                     "FECHA REALIZACIÓN", "Año"}
            ix = {k: i for i, k in enumerate(encabezado)}
            for fila in filas:
                v = [c.v for c in fila]
                serie = v[ix["FECHA REALIZACIÓN"]]
                fecha = (EXCEL_0 + dt.timedelta(days=int(serie))).isoformat() if isinstance(serie, float) else texto(serie)
                for j, parametro in enumerate(encabezado):
                    if parametro in fijas or not parametro or j >= len(v) or texto(v[j]) == "":
                        continue
                    w.writerow([texto(v[ix["CLAVE SITIO"]]), texto(v[ix["CLAVE DE MONITOREO"]]), fecha,
                                texto(v[ix["Año"]]), parametro, texto(v[j])])
                    n += 1
    print(f"{n} resultados en {salida / 'resultados.csv.gz'}")


if __name__ == "__main__":
    main()
