"""Índices de extremos climáticos de INEGI por estación (docs/fuentes/inegi-climas.md), para
el papel "Clima y ambiente" de /perfil.

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente inegi_extremos

Los índices ETCCDI de unas 1,500 estaciones del SMN, cada una con su periodo de registro
(de los años treinta a 2011, según la estación): el promedio anual, la razón de cambio por
año, el cambio en todo el registro y si es significativa según la prueba t de INEGI
(`SIG_EST`: 1, con significancia; 2, sin). `P_VAL` no es un valor p: es el valor de la
prueba, que se compara con `T_CRIT`. Se cargan siete índices anuales.
"""

import io
import zipfile
from pathlib import Path

import shapefile

from mapo_core import crudos as c

ZIP = "inegi/clima/extremos_climaticos_1m.zip"
CARPETA = "conjunto_de_datos/datos estaciones/2tendencias/anuales/"
# índice -> campo del promedio en su shapefile
INDICES = {
    "su25": "SU25_P",        # días con máxima de más de 25 °C
    "tr20": "TR20P",         # noches con mínima de más de 20 °C
    "wsdi": "WSDI_P",        # días en rachas cálidas (6 o más seguidos en el 10 % más alto)
    "fdo": "FDO_P",          # días con helada (mínima bajo 0 °C)
    "cdd": "CDD_P",          # racha más larga de días secos (menos de 1 mm)
    "r20mm": "R20MM_P",      # días con más de 20 mm
    "prcptot": "PRCPTOT_P",  # lluvia del año en días con 1 mm o más
}
NO_DISPONIBLE = -99.9


def _numero(v) -> float | None:
    return None if v is None or v == NO_DISPONIBLE else float(v)


def leer(origen: Path) -> list[list]:
    filas = []
    with zipfile.ZipFile(origen) as z:
        for indice, campo in INDICES.items():
            base = CARPETA + f"tendencia_{indice}"
            lector = shapefile.Reader(shp=io.BytesIO(z.read(base + ".shp")), dbf=io.BytesIO(z.read(base + ".dbf")),
                                      encoding="utf-8")
            campos = [f[0] for f in lector.fields[1:]]
            for forma, registro in zip(lector.shapes(), lector.records(), strict=True):
                d = dict(zip(campos, registro, strict=True))
                lon, lat = forma.points[0]
                filas.append([str(d["ESTACION"]), d["NOMBRE"], d["INICIO"], d["FIN"], d.get("AÑOS"), indice,
                               _numero(d[campo]), _numero(d["TEND_L"]), _numero(d["VAR_PER"]),
                               d["SIG_EST"] == 1 if d["TEND_L"] != NO_DISPONIBLE else None,
                               c.punto_ewkb(lon, lat)])
    return filas


async def cargar(crudos: Path) -> dict:
    origen = crudos / ZIP
    if not origen.exists():
        raise c.CrudoFaltante(f"No está {origen}: bajarlo de INEGI (índices de extremos climáticos)")
    filas = leer(origen)
    n = await c.reemplazar("fuente_inegi_extremos", [
        "estacion", "nombre", "inicio", "fin", "anios", "indice", "promedio", "tendencia_anual",
        "cambio_periodo", "significativa", "geom"], filas)
    return {"filas": n, "estaciones": len({f[0] for f in filas})}
