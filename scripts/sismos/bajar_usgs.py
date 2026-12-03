"""Sismos de magnitud 2.5 o más del catálogo de USGS (ComCat) en el recuadro de México,
un CSV por año, para `cli ambiental --fuente sismos_usgs` (docs/fuentes/riesgo-geologico.md).

    python3 scripts/sismos/bajar_usgs.py ~/srv/mapo-crudos/ambiental/riesgo/sismos [--desde 1900]

API FDSN de USGS (earthquake.usgs.gov/fdsnws/event/1), dominio público. Completa las
magnitudes que el inventario de INEGI no trae de 2014 en adelante. Un año por consulta
(el tope de la API es 20,000 eventos; el año más cargado no pasa de 3,000), una por
segundo. Lo ya bajado no se vuelve a pedir, salvo el año en curso.
"""

import argparse
import datetime as dt
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://earthquake.usgs.gov/fdsnws/event/1/query"
MEXICO = {"minlatitude": 14, "maxlatitude": 33.5, "minlongitude": -119, "maxlongitude": -86}
MAGNITUD_MINIMA = 2.5


def pedir(anio: int) -> bytes:
    campos = {"format": "csv", "starttime": f"{anio}-01-01", "endtime": f"{anio + 1}-01-01",
              "minmagnitude": MAGNITUD_MINIMA, "orderby": "time-asc", **MEXICO}
    url = f"{API}?{urllib.parse.urlencode(campos)}"
    for intento in range(4):
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                return r.read()
        except OSError as exc:
            print(f"  {anio}: {exc}; otra vez en {20 * 2**intento} s", file=sys.stderr)
            time.sleep(20 * 2**intento)
    raise RuntimeError(f"USGS no respondió para {anio}")


def main() -> None:
    a = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    a.add_argument("carpeta", type=Path)
    a.add_argument("--desde", type=int, default=1900)
    args = a.parse_args()
    args.carpeta.mkdir(parents=True, exist_ok=True)
    actual = dt.date.today().year
    total = 0
    for anio in range(args.desde, actual + 1):
        destino = args.carpeta / f"usgs_{anio}.csv"
        if destino.exists() and anio != actual:
            continue
        datos = pedir(anio)
        if not datos.startswith(b"time,"):
            raise SystemExit(f"{anio}: USGS no regresó un CSV ({datos[:80]!r})")
        temporal = destino.with_suffix(".tmp")
        temporal.write_bytes(datos)
        temporal.replace(destino)
        n = datos.count(b"\n") - 1
        total += n
        print(f"{anio}: {n} sismos", flush=True)
        time.sleep(1)
    print(f"Listo: {total} sismos nuevos o renovados.")


if __name__ == "__main__":
    main()
