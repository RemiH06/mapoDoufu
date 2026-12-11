"""Minutos en transporte público de cada lugar a cada destino, con r5 (sesión 56).

Uso, dentro de la imagen de scripts/r5/Dockerfile:
    python calcular.py CARPETA RED.osm.pbf
CARPETA es la de `cli accesibilidad-tp preparar` (lugares.csv, destinos.csv, gtfs/*.zip,
datos.json); escribe ahí minutos.csv con lugar, servicio, minutos y destino: el más cercano
de cada servicio, solo si se llega en 120 minutos o menos y más rápido que a pie con el mismo
r5. Memoria de Java en R5PY_MEM.
"""

import datetime as dt
import json
import os
import sys
import time
from pathlib import Path

carpeta, red_pbf = Path(sys.argv[1]), sys.argv[2]
sys.argv[1:] = ["--max-memory", os.environ.get("R5PY_MEM", "5G")]  # antes de importar r5py

import geopandas as gpd  # noqa: E402
import pandas as pd  # noqa: E402
import r5py  # noqa: E402

# Lugares por matriz. r5py regresa cada par lugar-destino como un renglón de pandas: con 500
# lugares y los 28,794 destinos de Jalisco eran 14 millones de renglones por matriz, y Python
# pasó del tope de 5 GB del contenedor (Java tenía 4). Con 100, una quinta parte.
LOTE = int(os.environ.get("R5_LOTE", "100"))
MAX_MIN = 120


def puntos(ruta: Path) -> gpd.GeoDataFrame:
    df = pd.read_csv(ruta, dtype={"id": str})
    return gpd.GeoDataFrame(df, geometry=gpd.points_from_xy(df.lon, df.lat), crs="EPSG:4326")


datos = json.loads((carpeta / "datos.json").read_text(encoding="utf-8"))
lugares, destinos = puntos(carpeta / "lugares.csv"), puntos(carpeta / "destinos.csv")
gtfs = sorted(str(p) for p in (carpeta / "gtfs").glob("*.zip"))
print(f"{datos['cve_ent']}: {len(lugares)} lugares, {len(destinos)} destinos, {len(gtfs)} GTFS", flush=True)

inicio = time.time()
red = r5py.TransportNetwork(red_pbf, gtfs)
print(f"red en {time.time() - inicio:.0f} s", flush=True)

salida = dt.datetime.fromisoformat(f"{datos['dia']}T{datos['salida']}")


def menores(origenes, modos) -> pd.DataFrame:
    """El destino más cercano de cada servicio desde cada origen, en minutos."""
    m = r5py.TravelTimeMatrix(
        red, origins=origenes, destinations=destinos, departure=salida,
        departure_time_window=dt.timedelta(minutes=datos["ventana_min"]), transport_modes=modos,
        max_time=dt.timedelta(minutes=MAX_MIN), speed_walking=5.0, snap_to_network=True)
    m = pd.DataFrame(m.drop(columns="geometry", errors="ignore")).dropna(subset=["travel_time"])
    m["servicio"] = m.to_id.str.split("|").str[0]
    m = m.loc[m.groupby(["from_id", "servicio"]).travel_time.idxmin()]
    return m.rename(columns={"from_id": "lugar", "travel_time": "minutos", "to_id": "destino"})[
        ["lugar", "servicio", "minutos", "destino"]]


# Con transporte, r5 también considera ir a pie todo el camino, y su calle sale un minuto más
# rápida que la del OSRM a pie: sin comparar, contaría como transporte a quien solo camina.
# Solo se guarda lo que gana a pie con el mismo r5; lo demás se queda con el OSRM a pie.
partes = []
for i in range(0, len(lugares), LOTE):
    origenes = lugares.iloc[i:i + LOTE]
    tp = menores(origenes, [r5py.TransportMode.TRANSIT, r5py.TransportMode.WALK])
    pie = menores(origenes, [r5py.TransportMode.WALK])[["lugar", "servicio", "minutos"]]
    junto = tp.merge(pie, on=["lugar", "servicio"], how="left", suffixes=("", "_pie"))
    partes.append(junto[junto.minutos_pie.isna() | (junto.minutos < junto.minutos_pie)]
                  [["lugar", "servicio", "minutos", "destino"]])
    print(f"  {min(i + LOTE, len(lugares))} de {len(lugares)} en {time.time() - inicio:.0f} s", flush=True)

tmp = carpeta / "minutos.csv.tmp"
pd.concat(partes).to_csv(tmp, index=False)
tmp.replace(carpeta / "minutos.csv")
print(f"listo en {time.time() - inicio:.0f} s", flush=True)
