# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "rasterio", "scipy", "pandas", "numpy", "httpx"]
# ///
"""Temperatura de superficie y dosel por manzana de las metrópolis que ya tienen sus
rásteres (`scripts/ambiental/ciudades.sh`), para `mapo_core.caminabilidad`
(docs/producto/caminabilidad.md, "Calor y sombra de árboles").

    uv run --script scripts/caminabilidad/ambiente_manzanas.py --ciudades CIUDADES --salida CSV [ciudad ...]

Por manzana del Marco Geoestadístico (API de INEGI, los municipios de cada `ciudad.json`):
- `lst_c` y `px_lst`: temperatura de superficie media de los píxeles de 30 m con el centro
  dentro (mediana de la temporada seca de 2025) y cuántos son; sin píxel, vacía.
- `dosel_franja_pct`: % de dosel (10 m) en la franja de 15 m alrededor (banqueta y media
  calle; cada píxel fuera de manzana va a la más cercana) y `dosel_manzana_pct`, dentro.
El dosel se lee por ventanas con un margen de tres píxeles, para que la Ciudad de México
quepa en la memoria de Pixilate.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import geopandas as gpd
import httpx
import numpy as np
import pandas as pd

API_MZA = "https://gaia.inegi.org.mx/wscatgeo/v2/geo/mza/{ent}/{mun}"
VENTANA = 2048
MARGEN = 3


def manzanas(c: dict, cache: Path) -> gpd.GeoDataFrame:
    if cache.exists():
        return gpd.read_file(cache)
    partes = []
    with httpx.Client(timeout=300) as cli:
        for clave in c["municipios"]:
            r = cli.get(API_MZA.format(ent=clave[:2], mun=clave[2:]))
            r.raise_for_status()
            feats = r.json()["features"]
            if feats:
                partes.append(gpd.GeoDataFrame.from_features(feats, crs=4326)[["cvegeo", "geometry"]])
    g = pd.concat(partes, ignore_index=True).drop_duplicates("cvegeo").reset_index(drop=True)
    g.to_file(cache)
    return g


def _sumar(ids: np.ndarray, val: np.ndarray, n: int, suma: np.ndarray, cuenta: np.ndarray) -> None:
    ok = (ids > 0) & np.isfinite(val)
    cuenta += np.bincount(ids[ok], minlength=n + 1)
    suma += np.bincount(ids[ok], weights=val[ok], minlength=n + 1)


def dosel(mz: gpd.GeoDataFrame, ruta: Path) -> tuple[np.ndarray, np.ndarray]:
    import rasterio
    from rasterio import features, windows
    from scipy import ndimage
    from shapely.geometry import box

    n = len(mz)
    sf, cf, sd, cd = (np.zeros(n + 1) for _ in range(4))
    with rasterio.open(ruta) as r:
        mzp = mz.to_crs(r.crs)
        indice = mzp.sindex
        for fila in range(0, r.height, VENTANA):
            for col in range(0, r.width, VENTANA):
                w = windows.Window(col - MARGEN, fila - MARGEN, VENTANA + 2 * MARGEN, VENTANA + 2 * MARGEN)
                w = w.intersection(windows.Window(0, 0, r.width, r.height))
                tr = r.window_transform(w)
                caja = windows.bounds(w, r.transform)
                cuales = np.sort(indice.query(box(*caja)))  # el mismo orden que sin ventanas
                if len(cuales) == 0:
                    continue
                forma = (int(w.height), int(w.width))
                ids = features.rasterize(((mzp.geometry.iloc[i], i + 1) for i in cuales), out_shape=forma,
                                         transform=tr, fill=0, dtype="int32")
                val = r.read(1, window=w, masked=True).filled(np.nan).astype("float32")
                dist, (ii, jj) = ndimage.distance_transform_edt(ids == 0, return_indices=True)
                franja = np.where((ids == 0) & (dist <= 1.5), ids[ii, jj], 0)
                # Solo el centro de la ventana: el margen es de la vecina.
                y0, x0 = fila - int(w.row_off), col - int(w.col_off)
                centro = (slice(y0, y0 + VENTANA), slice(x0, x0 + VENTANA))
                _sumar(franja[centro], val[centro], n, sf, cf)
                _sumar(ids[centro], val[centro], n, sd, cd)
    with np.errstate(invalid="ignore", divide="ignore"):
        return (sf / cf)[1:], (sd / cd)[1:]


def temperatura(mz: gpd.GeoDataFrame, ruta: Path) -> tuple[np.ndarray, np.ndarray]:
    import rasterio
    from rasterio import features

    with rasterio.open(ruta) as r:
        val = r.read(1, masked=True).filled(np.nan).astype("float32")
        ids = features.rasterize(((g, i + 1) for i, g in enumerate(mz.to_crs(r.crs).geometry)),
                                 out_shape=(r.height, r.width), transform=r.transform, fill=0, dtype="int32")
    s, c = np.zeros(len(mz) + 1), np.zeros(len(mz) + 1)
    _sumar(ids, val, len(mz), s, c)
    with np.errstate(invalid="ignore", divide="ignore"):
        return (s / c)[1:], c[1:]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ciudades", type=Path, required=True)
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("ciudad", nargs="*", default=["zmg", "mty", "cdmx", "pue", "leo", "mer", "hmo", "qro", "tij", "jua", "slp", "tol", "ags",
                                                            "lag", "mxl", "sal", "chi", "cul", "cue", "mor", "vil", "can", "cam"])
    a = ap.parse_args()
    partes = []
    for nombre in a.ciudad:
        carpeta = a.ciudades / nombre
        c = json.loads((carpeta / "ciudad.json").read_text())
        mz = manzanas(c, carpeta / "manzanas.gpkg")
        t = pd.DataFrame({"cvegeo": mz.cvegeo, "metropoli": c["clave_metropoli"]})
        t["lst_c"], t["px_lst"] = temperatura(mz, carpeta / "temperatura_superficie_secas_2025_C.tif")
        t["dosel_franja_pct"], t["dosel_manzana_pct"] = dosel(mz, carpeta / "dosel_cobertura_10m.tif")
        print(f"{nombre}: {len(t):,} manzanas; sin píxel de temperatura {(t.px_lst == 0).sum():,}; "
              f"dosel de franja mediano {t.dosel_franja_pct.median():.1f} %", flush=True)
        partes.append(t)
    t = pd.concat(partes, ignore_index=True).drop_duplicates("cvegeo")
    t["px_lst"] = t.px_lst.astype(int)
    a.salida.parent.mkdir(parents=True, exist_ok=True)
    t.round({"lst_c": 2, "dosel_franja_pct": 2, "dosel_manzana_pct": 2}).to_csv(a.salida, index=False)
    print(a.salida, len(t))


if __name__ == "__main__":
    main()
