# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "rasterio", "scipy", "pandas", "numpy", "httpx", "duckdb>=1.1",
#                 "pvlib", "pyproj"]
# ///
"""Altura de edificios de Open Buildings 2.5D Temporal (Google, 2023) en las metrópolis con
rásteres: sombra sobre la banqueta por manzana y la altura de cada edificio de Overture para
los edificios en 3D de /mapa (docs/producto/caminabilidad.md, "Edificios y sombra").

    uv run --script scripts/caminabilidad/edificios.py --ciudades CIUDADES --salida SALIDA --paso PASO [ciudad ...]

En Pixilate, con tope de memoria (la VM de WSL es la de producción; el 2026-12-06 el paso
`overture` junto con otras cosas la colgó):

    systemd-run --user --scope -p MemoryMax=3G uv run --script ...

CIUDADES es la salida de `scripts/ambiental/ciudades.sh` (cada ciudad con `ciudad.json` y el
`manzanas.gpkg` que deja `ambiente_manzanas.py`).

- `mosaicos`: los mosaicos de 2023 de la zona UTM de cada ciudad que tocan su caja (bucket
  público `open-buildings-temporal-data`), leídos en su reducción de 4 m (la resolución
  efectiva) y guardados como altura en decímetros, 0 sin edificio (`SALIDA/CIUDAD/ob/`).
- `sombra`: por manzana, % de su área con edificio, altura media y máxima, y % de la franja
  de 4 m alrededor (la banqueta) a la sombra de los edificios el 21 de junio y el 21 de
  diciembre a las 9, 12 y 15 h, hora local. Por ventanas de 8 km con 400 m de margen (la
  sombra de una torre de 100 m con el sol a 14°). Suelo plano y sin árboles.
- `overture`: cada edificio de Overture en la caja con la altura media de Google dentro de su
  huella (`SALIDA/CIUDAD/edificios.geojsonl`); sin píxel de edificio, sin altura.
  El que cae en la caja de un lugar anterior de `lugares.csv` se salta: ya está en el suyo.

Las teselas las hace `teselas.sh`.
"""
from __future__ import annotations

import argparse
import json
import math
import time
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd

import lugares

BUCKET = "https://storage.googleapis.com/open-buildings-temporal-data/"
LISTA = "https://storage.googleapis.com/storage/v1/b/open-buildings-temporal-data/o"
OVERTURE = "s3://overturemaps-us-west-2/release/2026-11-18.0/theme=buildings/type=building/*"
PRESENCIA = 0.5
RES = 4.0
VENTANA = 2048  # píxeles de 4 m: 8.2 km
MARGEN = 100  # 400 m
FRANJA = 1.0  # píxeles: la banqueta es el anillo de 4 m alrededor de la manzana
HORAS = [(mes, h) for mes in ("06", "12") for h in (9, 12, 15)]


def _ciudad(ciudades: Path, nombre: str) -> dict:
    return json.loads((ciudades / nombre / "ciudad.json").read_text())


# ------------------------------------------------------------------ mosaicos

def _manifiestos(epsg: int) -> list[str]:
    import httpx

    nombres, token = [], None
    with httpx.Client(timeout=120) as cli:
        while True:
            params = {"prefix": "v1/manifests/", "fields": "items(name),nextPageToken", "maxResults": 1000}
            if token:
                params["pageToken"] = token
            d = cli.get(LISTA, params=params).raise_for_status().json()
            nombres += [i["name"] for i in d.get("items", [])]
            token = d.get("nextPageToken")
            if not token:
                break
    return [n for n in nombres if n.endswith(f"_EPSG_{epsg}_2023_06_30.json")]


