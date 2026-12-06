# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "rasterio", "scipy", "pandas", "numpy", "httpx", "duckdb>=1.1"]
# ///
"""Estudio de caminabilidad por manzana en la ZMG (sesión 35). No construye nada en Mapo:
mide con datos reales qué componente llega a manzana, cuál solo a AGEB y cuál no llega.

    uv run --script scripts/caminabilidad/estudio.py --base BASE --ciudades CIUDADES --paso PASO

BASE es la carpeta de trabajo (bajadas y salidas). CIUDADES es la salida de
`scripts/ambiental/ciudades.sh` (de ahí salen los AGEB, el dosel y la temperatura de la ZMG).

Pasos, en orden:
- `manzanas`: polígonos del Marco Geoestadístico con su gente, de la API de INEGI, para los
  siete municipios de la ZMG de `ciudad.json` (lo mismo que carga `mapo_core/manzanas.py`).
- `ceu`: Características del Entorno Urbano 2020 por frente (microdatos de INEGI), resumidas
  por manzana: de los frentes que son calle, qué parte tiene banqueta, rampa, árboles...
- `raster`: dosel (10 m) en la franja de 15 m alrededor de cada manzana y temperatura de
  superficie (30 m) dentro de ella; contra los árboles que vio el censo en la banqueta.
- `red`: intersecciones por km² y calles sin salida, de la red a pie de OSM, por AGEB.
- `mezcla`: negocios de DENUE por manzana y su mezcla por sector, por AGEB.
"""
from __future__ import annotations

import argparse
import io
import json
import zipfile
from pathlib import Path

import geopandas as gpd
import httpx
import numpy as np
import pandas as pd

API_MZA = "https://gaia.inegi.org.mx/wscatgeo/v2/geo/mza/{ent}/{mun}"
CEU_ZIP = "https://www.inegi.org.mx/contenidos/programas/ccpv/2020/microdatos/ceu/Censo2020_CEU_{abr}_csv.zip"
DENUE_ZIP = "https://www.inegi.org.mx/contenidos/masiva/denue/denue_{ent}_csv.zip"
# Lo que se observa por frente: 1 sí, 3 no, 8 no aplica (es rasgo), 9 no especificado.
SI_NO = ["BANQUETA", "GUARNICION", "RAMPAS", "PASOPEAT", "SEMAFOROPEAT", "ALUMPUB", "ARBOLES",
         "RESTRICPEAT", "PUESTOSEMI", "PUESTOAMBU", "TRANSCOL", "PARADATRANS", "CICLOVIA"]
UA = {"User-Agent": "Mozilla/5.0 (estudio de datos abiertos)"}


def ciudad(ciudades: Path) -> dict:
    return json.loads((ciudades / "zmg" / "ciudad.json").read_text())


def paso_manzanas(base: Path, ciudades: Path) -> None:
    c = ciudad(ciudades)
    partes = []
    with httpx.Client(timeout=300, headers=UA) as cli:
        for clave in c["municipios"]:
            r = cli.get(API_MZA.format(ent=clave[:2], mun=clave[2:]))
            r.raise_for_status()
            g = gpd.GeoDataFrame.from_features(r.json()["features"], crs=4326)
            print(clave, len(g))
            partes.append(g[["cvegeo", "pob_total", "total_viviendas_habitadas", "geometry"]])
    g = pd.concat(partes, ignore_index=True).drop_duplicates("cvegeo")
    g = g.rename(columns={"pob_total": "pob", "total_viviendas_habitadas": "viv"})
    for col in ("pob", "viv"):
        g[col] = pd.to_numeric(g[col], errors="coerce")
    g.to_file(base / "manzanas_zmg.gpkg")
    print(f"{len(g)} manzanas, {g['pob'].sum():,.0f} personas (sin las reservadas)")


