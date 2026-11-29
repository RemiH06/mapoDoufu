# /// script
# dependencies = ["osmium"]
# ///
"""Casetas de cobro de un pbf de OSM a JSON, para `cli casetas` (docs/fuentes/casetas.md).

    uv run scripts/casetas/extraer.py mexico-AAMMDD.osm.pbf casetas_osm.json

Saca los nodos `barrier=toll_booth` y `highway=toll_gantry` y las vías
`barrier=toll_booth` (con su centro). Con el pbf de México tarda unos 13 minutos en
Pixilate: recorre todos los nodos para ubicar los de las vías.
"""

import json
import sys

import osmium


class Casetas(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.salida = []

    def node(self, n):
        t = dict(n.tags)
        if t.get("barrier") == "toll_booth" or t.get("highway") == "toll_gantry":
            self.salida.append({"osm": f"n{n.id}", "lat": n.location.lat, "lon": n.location.lon, "tags": t})

    def way(self, w):
        t = dict(w.tags)
        if t.get("barrier") == "toll_booth":
            puntos = [(x.lat, x.lon) for x in w.nodes if x.location.valid()]
            if puntos:
                self.salida.append({
                    "osm": f"w{w.id}",
                    "lat": sum(a for a, _ in puntos) / len(puntos),
                    "lon": sum(b for _, b in puntos) / len(puntos),
                    "tags": t,
                })


if __name__ == "__main__":
    h = Casetas()
    h.apply_file(sys.argv[1], locations=True)
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(h.salida, f, ensure_ascii=False)
    print(len(h.salida))