def _indice(epsg: int, salida: Path) -> list[dict]:
    """Los mosaicos de 2023 de una zona UTM con su caja en metros. Se guarda en SALIDA: leer los
    manifiestos tarda más de un minuto y cada zona tiene decenas de lugares."""
    import httpx

    guardado = salida / f"mosaicos_{epsg}.json"
    if guardado.exists():
        return json.loads(guardado.read_text())
    indice = []
    for m in _manifiestos(epsg):
        d = httpx.get(BUCKET + m, timeout=120).raise_for_status().json()
        prefijo = d["uriPrefix"].replace("gs://open-buildings-temporal-data/", BUCKET)
        for fuente in (f for ts in d["tilesets"] for f in ts["sources"]):
            a, dim = fuente["affineTransform"], fuente["dimensions"]
            izq, arriba = a["translateX"], a["translateY"]
            indice.append({"url": prefijo + fuente["uris"][0], "caja": [
                izq, arriba + dim["height"] * a["scaleY"], izq + dim["width"] * a["scaleX"], arriba]})
    parcial = guardado.with_suffix(".parcial")
    parcial.write_text(json.dumps(indice))
    parcial.rename(guardado)
    return indice


def mosaicos_de(c: dict, salida: Path) -> list[dict]:
    """Los mosaicos que tocan la caja, con su zona UTM. Google reparte los edificios por zona: si la
    caja cruza un límite (La Piedad, en los 102°), también los de la vecina."""
    from pyproj import Transformer

    o, s, e, n = c["caja"]
    zonas = [c["epsg"]]
    if c.get("por_manzana"):  # las 23 de antes se calcularon solo con la suya
        zonas += sorted({lugares.epsg_utm(o), lugares.epsg_utm(e)} - {c["epsg"]})
    tocan = []
    for z in zonas:
        xs, ys = Transformer.from_crs(4326, z, always_xy=True).transform([o, e, o, e], [s, s, n, n])
        caja = min(xs) - 500, min(ys) - 500, max(xs) + 500, max(ys) + 500
        tocan += [m | {"epsg": z} for m in _indice(z, salida) if lugares.toca(m["caja"], caja)]
    return tocan


def _abrir(url: str, factor: int):
    """El mosaico en su reducción de `factor` (0.5 m por factor). rasterio da los factores
    del más grueso al más fino, así que el nivel se busca por factor."""
    import rasterio

    with rasterio.open("/vsicurl/" + url) as r:
        nivel = r.overviews(1).index(factor)
    return rasterio.open("/vsicurl/" + url, overview_level=nivel)


def paso_mosaicos(c: dict, carpeta: Path) -> None:
    import rasterio

    mosaicos = mosaicos_de(c, carpeta.parent)
    urls = [m["url"] for m in mosaicos]
    destino = carpeta / "ob"
    destino.mkdir(parents=True, exist_ok=True)
    (carpeta / "ob.json").write_text(json.dumps(urls, indent=1))
    t0 = time.time()
    for k, m in enumerate(mosaicos):
        u, propia = m["url"], m["epsg"] == c["epsg"]
        sal = destino / (Path(u).name if propia else f"{m['epsg']}_{Path(u).name}")
        if sal.exists():
            continue
        with _abrir(u, 8) as r:
            alt, pres = r.read(2), r.read(3)
            perfil = {"driver": "GTiff", "height": r.height, "width": r.width, "count": 1, "dtype": "uint16",
                      "crs": r.crs, "transform": r.transform, "compress": "deflate", "tiled": True, "nodata": None}
        h = np.where((pres >= PRESENCIA) & (alt > 0), np.round(alt * 10), 0).clip(0, 65535).astype("uint16")
        if not propia:
            h, perfil = _a_zona(h, perfil, c["epsg"])
        parcial = sal.with_suffix(".parcial")
        with rasterio.open(parcial, "w", **perfil) as w:
            w.write(h, 1)
        parcial.rename(sal)
        print(f"  {k + 1}/{len(urls)} {time.time() - t0:.0f} s", flush=True)
    print(f"{c['ciudad']}: {len(urls)} mosaicos en {destino}")


def _a_zona(h: np.ndarray, perfil: dict, epsg: int) -> tuple[np.ndarray, dict]:
    """Un mosaico de la zona UTM vecina, llevado a la del lugar para poder unirlo con los suyos."""
    from rasterio.enums import Resampling
    from rasterio.transform import array_bounds
    from rasterio.warp import calculate_default_transform, reproject

    crs = f"EPSG:{epsg}"
    tr, ancho, alto = calculate_default_transform(perfil["crs"], crs, h.shape[1], h.shape[0],
                                                  *array_bounds(*h.shape, perfil["transform"]), resolution=RES)
    otra = np.zeros((alto, ancho), dtype=h.dtype)
    reproject(h, otra, src_transform=perfil["transform"], src_crs=perfil["crs"], dst_transform=tr, dst_crs=crs,
              resampling=Resampling.nearest)
    return otra, perfil | {"height": alto, "width": ancho, "crs": crs, "transform": tr}


