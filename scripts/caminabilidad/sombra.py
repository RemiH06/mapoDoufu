# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "rasterio", "scipy", "pandas", "numpy", "duckdb>=1.1", "pvlib",
#                 "matplotlib", "httpx"]
# ///
"""Altura de edificios y sombra sobre la banqueta en la ZMG (sesión 35, estudio).

    uv run --script scripts/caminabilidad/sombra.py --base BASE --paso PASO [--zona NOMBRE]

BASE es la misma carpeta de `estudio.py` (necesita `manzanas_zmg.gpkg`).

- `mosaicos`: de los manifiestos de Open Buildings 2.5D Temporal de 2023 en la zona UTM 13N
  (`85_EPSG_32613` y `87_EPSG_32613`, bucket público `open-buildings-temporal-data`), los
  mosaicos que tocan la caja de la ZMG; deja la lista en `ob_zmg.json`.
- `overture`: edificios de Overture con altura o pisos dentro de la caja (casi todos de OSM),
  para validar.
- `alturas`: lee cada mosaico en su reducción de 4 m (su resolución efectiva),
  sin bajarlo entero, y acumula por manzana los píxeles de edificio (presencia de 0.5 o
  más) con su altura media y máxima; y por edificio de Overture, la altura media de Google.
- `sombra`: en una zona de muestra a 2 m, la sombra de los edificios a las 9, 12 y 15 h de
  los solsticios sobre la franja de 4 m alrededor de cada manzana (la banqueta).
"""
from __future__ import annotations

import argparse
import json
import time
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd

EPSG = 32613
OVERTURE = "s3://overturemaps-us-west-2/release/2026-11-18.0/theme=buildings/type=building/*"
CAJA = (-103.5655, 20.3924, -103.1209, 20.8698)
# Zonas de muestra (centro en grados, lado en m): torres, centro histórico y colonia popular.
ZONAS = {
    "andares": (-103.4115, 20.7100, 2000),
    "centro": (-103.3480, 20.6750, 2000),
    "oblatos": (-103.2940, 20.6880, 2000),
}
PRESENCIA = 0.5
BUCKET = "https://storage.googleapis.com/open-buildings-temporal-data/"
MANIFIESTOS = ("v1/manifests/85_EPSG_32613_2023_06_30.json", "v1/manifests/87_EPSG_32613_2023_06_30.json")


def paso_mosaicos(base: Path) -> None:
    import httpx
    from pyproj import Transformer

    t = Transformer.from_crs(4326, EPSG, always_xy=True)
    x0, y0 = t.transform(CAJA[0], CAJA[1])
    x1, y1 = t.transform(CAJA[2], CAJA[3])
    urls = []
    for m in MANIFIESTOS:
        d = httpx.get(BUCKET + m, timeout=120).raise_for_status().json()
        prefijo = d["uriPrefix"].replace("gs://open-buildings-temporal-data/", BUCKET)
        for fuente in (f for ts in d["tilesets"] for f in ts["sources"]):
            a, dim = fuente["affineTransform"], fuente["dimensions"]
            izq, arriba = a["translateX"], a["translateY"]
            der, abajo = izq + dim["width"] * a["scaleX"], arriba + dim["height"] * a["scaleY"]
            if izq < x1 and der > x0 and abajo < y1 and arriba > y0:
                urls.append(prefijo + fuente["uris"][0])
    (base / "ob_zmg.json").write_text(json.dumps(urls, indent=1))
    print(f"{len(urls)} mosaicos")