def paso_ceu(base: Path, ciudades: Path) -> None:
    ruta = base / "ceu" / "jal.zip"
    if not ruta.exists():
        ruta.parent.mkdir(parents=True, exist_ok=True)
        ruta.write_bytes(httpx.get(CEU_ZIP.format(abr="jal"), headers=UA, timeout=300).content)
    with zipfile.ZipFile(ruta) as z:
        nombre = next(n for n in z.namelist() if "VIALIDAD" in n)
        f = pd.read_csv(z.open(nombre), dtype=str, encoding="latin-1")
    munis = {m[2:] for m in ciudad(ciudades)["municipios"]}
    f = f[f["MUN"].isin(munis)].copy()
    f["cvegeo"] = f["ENT"] + f["MUN"] + f["LOC"] + f["AGEB"] + f["MZA"]
    calle = f[f["ESVIALIDAD"] == "1"]
    print(f"frentes en la ZMG: {len(f):,}; son calle: {len(calle):,}; manzanas: {f['cvegeo'].nunique():,}")
    filas = {"frentes_calle": calle.groupby("cvegeo").size()}
    no_esp = {}
    for v in SI_NO:
        x = calle[v]
        no_esp[v] = round(100 * (x == "9").mean(), 2)
        validos = x.isin(["1", "3"])
        filas[f"{v.lower()}_pct"] = (100 * (x == "1")[validos].groupby(calle["cvegeo"][validos]).mean()).round(1)
    filas["pavimento_pct"] = (100 * calle["RECUCALLE"].isin(["1", "2"]).groupby(calle["cvegeo"]).mean()).round(1)
    m = pd.DataFrame(filas).reset_index(names="cvegeo")
    m.to_csv(base / "ceu_manzanas_zmg.csv", index=False)
    print("no especificado por variable (% de frentes de calle):", no_esp)
    print("frentes de calle con el elemento (%):")
    for v in SI_NO + ["PAVIMENTO"]:
        col = f"{v.lower()}_pct"
        print(f"  {v:13s} manzanas con dato {m[col].notna().sum():>7,}  mediana {m[col].median():5.1f}  "
              f"todas {100 * (m[col] == 100).mean():5.1f} %  ninguna {100 * (m[col] == 0).mean():5.1f} %")
    mz = gpd.read_file(base / "manzanas_zmg.gpkg", ignore_geometry=True)
    una = mz.merge(m, on="cvegeo", how="left", indicator=True)
    con = una["_merge"] == "both"
    print(f"manzanas del marco 2025 con entorno urbano: {con.sum():,} de {len(mz):,} ({100 * con.mean():.1f} %); "
          f"gente cubierta {100 * una.loc[con, 'pob'].sum() / una['pob'].sum():.1f} %")
    print(f"claves del entorno sin manzana en el marco 2025: {len(set(m['cvegeo']) - set(mz['cvegeo'])):,}")


def _ids(mz: gpd.GeoDataFrame, ref) -> np.ndarray:
    from rasterio import features
    return features.rasterize(((g, i + 1) for i, g in enumerate(mz.geometry)), out_shape=(ref.height, ref.width),
                              transform=ref.transform, fill=0, dtype="int32")


def _media_por_id(ids: np.ndarray, val: np.ndarray, n: int) -> tuple[np.ndarray, np.ndarray]:
    ok = (ids > 0) & np.isfinite(val)
    cuenta = np.bincount(ids[ok], minlength=n + 1)
    suma = np.bincount(ids[ok], weights=val[ok], minlength=n + 1)
    with np.errstate(invalid="ignore", divide="ignore"):
        return (suma / cuenta)[1:], cuenta[1:]