def _altura(locales: list, caja: tuple) -> tuple[np.ndarray, object]:
    """La altura en metros dentro de `caja` (x0, y0, x1, y1), a 4 m; 0 sin edificio o sin mosaico."""
    from rasterio import merge
    from rasterio.transform import from_origin

    tocan = [r for r in locales
             if r.bounds.left < caja[2] and r.bounds.right > caja[0] and r.bounds.bottom < caja[3] and r.bounds.top > caja[1]]
    if not tocan:
        ancho, alto = round((caja[2] - caja[0]) / RES), round((caja[3] - caja[1]) / RES)
        return np.zeros((alto, ancho), dtype="float32"), from_origin(caja[0], caja[3], RES, RES)
    mos, tr = merge.merge(tocan, bounds=caja, res=RES, nodata=0)
    return mos[0].astype("float32") / 10, tr


def _locales(carpeta: Path) -> list:
    import rasterio

    return [rasterio.open(p) for p in sorted((carpeta / "ob").glob("*.tif"))]


# ------------------------------------------------------------------ sombra

def _sombra(h: np.ndarray, azimut: float, elevacion: float, tope: int, res: float = RES) -> np.ndarray:
    """Píxeles en sombra: alguno en dirección del sol, a distancia d, mide más que la altura
    de aquí más d por la tangente de la elevación (suelo plano). Hasta `tope` píxeles."""
    if elevacion <= 0:
        return np.ones_like(h, dtype=bool)
    tan = np.tan(np.radians(elevacion))
    dx, dy = np.sin(np.radians(azimut)), -np.cos(np.radians(azimut))  # las filas crecen al sur
    pasos = min(int(float(h.max() - h.min()) / tan / res) + 1, tope)
    sombra = np.zeros(h.shape, dtype=bool)
    desplazada = np.empty_like(h)
    for k in range(1, pasos + 1):
        ox, oy = round(k * dx), round(k * dy)
        desplazada.fill(0)
        ys, yd = (slice(oy, None), slice(None, -oy or None)) if oy >= 0 else (slice(None, oy), slice(-oy, None))
        xs, xd = (slice(ox, None), slice(None, -ox or None)) if ox >= 0 else (slice(None, ox), slice(-ox, None))
        desplazada[yd, xd] = h[ys, xs]
        sombra |= desplazada - k * res * tan > h + 0.5
    return sombra


def _sol(c: dict) -> pd.DataFrame:
    import pvlib

    o, s, e, n = c["caja"]
    zona = c.get("huso") or lugares.husos.de_zona([], c["municipios"])
    tiempos = pd.DatetimeIndex([f"2025-{m}-21 {h}:00" for m, h in HORAS], tz=zona)
    return pvlib.solarposition.get_solarposition(tiempos, (s + n) / 2, (o + e) / 2)


