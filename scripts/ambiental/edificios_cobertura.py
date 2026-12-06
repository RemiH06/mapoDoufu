# /// script
# requires-python = ">=3.11"
# dependencies = ["duckdb>=1.1"]
# ///
"""Cobertura de altura y pisos de los edificios de Overture en México, por celda.

    uv run --script scripts/ambiental/edificios_cobertura.py --salida SALIDA [--celda 0.1] [--version 2026-11-18.0]

Lee solo bbox, height, num_floors, class y la fuente de cada edificio dentro de la
caja de México y los cuenta por celda (esquina suroeste de la celda en grados). La
caja incluye el sur de Estados Unidos: asignar las celdas a un estado de México es
paso aparte (contra `geo.estados`). Deja `cobertura_edificios.csv` en SALIDA.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import duckdb

VERSION = "2026-11-18.0"
RUTA = "s3://overturemaps-us-west-2/release/{version}/theme=buildings/type=building/*"
CAJA = (-118.5, 14.4, -86.6, 32.8)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("--celda", type=float, default=0.1)
    ap.add_argument("--version", default=VERSION)
    ap.add_argument("--memoria", default="1500MB")
    ap.add_argument("--hilos", type=int, default=2)
    a = ap.parse_args()
    a.salida.mkdir(parents=True, exist_ok=True)
    o, s, e, n = CAJA
    c = a.celda
    con = duckdb.connect()
    for sql in ("INSTALL httpfs", "LOAD httpfs", "SET s3_region='us-west-2'",
                f"SET memory_limit='{a.memoria}'", f"SET threads={a.hilos}"):
        con.execute(sql)
    destino = a.salida / "cobertura_edificios.csv"
    con.execute(f"""
        COPY (
          SELECT floor(((bbox.xmin + bbox.xmax) / 2) / {c}) * {c} AS lon,
                 floor(((bbox.ymin + bbox.ymax) / 2) / {c}) * {c} AS lat,
                 sources[1].dataset AS fuente,
                 count(*) AS edificios,
                 count(height) AS con_altura,
                 count(num_floors) AS con_pisos,
                 count(class) AS con_clase,
                 count(*) FILTER (height IS NOT NULL OR num_floors IS NOT NULL) AS con_alguno
          FROM read_parquet('{RUTA.format(version=a.version)}', hive_partitioning = 1)
          WHERE bbox.xmin <= {e} AND bbox.xmax >= {o} AND bbox.ymin <= {n} AND bbox.ymax >= {s}
          GROUP BY ALL
        ) TO '{destino}' (HEADER)
    """)
    print(destino)


if __name__ == "__main__":
    main()
