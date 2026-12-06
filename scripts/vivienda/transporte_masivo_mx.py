"""Estaciones de transporte masivo del país para el servicio "Estación de transporte
masivo" de la accesibilidad (docs/producto/accesibilidad.md, "Transporte masivo").

    python3 scripts/vivienda/transporte_masivo_mx.py --gtfs ~/srv/mapo-crudos/transporte \
        --zmg mapo_core/data/osm/transporte_masivo_zmg.csv --salida mapo_core/data/osm/transporte_masivo_mx.csv

Solo biblioteca estándar. Un sistema entra completo y con su conteo de estaciones cotejado
contra uno publicado, o no entra (la lista de fuera y por qué, en el documento):

- Del GTFS de la CDMX (las paradas de las rutas de cada agencia): Metro, Metrobús, Tren
  Ligero, Cablebús, Tren Suburbano y El Insurgente.
- De OpenStreetMap (cada red etiqueta distinto, revisado el 2026-12-05): el ramal del
  Suburbano al AIFA, Mexicable, Metrorrey, Ecovía, la troncal del Tuzobús y el Tren Ligero de
  Campeche.
- De la ZMG, las filas de `transporte_masivo_zmg.csv` (`transporte_masivo.py`).
"""
from __future__ import annotations

import argparse
import csv
import io
import json
import time
import urllib.parse
import urllib.request
import zipfile
from collections import defaultdict
from pathlib import Path

OVERPASS = "https://overpass-api.de/api/interpreter"
MX = 'area["ISO3166-1"="MX"][admin_level=2]->.mx;'

# (red, zip, agencia o None para todas las del feed)
GTFS = [
    ("STC Metro", "cdmx-semovi", "Sistema de Transporte Colectivo Metro"),
    ("Metrobús", "cdmx-metrobus", None),
    ("Tren Ligero (CDMX)", "cdmx-semovi", "Servicio de Tren Ligero"),
    ("Cablebús", "cdmx-semovi", "Cablebus"),
    ("Tren Suburbano", "cdmx-semovi", "Ferrocarriles Suburbanos"),
    ("El Insurgente", "cdmx-insurgente", None),
]

# (red, consulta de Overpass dentro de México): solo nodos de estación, andén o parada.
OSM = [
    ("Tren Suburbano (ramal AIFA)", 'nwr["railway"~"^(station|halt)$"]["network"="Ferrocarril Felipe Ángeles"](area.mx);'
                                    'nwr["public_transport"="station"]["network"="Ferrocarril Felipe Ángeles"](area.mx);'),
    # La "Línea 3" de OSM no opera; las torres llevan la misma red.
    ("Mexicable", 'node["aerialway"="station"]["network"~"^Mexicable"]["network"!~"3"](area.mx);'
                  'node["public_transport"="station"]["network"~"^Mexicable"]["network"!~"3"](area.mx);'),
    # Las líneas 4 y 6 no abren antes de 2027: solo las relaciones de las líneas 1 a 3.
    ("Metrorrey", 'relation["route"="subway"]["network"="Metrorrey"](area.mx);'),
    ("Ecovía", 'nwr["public_transport"="station"]["network"="Ecovía"](area.mx);'),
    # Las "RA" son alimentadoras: camión común, no masivo.
    ("Tuzobús", 'relation["route"="bus"]["network"="Tuzobús"]["name"~"^Troncal"](area.mx);'),
    ("Tren Ligero de Campeche", 'node["public_transport"~"^(platform|stop_position)$"]["network"~"^Tren ligero de Campeche$",i](area.mx);'),
]


def overpass(cuerpo: str) -> list[dict]:
    datos = urllib.parse.urlencode({"data": f"[out:json][timeout:240];{MX}{cuerpo}"}).encode()
    for espera in (0, 15, 30, 60, 120):
        time.sleep(espera)
        try:
            pedido = urllib.request.Request(OVERPASS, data=datos, headers={"User-Agent": "mapo-datos/0.1"})
            with urllib.request.urlopen(pedido, timeout=300) as r:
                return json.load(r)["elements"]
        except (OSError, ValueError):
            continue
    raise RuntimeError("Overpass no respondió con JSON tras cinco intentos")


def de_osm(red: str, consulta: str) -> list[dict]:
    if consulta.startswith("relation"):
        # Paradas y andenes de las relaciones de ruta.
        cuerpo = f"({consulta})->.r;(node(r.r);way(r.r););out center tags;.r out body;"
        elementos = overpass(cuerpo)
        miembros = {(m["type"], m["ref"]) for e in elementos if e["type"] == "relation"
                    for m in e["members"] if m["role"].startswith(("stop", "platform"))}
        elementos = [e for e in elementos if (e["type"], e["id"]) in miembros]
    else:
        elementos = overpass(f"({consulta});out center tags;")
    filas = []
    for e in elementos:
        c = e.get("center") or e
        if "lon" not in c:  # un miembro sin geometría en el extracto
            continue
        filas.append({"red": red, "nombre": e.get("tags", {}).get("name", ""), "lon": c["lon"], "lat": c["lat"],
                      "origen": "anden" if e.get("tags", {}).get("public_transport") == "platform" else "estacion"})
    return filas


def de_gtfs(red: str, zip_: Path, agencia: str | None) -> list[dict]:
    with zipfile.ZipFile(zip_) as z:
        def tabla(n):
            return csv.DictReader(io.TextIOWrapper(z.open(n), encoding="utf-8-sig"))
        agencias = {a.get("agency_id", ""): a["agency_name"] for a in tabla("agency.txt")}
        rutas = {r["route_id"] for r in tabla("routes.txt")
                 if agencia is None or agencias.get(r.get("agency_id", ""), "") == agencia}
        viajes = {v["trip_id"] for v in tabla("trips.txt") if v["route_id"] in rutas}
        usadas = {p["stop_id"] for p in tabla("stop_times.txt") if p["trip_id"] in viajes}
        return [{"red": red, "nombre": p["stop_name"].strip(), "lon": float(p["stop_lon"]),
                 "lat": float(p["stop_lat"]), "origen": "gtfs"} for p in tabla("stops.txt") if p["stop_id"] in usadas]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--gtfs", required=True, help="carpeta con cdmx-semovi.zip, cdmx-metrobus.zip y cdmx-insurgente.zip")
    ap.add_argument("--zmg", required=True, help="transporte_masivo_zmg.csv")
    ap.add_argument("--salida", required=True)
    a = ap.parse_args()

    filas = []
    for red, feed, agencia in GTFS:
        filas += de_gtfs(red, Path(a.gtfs) / f"{feed}.zip", agencia)
    for red, consulta in OSM:
        filas += de_osm(red, consulta)
    with open(a.zmg, encoding="utf-8", newline="") as f:
        filas += list(csv.DictReader(f))

    por_red: dict[str, int] = defaultdict(int)
    for f in filas:
        por_red[f["red"]] += 1
    for red, n in sorted(por_red.items()):
        print(f"{red}: {n} puntos")
    with open(a.salida, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["red", "nombre", "lon", "lat", "origen"])
        w.writeheader()
        w.writerows(filas)


if __name__ == "__main__":
    main()