def paso_sombra(c: dict, carpeta: Path) -> None:
    from rasterio import features
    from scipy import ndimage
    from shapely.geometry import box

    mz = gpd.read_file(carpeta / "manzanas.gpkg").to_crs(c["epsg"])
    indice = mz.sindex
    n = len(mz)
    sol = _sol(c)
    locales = _locales(carpeta)
    # Acumuladores por manzana (el 0 es "ninguna"): píxeles, de edificio, suma y máximo de
    # altura dentro; píxeles de banqueta y, por hora, cuántos a la sombra.
    px, px_edif, suma, maximo, banq = (np.zeros(n + 1) for _ in range(5))
    somb = np.zeros((len(HORAS), n + 1))
    x0, y0, x1, y1 = mz.total_bounds
    x0, y0 = np.floor(x0 / RES) * RES - RES, np.floor(y0 / RES) * RES - RES
    lado, m = VENTANA * RES, MARGEN * RES
    t0, k = time.time(), 0
    for wy in np.arange(y0, y1, lado):
        for wx in np.arange(x0, x1, lado):
            caja = (wx - m, wy - m, wx + lado + m, wy + lado + m)
            cuales = np.sort(indice.query(box(*caja)))  # el mismo orden en cada ventana
            if len(cuales) == 0:
                continue
            h, tr = _altura(locales, caja)
            ids = features.rasterize(((mz.geometry.iloc[i], i + 1) for i in cuales), out_shape=h.shape,
                                     transform=tr, fill=0, dtype="int32")
            dist, (ii, jj) = ndimage.distance_transform_edt(ids == 0, return_indices=True)
            franja = np.where((ids == 0) & (dist <= FRANJA), ids[ii, jj], 0)
            # Solo el centro de la ventana: el margen es de la vecina.
            c_ = (slice(MARGEN, MARGEN + VENTANA), slice(MARGEN, MARGEN + VENTANA))
            dentro, hc, fr = ids[c_], h[c_], franja[c_]
            px += np.bincount(dentro.ravel(), minlength=n + 1)
            ed = (dentro > 0) & (hc > 0)
            px_edif += np.bincount(dentro[ed], minlength=n + 1)
            suma += np.bincount(dentro[ed], weights=hc[ed], minlength=n + 1)
            np.maximum.at(maximo, dentro[ed], hc[ed])
            en = fr > 0
            banq += np.bincount(fr[en], minlength=n + 1)
            if h.max() > 0:
                for j, (_, s) in enumerate(sol.iterrows()):
                    sm = _sombra(h, s.azimuth, s.apparent_elevation, MARGEN)[c_]
                    somb[j] += np.bincount(fr[en], weights=sm[en], minlength=n + 1)
            k += 1
            print(f"  ventana {k}: {time.time() - t0:.0f} s", flush=True)
    for r in locales:
        r.close()
    with np.errstate(invalid="ignore", divide="ignore"):
        t = pd.DataFrame({
            "cvegeo": mz.cvegeo, "metropoli": c["clave_metropoli"], "px_banqueta": banq[1:].astype(int),
            "edificio_pct": 100 * px_edif[1:] / px[1:], "altura_media_m": suma[1:] / px_edif[1:],
            "altura_max_m": np.where(px_edif[1:] > 0, maximo[1:], np.nan)})
        for j, (mes, hh) in enumerate(HORAS):
            t[f"sombra_{'jun' if mes == '06' else 'dic'}_{hh:02d}"] = np.where(banq[1:] > 0, 100 * somb[j][1:] / banq[1:], np.nan)
    # Sin píxeles (manzanas de menos de 16 m²), sin dato.
    t.loc[t.index[px[1:] == 0], "edificio_pct"] = np.nan
    t.round(1).to_csv(carpeta / "sombra_manzanas.csv", index=False)
    print(f"{c['ciudad']}: {n:,} manzanas en {time.time() - t0:.0f} s")
    print(t.describe(percentiles=[.1, .5, .9]).round(1).to_string())


# ------------------------------------------------------------------ overture