def paso_raster(base: Path, ciudades: Path) -> None:
    import rasterio
    from scipy import ndimage

    zmg = ciudades / "zmg"
    mz = gpd.read_file(base / "manzanas_zmg.gpkg")
    ceu = pd.read_csv(base / "ceu_manzanas_zmg.csv", dtype={"cvegeo": str})
    salida = pd.DataFrame({"cvegeo": mz["cvegeo"]})
    with rasterio.open(zmg / "dosel_cobertura_10m.tif") as r:
        mzp = mz.to_crs(r.crs)
        dosel = r.read(1, masked=True).filled(np.nan).astype("float32")
        ids = _ids(mzp, r)
    # Franja de 15 m (banqueta y media calle): cada píxel fuera de manzana va a la más cercana.
    dist, (ii, jj) = ndimage.distance_transform_edt(ids == 0, return_indices=True)
    franja = np.where((ids == 0) & (dist <= 1.5), ids[ii, jj], 0)
    salida["dosel_franja_pct"], salida["px_franja"] = _media_por_id(franja, dosel, len(mz))
    salida["dosel_dentro_pct"], _ = _media_por_id(ids, dosel, len(mz))
    del dosel, ids, franja, dist, ii, jj
    with rasterio.open(zmg / "temperatura_superficie_secas_2025_C.tif") as r:
        lst = r.read(1, masked=True).filled(np.nan).astype("float32")
        ids = _ids(mz.to_crs(r.crs), r)
    salida["lst_c"], salida["px_lst"] = _media_por_id(ids, lst, len(mz))
    salida.to_csv(base / "raster_manzanas_zmg.csv", index=False)

    print(f"manzanas sin ningún píxel de 30 m de temperatura: {(salida['px_lst'] == 0).sum():,} de {len(mz):,}; "
          f"mediana de píxeles por manzana {salida['px_lst'].median():.0f}")
    t = salida.merge(ceu, on="cvegeo")
    t = t[t["frentes_calle"] >= 3]
    print(f"manzanas con 3 frentes de calle o más y ambos datos: {len(t):,}")
    print("Spearman de los árboles que vio el censo contra el dosel de la franja:",
          round(t["arboles_pct"].corr(t["dosel_franja_pct"], method="spearman"), 3))
    for corte in (0, 50, 100):
        d = t.loc[t["arboles_pct"] == corte, "dosel_franja_pct"] if corte != 50 else \
            t.loc[t["arboles_pct"].between(1, 99), "dosel_franja_pct"]
        print(f"  árboles {corte if corte != 50 else 'algunos'}: dosel de la franja mediana {d.median():.1f} %  (n={len(d):,})")
    print("Spearman temperatura contra dosel de la franja:",
          round(t["lst_c"].corr(t["dosel_franja_pct"], method="spearman"), 3),
          "; contra banqueta:", round(t["lst_c"].corr(t["banqueta_pct"], method="spearman"), 3))


def paso_red(base: Path, ciudades: Path) -> None:
    import duckdb

    c = ciudad(ciudades)
    x0, y0, x1, y1 = c["caja"]
    pbf = base / "pie.osm.pbf"
    con = duckdb.connect()
    con.execute("INSTALL spatial; LOAD spatial; SET memory_limit='2GB'")
    con.execute(f"""
        CREATE TABLE vias AS SELECT id, refs, tags['highway'] AS tipo FROM ST_ReadOSM('{pbf}')
        WHERE kind = 'way' AND tags['highway'] IS NOT NULL
          AND tags['highway'] NOT IN ('motorway', 'motorway_link', 'construction', 'proposed', 'raceway', 'bus_stop')
          AND coalesce(tags['area'], 'no') <> 'yes'""")
    con.execute(f"""
        CREATE TABLE puntos AS SELECT id, lon, lat FROM ST_ReadOSM('{pbf}') WHERE kind = 'node'
        AND lon BETWEEN {x0} AND {x1} AND lat BETWEEN {y0} AND {y1}""")
    ag = gpd.read_file(ciudades / "zmg" / "agebs_zmg.gpkg").to_crs(c["epsg"])
    clave = next(k for k in ("cvegeo", "CVEGEO", "clave") if k in ag.columns)
    ag["km2"] = ag.area / 1e6
    r = ag[[clave, "km2"]].copy()
    # Dos redes: todo lo que se camina (con andadores, servicio y senderos) y solo calles.
    # Grado de cada nodo: un nodo interior de una vía cuenta 2, una punta 1.
    redes = {"pie": "TRUE", "calles": "tipo NOT IN ('service', 'footway', 'path', 'steps', 'track', "
             "'cycleway', 'corridor', 'busway', 'bridleway')"}
    for nombre, filtro in redes.items():
        n = con.execute(f"""
            WITH g AS (
              SELECT ref, sum(CASE WHEN pos = 1 OR pos = n THEN 1 ELSE 2 END) AS grado
              FROM (SELECT unnest(refs) AS ref, generate_subscripts(refs, 1) AS pos, len(refs) AS n
                    FROM vias WHERE {filtro})
              GROUP BY ref)
            SELECT g.grado, p.lon, p.lat FROM g JOIN puntos p ON p.id = g.ref WHERE g.grado <> 2""").df()
        pts = gpd.GeoDataFrame(n, geometry=gpd.points_from_xy(n.lon, n.lat), crs=4326).to_crs(c["epsg"])
        j = gpd.sjoin(pts, ag[[clave, "geometry"]], predicate="within")
        cuenta = j.assign(inter=j.grado >= 3, punta=j.grado == 1).groupby(clave)[["inter", "punta"]].sum()
        cuenta = cuenta.reindex(r[clave]).fillna(0).to_numpy()
        # Una avenida de dos cuerpos o una glorieta dan varios nodos por cruce: se juntan los
        # que quedan a 12 m o menos (como consolidate_intersections de OSMnx).
        cruces = gpd.GeoSeries(pts[pts.grado >= 3].buffer(6).union_all(), crs=c["epsg"]).explode()
        cj = gpd.sjoin(gpd.GeoDataFrame(geometry=cruces.centroid), ag[[clave, "geometry"]], predicate="within")
        r[f"cruces_km2_{nombre}"] = cj.groupby(clave).size().reindex(r[clave]).fillna(0).to_numpy() / r.km2.to_numpy()
        r[f"inter_km2_{nombre}"] = cuenta[:, 0] / r.km2.to_numpy()
        with np.errstate(invalid="ignore", divide="ignore"):
            r[f"puntas_pct_{nombre}"] = 100 * cuenta[:, 1] / (cuenta[:, 0] + cuenta[:, 1])
        print(f"{nombre}: nodos con grado distinto de 2 en la caja: {len(pts):,}")
    mz = gpd.read_file(base / "manzanas_zmg.gpkg").to_crs(c["epsg"])
    mz["ageb"] = mz.cvegeo.str[:13]
    mz["perim"] = mz.length
    r = r.merge(mz.groupby("ageb")["perim"].median().rename("perimetro_manzana_m"),
                left_on=clave, right_index=True, how="left")
    r.to_csv(base / "red_agebs_zmg.csv", index=False)
    print(r.drop(columns=[clave]).describe(percentiles=[.1, .5, .9]).round(1).to_string())