def paso_overture(base: Path) -> None:
    import duckdb

    o, s, e, n = CAJA
    con = duckdb.connect()
    for sql in ("INSTALL httpfs", "LOAD httpfs", "INSTALL spatial", "LOAD spatial", "SET s3_region='us-west-2'",
                "SET memory_limit='1500MB'", "SET threads=2"):
        con.execute(sql)
    d = con.execute(f"""
        SELECT id, height, num_floors, sources[1].dataset AS fuente, ST_AsWKB(geometry) AS wkb
        FROM read_parquet('{OVERTURE}', hive_partitioning = 1)
        WHERE bbox.xmin <= {e} AND bbox.xmax >= {o} AND bbox.ymin <= {n} AND bbox.ymax >= {s}
          AND (height IS NOT NULL OR num_floors IS NOT NULL)""").df()
    g = gpd.GeoDataFrame(d.drop(columns="wkb"), geometry=gpd.GeoSeries.from_wkb(d.wkb.apply(bytes)), crs=4326)
    g.to_file(base / "overture_con_altura_zmg.gpkg")
    print(f"{len(g):,} edificios con altura o pisos; con altura {g.height.notna().sum():,}; "
          f"con pisos {g.num_floors.notna().sum():,}; fuentes {g.fuente.value_counts().to_dict()}")


def _abrir(url: str, factor: int):
    """El mosaico en su reducción de `factor` (0.5 m por factor). rasterio da los factores
    del más grueso al más fino, así que el nivel se busca por factor."""
    import rasterio

    with rasterio.open("/vsicurl/" + url) as r:
        nivel = r.overviews(1).index(factor)
    return rasterio.open("/vsicurl/" + url, overview_level=nivel)


def _acumular(ids: np.ndarray, alt: np.ndarray, n: int, acc: dict) -> None:
    ok = ids > 0
    i, a = ids[ok], alt[ok]
    acc["px"] += np.bincount(i, minlength=n + 1)
    edif = np.isfinite(a)
    acc["px_edif"] += np.bincount(i[edif], minlength=n + 1)
    acc["suma"] += np.bincount(i[edif], weights=a[edif], minlength=n + 1)
    np.maximum.at(acc["max"], i[edif], a[edif])


def paso_alturas(base: Path) -> None:
    from rasterio import features, windows

    urls = json.loads((base / "ob_zmg.json").read_text())
    mz = gpd.read_file(base / "manzanas_zmg.gpkg").to_crs(EPSG)
    ov = gpd.read_file(base / "overture_con_altura_zmg.gpkg").to_crs(EPSG)
    nuevo = lambda n: {"px": np.zeros(n + 1), "px_edif": np.zeros(n + 1), "suma": np.zeros(n + 1),
                       "max": np.zeros(n + 1)}
    am, ao = nuevo(len(mz)), nuevo(len(ov))
    t0 = time.time()
    for k, u in enumerate(urls):
        # Reducción de 8: 3,125 píxeles de 4 m por mosaico de 12.5 km.
        with _abrir(u, 8) as r:
            alt, pres = r.read(2), r.read(3)
            tr, forma = r.transform, (r.height, r.width)
            caja = windows.bounds(windows.Window(0, 0, r.width, r.height), tr)
        alt = np.where((pres >= PRESENCIA) & (alt > 0), alt, np.nan).astype("float32")
        for gdf, acc in ((mz, am), (ov, ao)):
            sub = gdf.cx[caja[0]:caja[2], caja[1]:caja[3]]
            if sub.empty:
                continue
            ids = features.rasterize(((g, i + 1) for i, g in zip(sub.index, sub.geometry)), out_shape=forma,
                                     transform=tr, fill=0, dtype="int32")
            _acumular(ids, alt, len(gdf), acc)
        print(f"{k + 1}/{len(urls)} {time.time() - t0:.0f} s", flush=True)
    with np.errstate(invalid="ignore", divide="ignore"):
        rm = pd.DataFrame({"cvegeo": mz.cvegeo, "px": am["px"][1:], "edif_pct": 100 * am["px_edif"][1:] / am["px"][1:],
                           "altura_media_m": am["suma"][1:] / am["px_edif"][1:], "altura_max_m": am["max"][1:]})
        ro = pd.DataFrame({"id": ov.id, "height": ov.height, "num_floors": ov.num_floors, "fuente": ov.fuente,
                           "area_m2": ov.area, "px": ao["px"][1:], "px_edif": ao["px_edif"][1:],
                           "google_media_m": ao["suma"][1:] / ao["px_edif"][1:], "google_max_m": ao["max"][1:]})
    rm.to_csv(base / "alturas_manzanas_zmg.csv", index=False)
    ro.to_csv(base / "alturas_overture_zmg.csv", index=False)
    print(rm.describe(percentiles=[.1, .5, .9, .99]).round(1).to_string())
    _validar(ro)