def paso_overture(c: dict, carpeta: Path) -> None:
    import duckdb
    from pyproj import Transformer
    from rasterio import features

    o, s, e, n = c["caja"]
    con = duckdb.connect()
    for sql in ("INSTALL httpfs", "LOAD httpfs", "INSTALL spatial", "LOAD spatial", "SET s3_region='us-west-2'",
                "SET memory_limit='1500MB'", "SET threads=2"):
        con.execute(sql)
    locales = _locales(carpeta)
    a_utm = Transformer.from_crs(4326, c["epsg"], always_xy=True)
    salida = carpeta / "edificios.geojsonl"
    parcial = salida.with_suffix(".parcial")
    total = con_altura = 0
    t0 = time.time()
    # Por pedazos de 0.25° o menos: una ciudad grande entera no cabe en la memoria.
    pasos = min(4, math.ceil(max(e - o, n - s) / 0.25))
    ajenas = lugares.cajas_antes(c["ciudad"])
    with parcial.open("w") as f:
        for i in range(pasos):
            for j in range(pasos):
                bo, bs = o + (e - o) * i / pasos, s + (n - s) * j / pasos
                be, bn = o + (e - o) * (i + 1) / pasos, s + (n - s) * (j + 1) / pasos
                # Cada edificio en el pedazo donde cae el centro de su caja: ninguno sale dos veces.
                d = con.execute(f"""
                    SELECT ST_AsWKB(geometry) AS wkb FROM read_parquet('{OVERTURE}', hive_partitioning = 1)
                    WHERE bbox.xmin <= {be} AND bbox.xmax >= {bo} AND bbox.ymin <= {bn} AND bbox.ymax >= {bs}
                      AND (bbox.xmin + bbox.xmax) / 2 >= {bo} AND (bbox.xmin + bbox.xmax) / 2 < {be}
                      AND (bbox.ymin + bbox.ymax) / 2 >= {bs} AND (bbox.ymin + bbox.ymax) / 2 < {bn}""").df()
                if d.empty:
                    continue
                g = gpd.GeoSeries.from_wkb(d.wkb.apply(bytes), crs=4326)
                b = g.bounds
                x, y = (b.minx + b.maxx) / 2, (b.miny + b.maxy) / 2
                suyo = g.geom_type.isin(["Polygon", "MultiPolygon"])
                for ao, as_, ae, an in ajenas:
                    suyo &= ~(x.between(ao, ae, "left") & y.between(as_, an, "left"))
                g = g[suyo].reset_index(drop=True)
                if g.empty:
                    continue
                u = g.to_crs(c["epsg"])
                xs, ys = a_utm.transform([bo, be, bo, be], [bs, bs, bn, bn])
                caja = (min(xs) - 200, min(ys) - 200, max(xs) + 200, max(ys) + 200)
                caja = tuple(np.floor(np.array(caja) / RES) * RES)
                h, tr = _altura(locales, caja)
                ids = features.rasterize(((geom, k + 1) for k, geom in enumerate(u)), out_shape=h.shape,
                                         transform=tr, fill=0, dtype="int32")
                nn = len(u)
                en = ids > 0
                todos = np.bincount(ids[en], minlength=nn + 1)[1:]
                ed = en & (h > 0)
                de_edif = np.bincount(ids[ed], minlength=nn + 1)[1:]
                sumh = np.bincount(ids[ed], weights=h[ed], minlength=nn + 1)[1:]
                # Huellas de menos de un píxel: la altura del píxel de su centro.
                cen = u.representative_point()
                col, fila = ~tr * (cen.x.values, cen.y.values)
                fi = np.clip(np.floor(fila).astype(int), 0, h.shape[0] - 1)
                co = np.clip(np.floor(col).astype(int), 0, h.shape[1] - 1)
                h_centro = h[fi, co]
                with np.errstate(invalid="ignore", divide="ignore"):
                    media = np.where(de_edif * 2 >= np.maximum(todos, 1), sumh / np.maximum(de_edif, 1), np.nan)
                altura = np.where(todos == 0, np.where(h_centro > 0, h_centro, np.nan), media)
                for geom, a in zip(g, altura):
                    props = {} if np.isnan(a) else {"a": round(float(a), 1)}
                    f.write(json.dumps({"type": "Feature", "properties": props,
                                        "geometry": geom.__geo_interface__}, separators=(",", ":")) + "\n")
                total += nn
                con_altura += int(np.isfinite(altura).sum())
                print(f"  pedazo {i},{j}: {nn:,} edificios; {time.time() - t0:.0f} s", flush=True)
    parcial.rename(salida)
    for r in locales:
        r.close()
    print(f"{c['ciudad']}: {total:,} edificios, {con_altura:,} con altura ({100 * con_altura / max(total, 1):.1f} %)")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ciudades", type=Path, required=True)
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("--paso", required=True, choices=["mosaicos", "sombra", "overture"])
    ap.add_argument("ciudad", nargs="+")
    a = ap.parse_args()
    for nombre in a.ciudad:
        c = _ciudad(a.ciudades, nombre)
        carpeta = a.salida / nombre
        carpeta.mkdir(parents=True, exist_ok=True)
        mz = a.ciudades / nombre / "manzanas.gpkg"
        if not (carpeta / "manzanas.gpkg").exists() and mz.exists():
            (carpeta / "manzanas.gpkg").symlink_to(mz.resolve())
        globals()[f"paso_{a.paso}"](c, carpeta)


if __name__ == "__main__":
    main()
