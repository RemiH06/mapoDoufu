# /// script
# requires-python = ">=3.11"
# dependencies = ["duckdb>=1.1"]
# ///
"""Nodos de la red de calles de OSM que no son de paso, de todo el país, para
`mapo_core.caminabilidad` (docs/producto/caminabilidad.md, "Conectividad").

    uv run --script scripts/caminabilidad/nodos_red.py --salida CRUDOS/caminabilidad/nodos_red.csv.gz PBF...

Cada PBF es el extracto a pie de un estado con su margen (`scripts/osrm/pie.sh`). El grado
de un nodo es cuántos tramos de calle llegan a él: uno interior de una vía cuenta 2, una
punta 1. Sale cada nodo con grado distinto de 2 (1 es calle sin salida; 3 o más, cruce).
Solo calles: sin servicio, andadores, senderos, escaleras, ciclovías ni autopistas. Un nodo
del margen puede salir en dos estados; la carga se queda con su grado mayor.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import duckdb

NO_CALLES = ("motorway", "motorway_link", "construction", "proposed", "raceway", "bus_stop", "service", "footway",
             "path", "steps", "track", "cycleway", "corridor", "busway", "bridleway", "platform", "elevator")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("--memoria", default="2GB")
    ap.add_argument("pbf", type=Path, nargs="+")
    a = ap.parse_args()
    a.salida.parent.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect()
    for sql in ("INSTALL spatial", "LOAD spatial", f"SET memory_limit='{a.memoria}'", "SET threads=2",
                f"SET temp_directory='{a.salida.parent / 'duckdb_tmp'}'"):
        con.execute(sql)
    con.execute("CREATE TABLE nodos (id BIGINT, lon DOUBLE, lat DOUBLE, grado INTEGER)")
    excluidos = ", ".join(f"'{t}'" for t in NO_CALLES)
    for pbf in a.pbf:
        con.execute(f"""
            INSERT INTO nodos
            WITH vias AS (
              SELECT refs FROM ST_ReadOSM('{pbf}')
              WHERE kind = 'way' AND tags['highway'] IS NOT NULL AND tags['highway'] NOT IN ({excluidos})
                AND coalesce(tags['area'], 'no') <> 'yes'),
            g AS (
              SELECT ref, sum(CASE WHEN pos = 1 OR pos = n THEN 1 ELSE 2 END) AS grado
              FROM (SELECT unnest(refs) AS ref, generate_subscripts(refs, 1) AS pos, len(refs) AS n FROM vias)
              GROUP BY ref HAVING grado <> 2)
            SELECT p.id, p.lon, p.lat, g.grado
            FROM g JOIN (SELECT id, lon, lat FROM ST_ReadOSM('{pbf}') WHERE kind = 'node') p ON p.id = g.ref""")
        print(pbf, con.execute("SELECT count(*) FROM nodos").fetchone()[0], flush=True)
    con.execute(f"""
        COPY (SELECT id, round(lon, 6) AS lon, round(lat, 6) AS lat, max(grado) AS grado
              FROM nodos GROUP BY id, lon, lat ORDER BY id)
        TO '{a.salida}' (HEADER, COMPRESSION gzip)""")
    print(a.salida, con.execute("SELECT count(DISTINCT id) FROM nodos").fetchone()[0])


if __name__ == "__main__":
    main()