def paso_mezcla(base: Path, ciudades: Path) -> None:
    c = ciudad(ciudades)
    ruta = base / "denue_14.zip"
    if not ruta.exists():
        ruta.write_bytes(httpx.get(DENUE_ZIP.format(ent="14"), headers=UA, timeout=600).content)
    with zipfile.ZipFile(ruta) as z:
        nombre = next(n for n in z.namelist() if n.endswith(".csv") and "conjunto_de_datos" in n)
        d = pd.read_csv(io.TextIOWrapper(z.open(nombre), encoding="latin-1"), dtype=str,
                        usecols=lambda k: k.lower() in {"codigo_act", "cve_mun", "latitud", "longitud"})
    d.columns = d.columns.str.lower()
    d = d[("14" + d.cve_mun).isin(c["municipios"])]
    pts = gpd.GeoDataFrame(d, geometry=gpd.points_from_xy(d.longitud.astype(float), d.latitud.astype(float)),
                           crs=4326).to_crs(c["epsg"])
    mz = gpd.read_file(base / "manzanas_zmg.gpkg").to_crs(c["epsg"])
    # El punto de DENUE suele caer en la banqueta o la calle: se asigna a la manzana más cercana
    # a 30 m o menos.
    j = gpd.sjoin_nearest(pts, mz[["cvegeo", "geometry"]], max_distance=30, distance_col="dist_m")
    j = j[~j.index.duplicated()]
    print(f"negocios en la ZMG: {len(pts):,}; a 30 m o menos de una manzana: {len(j):,} ({100 * len(j) / len(pts):.1f} %), "
          f"dentro: {(j.dist_m == 0).sum():,}")
    con_neg = mz.cvegeo.isin(j.cvegeo)
    print(f"manzanas con algún negocio: {100 * con_neg.mean():.1f} %")
    # Mezcla por AGEB: entropía normalizada de los sectores (dos dígitos de SCIAN) de sus negocios.
    j["ageb"] = j.cvegeo.str[:13]
    j["sector"] = j.codigo_act.str[:2]
    p = j.groupby(["ageb", "sector"]).size().unstack(fill_value=0)
    q = p.div(p.sum(axis=1), axis=0)
    ent = -(q * np.log(q.where(q > 0, 1))).sum(axis=1) / np.log(p.shape[1])
    r = pd.DataFrame({"negocios": p.sum(axis=1), "mezcla": ent.round(3)})
    r.to_csv(base / "mezcla_agebs_zmg.csv")
    print(r.describe(percentiles=[.1, .5, .9]).round(2))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--base", type=Path, required=True)
    ap.add_argument("--ciudades", type=Path, required=True)
    ap.add_argument("--paso", required=True, choices=["manzanas", "ceu", "raster", "red", "mezcla"])
    a = ap.parse_args()
    a.base.mkdir(parents=True, exist_ok=True)
    globals()[f"paso_{a.paso}"](a.base, a.ciudades)


if __name__ == "__main__":
    main()
