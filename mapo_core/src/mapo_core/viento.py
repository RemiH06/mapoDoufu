"""Viento medio a 10 m por AGEB urbana, del Global Wind Atlas 4.0 (DTU, CC BY 4.0;
docs/producto/caminabilidad.md, "Viento").

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente viento

El GeoTIFF de México (`viento/MEX_wind-speed_10m.tif`, 0.0025°, unos 270 m) se baja una vez,
a mano (`scripts/crudos-ambientales.tsv`). Se lee estado por estado: el país entero no cabe
en la memoria de mapo_core. Un píxel cubre varias manzanas y el modelo no ve los edificios:
por eso va por AGEB y no por manzana.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np

from mapo_core import crudos as c
from mapo_core.db import get_pool

ARCHIVO = "viento/MEX_wind-speed_10m.tif"
COLUMNAS = ["cvegeo", "cve_ent", "cve_mun", "viento_ms", "px"]
MINIMO = 50_000  # AGEB urbanas con dato; el país tiene unas 64 mil


def por_ageb(r, agebs: list[tuple[str, object]]) -> list[list]:
    """Media de los píxeles con el centro dentro de cada AGEB o, sin ninguno, el del punto
    interior. `r` es el GeoTIFF abierto (grados); `agebs`, pares (cvegeo, geometría shapely)."""
    from rasterio import features, windows

    if not agebs:
        return []
    x0 = min(g.bounds[0] for _, g in agebs)
    y0 = min(g.bounds[1] for _, g in agebs)
    x1 = max(g.bounds[2] for _, g in agebs)
    y1 = max(g.bounds[3] for _, g in agebs)
    c0, f0 = ~r.transform @ (x0, y1)
    c1, f1 = ~r.transform @ (x1, y0)
    w = windows.Window.from_slices((int(np.floor(f0)) - 1, int(np.ceil(f1)) + 1),
                                   (int(np.floor(c0)) - 1, int(np.ceil(c1)) + 1), boundless=True)
    val = r.read(1, window=w, masked=True, boundless=True).filled(np.nan).astype("float64")
    tr = r.window_transform(w)
    ids = features.rasterize(((g, i + 1) for i, (_, g) in enumerate(agebs)), out_shape=val.shape,
                             transform=tr, fill=0, dtype="int32")
    n = len(agebs)
    ok = (ids > 0) & np.isfinite(val)
    cuenta = np.bincount(ids[ok], minlength=n + 1)[1:]
    suma = np.bincount(ids[ok], weights=val[ok], minlength=n + 1)[1:]
    filas = []
    for i, (cvegeo, g) in enumerate(agebs):
        if cuenta[i]:
            v = suma[i] / cuenta[i]
        else:
            p = g.representative_point()
            col, fila = ~tr @ (p.x, p.y)
            fi, co = int(np.floor(fila)), int(np.floor(col))
            dentro = 0 <= fi < val.shape[0] and 0 <= co < val.shape[1]
            v = val[fi, co] if dentro else np.nan
        filas.append([cvegeo, cvegeo[:2], cvegeo[2:5], None if not np.isfinite(v) else round(float(v), 2),
                      int(cuenta[i])])
    return filas


async def cargar(crudos: Path) -> dict:
    import rasterio
    from shapely import wkb

    ruta = crudos / ARCHIVO
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: bajarlo de scripts/crudos-ambientales.tsv")
    pool = await get_pool()
    filas: list[list] = []
    async with pool.connection() as conn:
        estados = [e for (e,) in await (await conn.execute("SELECT DISTINCT cve_ent FROM agebs ORDER BY 1")).fetchall()]
        with rasterio.open(ruta) as r:
            for ent in estados:
                cur = await conn.execute("SELECT cvegeo, ST_AsBinary(geom) FROM agebs WHERE cve_ent = %s", (ent,))
                agebs = [(cv, wkb.loads(bytes(g))) for cv, g in await cur.fetchall() if g is not None]
                filas += por_ageb(r, agebs)
    con_dato = sum(f[3] is not None for f in filas)
    if con_dato < MINIMO:
        raise c.CrudoFaltante(f"solo {con_dato} AGEB con viento: ¿el GeoTIFF es de México?")
    n = await c.reemplazar("fuente_viento_ageb", COLUMNAS, filas)
    return {"agebs": n, "con_dato": con_dato}
