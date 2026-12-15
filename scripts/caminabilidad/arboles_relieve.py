# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "rasterio", "scipy", "pandas", "numpy", "httpx", "pvlib", "pyproj"]
# ///
"""Sombra de verdad sobre la banqueta: edificios, árboles y relieve, cada uno por separado y
todo junto (docs/producto/caminabilidad.md, "Sombra con árboles y relieve").

    uv run --script scripts/caminabilidad/arboles_relieve.py --ciudades CIUDADES --salida SALIDA --paso PASO [ciudad ...]

Va después de `edificios.py --paso mosaicos` (usa sus alturas en `SALIDA/CIUDAD/ob/`). En
Pixilate, con `systemd-run --user --scope -p MemoryMax=3G` como aquel.

- `copa`: altura de copa de Meta y WRI (CHMv2, 2026, 1 m, CC BY 4.0; bucket público
  `dataforgood-fb-data`) llevada a la rejilla de 4 m de los edificios: un píxel de 4 m tiene
  copa si la mitad o más de sus 16 de 1 m miden 3 m o más, y su altura es la media de esos.
  `SALIDA/CIUDAD/copa.tif`, en decímetros.
- `relieve`: Copernicus GLO-30 (30 m, DLR y Airbus, programa Copernicus) con 10 km de margen,
  en la zona UTM de la ciudad. Es un modelo de superficie: en la ciudad trae edificios y
  árboles; se les quita con una apertura de 5 píxeles (150 m) y un suavizado, para no
  contarlos dos veces. `SALIDA/CIUDAD/relieve.tif`, en metros.
- `sombra`: por manzana, % de su banqueta (franja de 4 m) a la sombra el 21 de junio y el 21
  de diciembre a las 9, 12 y 15 h de: árboles (su sombra en suelo plano, y la banqueta bajo
  una copa), relieve (cerros hasta 10 km) y todo junto (suelo, edificios y copa, más los
  cerros lejanos); con el % de la banqueta bajo copa. `SALIDA/CIUDAD/sombra_total_manzanas.csv`.
- `previa`: antes de calcular, qué ve cada fuente. `SALIDA/CIUDAD/mascara.csv`, por manzana, con el %
  que CHMv2 tapó y si le falta mosaico de edificios; y `fuentes.json`, con el % de la gente que vive
  donde cada una ve. Si CHMv2 ve a menos de VE_MIN %, `copa` sale en ceros sin bajar nada.
- `mascara`: va al final. Deja sin dato las manzanas que CHMv2 no vio (más de TAPADA_MAX % tapado en
  la fuente, o fuera del ráster) y las que no tienen mosaico de edificios: ahí salían en 0. Corrige
  ese CSV y el `sombra_manzanas.csv` de `edificios.py`. Hace la `previa` si falta.
- `arboles`: la copa de `copa.tif` vuelta manchas con su altura para los árboles en 3D de /mapa:
  solo a CERCA m o menos de una manzana (la caja de la ZMG trae La Primavera entera, que no da
  sombra a ninguna banqueta), sin los píxeles con edificio de Google (la copa de CHMv2 a veces
  se sube a una azotea),
  alturas en pasos de PASO_ARBOL m, los pedazos de menos de CRIBA píxeles juntados con la
  altura vecina dentro de la misma copa (ningún árbol suelto se pierde) y cada mancha
  simplificada a 2 m. En un cuadro de 8 km del centro de la ZMG, de 123 mil manchas a 50 mil.
  `SALIDA/CIUDAD/arboles.geojsonl`, en grados.

Las teselas las hace `teselas.sh`.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import time
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).parent))
import edificios as ed  # noqa: E402

# Versión 2 (CHMv2, marzo de 2026, con DINOv3), en mosaicos de nivel 10. La 1 veía la mitad de la
# copa de banqueta (docs/producto/caminabilidad.md, "Calles en metros"); se cambió en la sesión 44.
META = "https://dataforgood-fb-data.s3.amazonaws.com/forests/v2/global/dinov3_global_chm_v2_ml3/chm/{}.tif"
COPERNICUS = ("https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_{lat}_00_{lon}_00_DEM/"
              "Copernicus_DSM_COG_10_{lat}_00_{lon}_00_DEM.tif")
COPA_MIN = 3  # m: lo que el dosel de la sesión 36 ya cuenta como árbol
LEJOS = 10_000  # m de margen para los cerros
RES_REL = 30.0
PASO_ARBOL = 3  # m entre alturas de las manchas: menos manchas, la misma sombra a 1.5 m
CRIBA = 4  # píxeles de 4 m: un pedazo de copa más chico toma la altura de su vecino
VE_MIN = 10  # % de la gente de un lugar que CHMv2 debe ver para que valga calcular la copa
TAPADA_MAX = 10  # % de la manzana que CHMv2 puede no haber visto sin que se quede sin dato
CERCA = 60  # m alrededor de las manzanas: la calle y el otro lado de la calle


def _quadkeys(caja: tuple, z: int = 10) -> list[str]:
    o, s, e, n = caja

    def tesela(lat, lon):
        k = 2 ** z
        x = int((lon + 180) / 360 * k)
        y = int((1 - math.log(math.tan(math.radians(lat)) + 1 / math.cos(math.radians(lat))) / math.pi) / 2 * k)
        return x, y

    x0, y0 = tesela(n, o)
    x1, y1 = tesela(s, e)
    claves = []
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            claves.append("".join(str(((x >> (i - 1)) & 1) + 2 * ((y >> (i - 1)) & 1)) for i in range(z, 0, -1)))
    return claves


def _rejilla(c: dict, margen: float, res: float):
    """La caja de la ciudad en su UTM, alineada a `res`, con `margen` metros."""
    from pyproj import Transformer
    from rasterio.transform import from_origin

    t = Transformer.from_crs(4326, c["epsg"], always_xy=True)
    o, s, e, n = c["caja"]
    xs, ys = t.transform([o, e, o, e], [s, s, n, n])
    x0, y0 = math.floor((min(xs) - margen) / res) * res, math.floor((min(ys) - margen) / res) * res
    x1, y1 = math.ceil((max(xs) + margen) / res) * res, math.ceil((max(ys) + margen) / res) * res
    return from_origin(x0, y1, res, res), round((x1 - x0) / res), round((y1 - y0) / res)


# ------------------------------------------------------------------ copa

def _ve_copa(carpeta: Path) -> bool:
    """Si CHMv2 ve a suficiente gente del lugar; sin `previa` (las 23 de antes), sí."""
    ruta = carpeta / "fuentes.json"
    return not ruta.exists() or json.loads(ruta.read_text())["chmv2_pct"] >= VE_MIN


def paso_copa(c: dict, carpeta: Path) -> None:
    import rasterio
    from rasterio.enums import Resampling
    from rasterio.transform import from_origin
    from rasterio.vrt import WarpedVRT
    from rasterio.windows import Window

    tr, ancho, alto = _rejilla(c, 500, ed.RES)
    salida = carpeta / "copa.tif"
    parcial = salida.with_suffix(".parcial")
    perfil = {"driver": "GTiff", "height": alto, "width": ancho, "count": 1, "dtype": "uint16", "crs": f"EPSG:{c['epsg']}",
              "transform": tr, "compress": "deflate", "tiled": True, "nodata": None}
    fuentes = []
    for k in _quadkeys(c["caja"]) if _ve_copa(carpeta) else []:
        try:
            fuentes.append(rasterio.open("/vsicurl/" + META.format(k)))
        except rasterio.errors.RasterioIOError:
            print(f"  sin mosaico {k} (mar)", flush=True)  # Meta no publica mosaicos de puro mar
    # Franjas de 1 km con el ancho entero: los mosaicos de Meta vienen en tiras del ancho del
    # mosaico, sin reducciones, y leerlos por cuadros bajaría las mismas tiras muchas veces.
    bloque = 256
    t0 = time.time()
    with rasterio.open(parcial, "w", **perfil) as w:
        for fy in range(0, alto, bloque):
            h4 = min(bloque, alto - fy)
            win = Window(0, fy, ancho, h4)
            x0, y1 = tr * (0, fy)
            fino = from_origin(x0, y1, 1.0, 1.0)
            uno = np.zeros((h4 * 4, ancho * 4), dtype="uint8")
            for f in fuentes:
                with WarpedVRT(f, crs=f"EPSG:{c['epsg']}", transform=fino, width=ancho * 4, height=h4 * 4,
                               resampling=Resampling.nearest, nodata=0) as v:
                    np.maximum(uno, v.read(1), out=uno)
            bloques = uno.reshape(h4, 4, ancho, 4).swapaxes(1, 2).reshape(h4, ancho, 16)
            es = bloques >= COPA_MIN
            n = es.sum(axis=2)
            media = (bloques * es).sum(axis=2, dtype="uint32") / np.maximum(n, 1)
            w.write(np.where(n >= 8, np.round(media * 10), 0).astype("uint16"), 1, window=win)
            print(f"  franja {fy // bloque + 1}/{math.ceil(alto / bloque)}: {time.time() - t0:.0f} s", flush=True)
    for f in fuentes:
        f.close()
    parcial.rename(salida)
    print(f"{c['ciudad']}: copa en {salida} ({ancho} x {alto}), {time.time() - t0:.0f} s")


# ------------------------------------------------------------------ relieve

def paso_relieve(c: dict, carpeta: Path) -> None:
    import rasterio
    from rasterio.enums import Resampling
    from rasterio.vrt import WarpedVRT
    from scipy import ndimage

    tr, ancho, alto = _rejilla(c, LEJOS + 1000, RES_REL)
    o, s, e, n = c["caja"]
    dem = np.full((alto, ancho), np.nan, dtype="float32")
    for lat in range(math.floor(s - 0.15), math.floor(n + 0.15) + 1):
        for lon in range(math.floor(o - 0.15), math.floor(e + 0.15) + 1):
            u = COPERNICUS.format(lat=f"{'N' if lat >= 0 else 'S'}{abs(lat):02d}",
                                  lon=f"{'E' if lon >= 0 else 'W'}{abs(lon):03d}")
            try:
                f = rasterio.open("/vsicurl/" + u)
            except rasterio.errors.RasterioIOError:
                continue  # mar: Copernicus no publica la tesela
            with f, WarpedVRT(f, crs=f"EPSG:{c['epsg']}", transform=tr, width=ancho, height=alto,
                              resampling=Resampling.bilinear, nodata=np.nan) as v:
                a = v.read(1)
            dem = np.where(np.isnan(dem), a, dem)
    dem = np.nan_to_num(dem, nan=0.0)  # el mar, al nivel del mar
    dem = ndimage.gaussian_filter(ndimage.grey_opening(dem, size=5), 1).astype("float32")
    perfil = {"driver": "GTiff", "height": alto, "width": ancho, "count": 1, "dtype": "float32", "crs": f"EPSG:{c['epsg']}",
              "transform": tr, "compress": "deflate", "tiled": True}
    with rasterio.open(carpeta / "relieve.tif", "w", **perfil) as w:
        w.write(dem, 1)
    print(f"{c['ciudad']}: relieve {ancho} x {alto} a 30 m, de {dem.min():.0f} a {dem.max():.0f} m")


# ------------------------------------------------------------------ sombra

def _cerros(dem: np.ndarray, sol: pd.DataFrame) -> list[np.ndarray]:
    """Por hora, los píxeles de 30 m a la sombra del relieve hasta LEJOS."""
    return [ed._sombra(dem, s.azimuth, s.apparent_elevation, int(LEJOS / RES_REL), RES_REL)
            for _, s in sol.iterrows()]


def _a_ventana(arr: np.ndarray, tr_origen, tr_dest, forma: tuple, crs: str, metodo) -> np.ndarray:
    from rasterio.warp import reproject

    dest = np.zeros(forma, dtype=arr.dtype)
    reproject(arr, dest, src_transform=tr_origen, dst_transform=tr_dest, src_crs=crs, dst_crs=crs,
              resampling=metodo)
    return dest


def paso_sombra(c: dict, carpeta: Path) -> None:
    import rasterio
    from rasterio import features
    from rasterio.enums import Resampling
    from scipy import ndimage
    from shapely.geometry import box

    mz = gpd.read_file(carpeta / "manzanas.gpkg").to_crs(c["epsg"])
    indice, n = mz.sindex, len(mz)
    sol = ed._sol(c)
    locales = ed._locales(carpeta)
    copa_r = rasterio.open(carpeta / "copa.tif")
    with rasterio.open(carpeta / "relieve.tif") as r:
        dem, tr_dem = r.read(1), r.transform
    crs = f"EPSG:{c['epsg']}"
    lejos = [m.astype("uint8") for m in _cerros(dem, sol)]
    nh = len(ed.HORAS)
    banq, bajo_copa = np.zeros(n + 1), np.zeros(n + 1)
    somb = {k: np.zeros((nh, n + 1)) for k in ("edificios", "arboles", "relieve", "total")}
    x0, y0, x1, y1 = mz.total_bounds
    x0, y0 = np.floor(x0 / ed.RES) * ed.RES - ed.RES, np.floor(y0 / ed.RES) * ed.RES - ed.RES
    lado, m = ed.VENTANA * ed.RES, ed.MARGEN * ed.RES
    c_ = (slice(ed.MARGEN, ed.MARGEN + ed.VENTANA), slice(ed.MARGEN, ed.MARGEN + ed.VENTANA))
    t0, k = time.time(), 0
    for wy in np.arange(y0, y1, lado):
        for wx in np.arange(x0, x1, lado):
            caja = (wx - m, wy - m, wx + lado + m, wy + lado + m)
            cuales = np.sort(indice.query(box(*caja)))
            if len(cuales) == 0:
                continue
            h, tr = ed._altura(locales, caja)
            ventana = rasterio.windows.from_bounds(*caja, transform=copa_r.transform)
            copa = copa_r.read(1, window=ventana, out_shape=h.shape, boundless=True, fill_value=0).astype("float32") / 10
            suelo = _a_ventana(dem, tr_dem, tr, h.shape, crs, Resampling.bilinear)
            ids = features.rasterize(((mz.geometry.iloc[i], i + 1) for i in cuales), out_shape=h.shape,
                                     transform=tr, fill=0, dtype="int32")
            dist, (ii, jj) = ndimage.distance_transform_edt(ids == 0, return_indices=True)
            fr = np.where((ids == 0) & (dist <= ed.FRANJA), ids[ii, jj], 0)[c_]
            en = fr > 0
            banq += np.bincount(fr[en], minlength=n + 1)
            bajo = (copa > 0)[c_]
            bajo_copa += np.bincount(fr[en], weights=bajo[en], minlength=n + 1)
            alto_ = np.maximum(h, copa)
            for j, (_, s) in enumerate(sol.iterrows()):
                az, el = s.azimuth, s.apparent_elevation
                lj = _a_ventana(lejos[j], tr_dem, tr, h.shape, crs, Resampling.nearest)[c_] > 0
                capas = {
                    "edificios": ed._sombra(h, az, el, ed.MARGEN)[c_],
                    "arboles": ed._sombra(copa, az, el, ed.MARGEN)[c_] | bajo,
                    "relieve": ed._sombra(suelo, az, el, ed.MARGEN)[c_] | lj,
                    "total": ed._sombra(suelo + alto_, az, el, ed.MARGEN)[c_] | bajo | lj,
                }
                for clave, sm in capas.items():
                    somb[clave][j] += np.bincount(fr[en], weights=sm[en], minlength=n + 1)
            k += 1
            print(f"  ventana {k}: {time.time() - t0:.0f} s", flush=True)
    for r in locales:
        r.close()
    copa_r.close()
    with np.errstate(invalid="ignore", divide="ignore"):
        t = pd.DataFrame({"cvegeo": mz.cvegeo, "metropoli": c["clave_metropoli"], "px_banqueta": banq[1:].astype(int),
                          "copa_pct": np.where(banq[1:] > 0, 100 * bajo_copa[1:] / banq[1:], np.nan)})
        for clave, arr in somb.items():
            for j, (mes, hh) in enumerate(ed.HORAS):
                col = f"sombra_{clave}_{'jun' if mes == '06' else 'dic'}_{hh:02d}"
                t[col] = np.where(banq[1:] > 0, 100 * arr[j][1:] / banq[1:], np.nan)
    t.round(1).to_csv(carpeta / "sombra_total_manzanas.csv", index=False)
    print(f"{c['ciudad']}: {n:,} manzanas en {time.time() - t0:.0f} s")
    print(t.drop(columns=["px_banqueta"]).describe(percentiles=[.1, .5, .9]).round(1).T.to_string())


# ------------------------------------------------------------------ sin dato

def _sin_dato(ruta: Path, cuales: dict[str, set]) -> None:
    """Vacía, en las manzanas de cada conjunto, las columnas que empiezan con su clave."""
    t = pd.read_csv(ruta, dtype={"cvegeo": str, "metropoli": str})
    for prefijo, claves in cuales.items():
        t.loc[t.cvegeo.isin(claves), [k for k in t.columns if k.startswith(prefijo)]] = np.nan
    parcial = ruta.with_suffix(".parcial")
    t.to_csv(parcial, index=False)
    parcial.rename(ruta)


def paso_previa(c: dict, carpeta: Path) -> None:
    """Qué parte de cada manzana tapó CHMv2 y cuáles no tienen mosaico de edificios. Los mosaicos de
    CHMv2 traen una máscara (en Campeche tapa el 70 % de las manzanas) que `paso_copa` lee como 0, o
    sea "sin árboles"; donde no hay mosaico, igual. Una localidad alejada de la ciudad también puede
    quedar sin mosaico de Google, y salía sin edificios. De CHMv2 solo se lee la máscara."""
    import rasterio
    from affine import Affine
    from rasterio import features
    from rasterio.enums import Resampling
    from rasterio.windows import Window, from_bounds
    from shapely.geometry import box

    mz = gpd.read_file(carpeta / "manzanas.gpkg")
    puntos = mz.to_crs(c["epsg"]).geometry.representative_point()
    tr, ancho, alto = _rejilla(c, 500, ed.RES)
    (x0, y1), (x1, y0) = tr * (0, 0), tr * (ancho, alto)
    fuera = ~(puntos.x.between(x0, x1) & puntos.y.between(y0, y1)).to_numpy()
    # La franja de banqueta; en EPSG:3857 los metros crecen con la latitud.
    g = mz.to_crs(3857).geometry.buffer(ed.FRANJA * ed.RES / math.cos(math.radians(c["caja"][1])))
    n = len(mz)
    visto, tapado = np.zeros(n + 1), np.zeros(n + 1)
    for k in _quadkeys(c["caja"]):
        try:
            f = rasterio.open("/vsicurl/" + META.format(k))
        except rasterio.errors.RasterioIOError:
            continue  # sin mosaico no hay dato: esas manzanas se quedan sin píxeles vistos
        with f:
            cuales = np.sort(g.sindex.query(box(*f.bounds)))
            if len(cuales) == 0:
                continue
            # Solo lo del mosaico que toca al lugar. A 9.5 m alcanza: los huecos son manchas de cientos
            # de metros.
            o, s, e, n_ = g.iloc[cuales].total_bounds
            w = from_bounds(max(o, f.bounds.left), max(s, f.bounds.bottom), min(e, f.bounds.right),
                            min(n_, f.bounds.top), f.transform)
            col, fila = int(w.col_off), int(w.row_off)
            forma = (min(f.height - fila, math.ceil(w.height) + 8) // 8, min(f.width - col, math.ceil(w.width) + 8) // 8)
            hueco = f.read_masks(1, window=Window(col, fila, forma[1] * 8, forma[0] * 8), out_shape=forma,
                                 resampling=Resampling.nearest) == 0
            t = f.transform * Affine.translation(col, fila) * Affine.scale(8, 8)
            ids = features.rasterize(((g.iloc[i], i + 1) for i in cuales), out_shape=forma, transform=t, fill=0,
                                     dtype="int32", all_touched=True).ravel()
            visto += np.bincount(ids, minlength=n + 1)
            tapado += np.bincount(ids, weights=hueco.ravel(), minlength=n + 1)
    pct = np.where(visto[1:] > 0, 100 * tapado[1:] / np.maximum(visto[1:], 1), 100.0)
    pct[fuera] = 100
    sin_edificios = np.ones(n, dtype=bool)
    for m in ed.mosaicos_de(c, carpeta.parent):
        p, b = puntos if m["epsg"] == c["epsg"] else puntos.to_crs(m["epsg"]), m["caja"]
        sin_edificios &= ~(p.x.between(b[0], b[2]) & p.y.between(b[1], b[3])).to_numpy()
    pd.DataFrame({"cvegeo": mz.cvegeo, "tapada_pct": pct.round(1), "sin_edificios": sin_edificios.astype(int)}
                 ).to_csv(carpeta / "mascara.csv", index=False)
    gente = mz["gente"].to_numpy() if "gente" in mz else np.ones(n)
    if not gente.sum():  # sin gente publicada: por manzanas
        gente = np.ones(n)

    def parte(ve: np.ndarray) -> float:
        return round(100 * float(gente[ve].sum() / gente.sum()), 1)

    fuentes = {"manzanas": n, "gente": round(float(gente.sum())), "chmv2_pct": parte(pct <= TAPADA_MAX),
               "edificios_pct": parte(~sin_edificios)}
    (carpeta / "fuentes.json").write_text(json.dumps(fuentes))
    print(f"{c['ciudad']}: CHMv2 ve al {fuentes['chmv2_pct']} % de la gente; Open Buildings, al "
          f"{fuentes['edificios_pct']} %")


def paso_mascara(c: dict, carpeta: Path) -> None:
    """Deja sin dato, en los dos CSV de sombra, lo que la `previa` dice que no se vio. Se puede repetir."""
    if not (carpeta / "mascara.csv").exists():
        paso_previa(c, carpeta)
    m = pd.read_csv(carpeta / "mascara.csv", dtype={"cvegeo": str})
    n, copa, edif = len(m), set(m.cvegeo[m.tapada_pct > TAPADA_MAX]), set(m.cvegeo[m.sin_edificios == 1])
    _sin_dato(carpeta / "sombra_manzanas.csv", {"edificio_pct": edif, "altura_": edif, "sombra_": edif})
    _sin_dato(carpeta / "sombra_total_manzanas.csv",
              {"copa_pct": copa, "sombra_arboles_": copa, "sombra_edificios_": edif, "sombra_total_": copa | edif})
    print(f"{c['ciudad']}: de {n:,} manzanas, {len(copa):,} sin dato de copa ({100 * len(copa) / n:.1f} %) y "
          f"{len(edif):,} sin dato de edificios")


# ------------------------------------------------------------------ árboles en 3D

def paso_arboles(c: dict, carpeta: Path) -> None:
    import rasterio
    import shapely
    from affine import Affine
    from pyproj import Transformer
    from rasterio import features
    from rasterio.windows import Window
    from rasterio.windows import transform as transformada
    from scipy import ndimage
    from shapely.geometry import box, mapping, shape

    a_grados = Transformer.from_crs(c["epsg"], 4326, always_xy=True)
    mz = gpd.read_file(carpeta / "manzanas.gpkg").to_crs(c["epsg"])
    indice = mz.sindex
    locales = ed._locales(carpeta)
    salida = carpeta / "arboles.geojsonl"
    parcial = salida.with_suffix(".parcial")
    total, t0 = 0, time.time()
    with rasterio.open(carpeta / "copa.tif") as r, parcial.open("w") as f:
        # Por cuadros de 8 km: una copa partida por el borde da dos manchas juntas, la misma sombra.
        for fy in range(0, r.height, ed.VENTANA):
            for fx in range(0, r.width, ed.VENTANA):
                win = Window(fx, fy, min(ed.VENTANA, r.width - fx), min(ed.VENTANA, r.height - fy))
                copa = r.read(1, window=win).astype("float32") / 10
                if not (copa > 0).any():
                    continue
                tr = transformada(win, r.transform)
                x0, y1 = tr * (0, 0)
                x1, y0 = tr * (win.width, win.height)
                cuales = indice.query(box(x0 - CERCA, y0 - CERCA, x1 + CERCA, y1 + CERCA))
                if len(cuales) == 0:
                    continue
                # Con margen: una manzana de la ventana vecina también cuenta.
                k = int(CERCA / ed.RES)
                manz = features.rasterize(mz.geometry.iloc[cuales], out_shape=(copa.shape[0] + 2 * k, copa.shape[1] + 2 * k),
                                          transform=tr * Affine.translation(-k, -k), fill=0, default_value=1,
                                          dtype="uint8")
                cerca = (ndimage.distance_transform_edt(manz == 0) <= k)[k:-k, k:-k]
                edif = np.zeros_like(copa)
                e_, _ = ed._altura(locales, (x0, y0, x1, y1))
                alto, ancho = min(e_.shape[0], copa.shape[0]), min(e_.shape[1], copa.shape[1])
                edif[:alto, :ancho] = e_[:alto, :ancho]
                q = np.where((copa > 0) & (edif == 0) & cerca,
                             np.maximum(np.round(copa / PASO_ARBOL), 1) * PASO_ARBOL, 0).astype("uint8")
                q = features.sieve(q, CRIBA, connectivity=4, mask=q > 0)
                for geom, a in features.shapes(q, mask=q > 0, transform=tr, connectivity=4):
                    g = shapely.simplify(shape(geom), 2.0, preserve_topology=True)
                    if g.is_empty:
                        continue
                    g = shapely.transform(g, lambda xy: np.column_stack(a_grados.transform(xy[:, 0], xy[:, 1])))
                    g = shapely.set_precision(g, 1e-6)
                    f.write(json.dumps({"type": "Feature", "properties": {"a": int(a)},
                                        "geometry": mapping(g)}, separators=(",", ":")) + "\n")
                    total += 1
                print(f"  cuadro {fy // ed.VENTANA},{fx // ed.VENTANA}: {total:,} manchas, {time.time() - t0:.0f} s", flush=True)
    for r_ in locales:
        r_.close()
    parcial.rename(salida)
    print(f"{c['ciudad']}: {total:,} manchas de copa en {salida} ({salida.stat().st_size / 1e6:.0f} MB), "
          f"{time.time() - t0:.0f} s")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ciudades", type=Path, required=True)
    ap.add_argument("--salida", type=Path, required=True)
    ap.add_argument("--paso", required=True, choices=["previa", "copa", "relieve", "sombra", "mascara", "arboles"])
    ap.add_argument("ciudad", nargs="+")
    a = ap.parse_args()
    for nombre in a.ciudad:
        c = ed._ciudad(a.ciudades, nombre)
        globals()[f"paso_{a.paso}"](c, a.salida / nombre)


if __name__ == "__main__":
    main()