def _validar(ro: pd.DataFrame) -> None:
    # Altura de referencia: la medida, o 3 m por piso si solo trae pisos.
    ref = ro.height.fillna(3.0 * ro.num_floors)
    v = ro.assign(ref=ref)[(ro.px >= 4) & ref.notna() & (ref > 0)]
    vista = v.px_edif / v.px
    print(f"edificios de Overture con altura y 4 píxeles o más: {len(v):,}; Google lo ve como edificio en "
          f"la mitad o más de su huella: {100 * (vista >= .5).mean():.1f} %")
    v = v[vista >= .5]
    err = v.google_media_m - v.ref
    print(f"altura de Google contra la de OSM (n={len(v):,}): error medio {err.mean():.1f} m, "
          f"absoluto mediano {err.abs().median():.1f} m, Spearman {v.google_media_m.corr(v.ref, method='spearman'):.2f}")
    for a, b in ((0, 6), (6, 12), (12, 30), (30, 300)):
        s = v[(v.ref >= a) & (v.ref < b)]
        if len(s):
            e = s.google_media_m - s.ref
            print(f"  OSM {a}-{b} m: n={len(s):,}  Google mediana {s.google_media_m.median():.1f} m  "
                  f"OSM mediana {s.ref.median():.1f} m  error abs mediano {e.abs().median():.1f} m")


def _sombra(h: np.ndarray, res: float, azimut: float, elevacion: float) -> np.ndarray:
    """Píxeles en sombra: alguno en dirección del sol, a distancia d, mide más que la altura
    de aquí más d por la tangente de la elevación. `h` es altura sobre el terreno (suelo plano)."""
    if elevacion <= 0:
        return np.ones_like(h, dtype=bool)
    tan = np.tan(np.radians(elevacion))
    dx, dy = np.sin(np.radians(azimut)), -np.cos(np.radians(azimut))  # filas crecen al sur
    pasos = int(np.nanmax(h) / tan / res) + 1
    sombra = np.zeros(h.shape, dtype=bool)
    for k in range(1, pasos + 1):
        ox, oy = round(k * dx), round(k * dy)
        desplazada = np.full_like(h, 0.0)
        ys, yd = (slice(oy, None), slice(None, -oy or None)) if oy >= 0 else (slice(None, oy), slice(-oy, None))
        xs, xd = (slice(ox, None), slice(None, -ox or None)) if ox >= 0 else (slice(None, ox), slice(-ox, None))
        desplazada[yd, xd] = h[ys, xs]
        sombra |= desplazada - k * res * tan > h + 0.5
    return sombra


def paso_sombra(base: Path, zona: str) -> None:
    import matplotlib
    import pvlib
    from pyproj import Transformer
    from rasterio import features, merge
    from scipy import ndimage

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    lon, lat, lado = ZONAS[zona]
    cx, cy = Transformer.from_crs(4326, EPSG, always_xy=True).transform(lon, lat)
    caja = (cx - lado / 2, cy - lado / 2, cx + lado / 2, cy + lado / 2)
    res = 2.0
    urls = json.loads((base / "ob_zmg.json").read_text())
    t0 = time.time()
    fuentes = []
    for u in urls:
        r = _abrir(u, 4)  # 2 m
        b = r.bounds
        if b.left < caja[2] and b.right > caja[0] and b.bottom < caja[3] and b.top > caja[1]:
            fuentes.append(r)
    mos, tr = merge.merge(fuentes, bounds=caja, res=res, indexes=[2, 3], nodata=-99)
    for r in fuentes:
        r.close()
    alt, pres = mos
    h = np.where((pres >= PRESENCIA) & (alt > 0), alt, 0).astype("float32")
    print(f"zona {zona}: {h.shape} píxeles de {res} m, lectura {time.time() - t0:.0f} s; "
          f"edificio en {100 * (h > 0).mean():.1f} %, altura p99 {np.percentile(h[h > 0], 99):.1f} m, máx {h.max():.1f} m")
    mz = gpd.read_file(base / "manzanas_zmg.gpkg", bbox=tuple(gpd.GeoSeries.from_xy([caja[0], caja[2]], [caja[1], caja[3]],
                                                                               crs=EPSG).to_crs(4326).total_bounds.tolist()))
    mz = mz.to_crs(EPSG).reset_index(drop=True)
    ids = features.rasterize(((g, i + 1) for i, g in enumerate(mz.geometry)), out_shape=h.shape, transform=tr,
                             fill=0, dtype="int32")
    dist, (ii, jj) = ndimage.distance_transform_edt(ids == 0, return_indices=True)
    banqueta = np.where((ids == 0) & (dist * res <= 4), ids[ii, jj], 0)
    filas = []
    tiempos = pd.DatetimeIndex([f"2025-{m}-21 {hh}:00" for m in ("06", "12") for hh in (9, 12, 15)],
                               tz="America/Mexico_City")
    sol = pvlib.solarposition.get_solarposition(tiempos, lat, lon)
    figs = []
    for t, s in sol.iterrows():
        t1 = time.time()
        sm = _sombra(h, res, s.azimuth, s.apparent_elevation)
        en = banqueta > 0
        pct = np.bincount(banqueta[en], weights=sm[en], minlength=len(mz) + 1)[1:] / \
            np.maximum(np.bincount(banqueta[en], minlength=len(mz) + 1)[1:], 1)
        clave = t.strftime("%m-%d %H h")
        filas.append(pd.Series(100 * pct, name=clave))
        print(f"  {clave}: sol a {s.apparent_elevation:.0f}° de elevación, azimut {s.azimuth:.0f}°; banqueta en sombra "
              f"{100 * sm[en].mean():.1f} %; manzanas con más de la mitad {100 * (pct > .5).mean():.1f} %; "
              f"{time.time() - t1:.1f} s")
        figs.append((clave, sm))
    out = pd.concat(filas, axis=1)
    out.insert(0, "cvegeo", mz.cvegeo)
    out.to_csv(base / f"sombra_{zona}.csv", index=False)
    fig, ejes = plt.subplots(2, 3, figsize=(15, 10))
    for ax, (clave, sm) in zip(ejes.flat, figs):
        ax.imshow(np.where(h > 0, 2, sm.astype(int)), cmap="Greys", vmin=0, vmax=2.5, interpolation="nearest")
        ax.contour(ids > 0, levels=[0.5], colors="tab:orange", linewidths=0.3)
        ax.set_title(clave)
        ax.axis("off")
    fig.suptitle(f"Sombra de edificios, {zona} ({lado} m de lado, {res} m por píxel; gris oscuro: edificio)")
    fig.tight_layout()
    fig.savefig(base / f"sombra_{zona}.png", dpi=110)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--base", type=Path, required=True)
    ap.add_argument("--paso", required=True, choices=["mosaicos", "overture", "alturas", "sombra"])
    ap.add_argument("--zona", default="andares", choices=list(ZONAS))
    a = ap.parse_args()
    if a.paso == "sombra":
        paso_sombra(a.base, a.zona)
    else:
        globals()[f"paso_{a.paso}"](a.base)


if __name__ == "__main__":
    main()
