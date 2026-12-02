"""Calidad del aire de SINAICA (INECC): estaciones y resumen diario de sus horas.

Los crudos los baja `scripts/sinaica/bajar.py` a `<crudos>/aire/sinaica/`: el catálogo
(`estaciones.json`) y las horas de cada estación y parámetro (`<id>/<param>_<inicio>.csv.gz`).
Aquí se guarda cada estación con su punto y, por día, cuántas horas trajo y su
promedio, mínimo y máximo. Son datos **crudos**, sin validar por INECC (los validados
llegan con años de atraso), y traen horas imposibles con las mismas banderas que las
buenas (ozono de 2.16e35 ppm, PM2.5 de 985 µg/m³, negativos): lo que cae fuera del rango
físico de cada parámetro (`RANGOS`) no entra al promedio y se cuenta en `horas_fuera`.
Los ceros sí entran y se cuentan en `horas_cero`. Nunca un índice: cada contaminante con
su unidad.
Ver docs/fuentes/sinaica.md.
"""

from __future__ import annotations

import csv
import datetime as dt
import gzip
import json
from pathlib import Path

from mapo_core import crudos as c

CARPETA = "aire/sinaica"
# Unidades de cada parámetro, las mismas que usa el paquete rsinaica.
UNIDADES = {
    **dict.fromkeys(("O3", "CO", "CO2", "NO2", "NO", "NOx", "NOX", "SO2", "H2S", "CH4", "HCNM", "HCT",
                     "XIL", "EB", "CN"), "ppm"),
    "PM10": "µg/m³", "PM2.5": "µg/m³", "BEN": "ppb", "TMP": "°C", "TMPI": "°C", "PB": "mmHg",
    "PP": "mm", "VV": "m/s", "RS": "W/m²", "UVA": "mW/m²", "UVB": "MED/h", "HR": "%", "HRI": "%",
    "DV": "°", "IUV": "índice UV",
}


# Rango físico o de medición de cada parámetro, en su unidad; fuera de él, la hora no
# cuenta. Los monitores de partículas (BAM) miden hasta 1,000 µg/m³ y SINAICA repite
# 985 cuando se saturan o fallan; los negativos son ruido de calibración.
RANGOS = {
    "O3": (0, 0.5), "CO": (0, 50), "NO": (0, 2), "NO2": (0, 2), "NOx": (0, 2), "NOX": (0, 2), "SO2": (0, 2),
    "PM10": (0, 985), "PM2.5": (0, 985), "TMP": (-30, 55), "TMPI": (-10, 60), "HR": (0, 100), "HRI": (0, 100),
    "VV": (0, 60), "DV": (0, 360), "PP": (0, 200), "RS": (0, 1500), "PB": (400, 800), "IUV": (0, 20),
}


def dentro(parametro: str, valor: float) -> bool:
    """El máximo de las partículas queda fuera: 985 es la marca de saturación."""
    bajo, alto = RANGOS.get(parametro, (0, float("inf")))
    return bajo <= valor < alto if parametro in ("PM10", "PM2.5") else bajo <= valor <= alto


def _carpeta(crudos: Path) -> Path:
    carpeta = crudos / CARPETA
    if not (carpeta / "estaciones.json").exists():
        raise c.CrudoFaltante(f"No hay {CARPETA}/estaciones.json: correr scripts/sinaica/bajar.py")
    return carpeta


def _fecha(texto) -> dt.date | None:
    try:
        return dt.date.fromisoformat(str(texto)[:10])
    except ValueError:
        return None


def leer_estaciones(crudos: Path) -> list[list]:
    salida = []
    for e in json.loads((_carpeta(crudos) / "estaciones.json").read_text(encoding="utf-8")):
        lon, lat = c.numero(e.get("long")), c.numero(e.get("lat"))
        fechas = e.get("fechas_datos") or [None, None]
        salida.append([
            int(e["id"]), c.texto(e.get("nombre")) or str(e["id"]), c.texto(e.get("codigo")),
            e.get("redesId"), str(e["estadoId"]).zfill(2) if e.get("estadoId") else None,
            str(e["municipioId"]).zfill(3) if e.get("municipioId") else None, c.numero(e.get("elevacion")),
            _fecha(fechas[0]), _fecha(fechas[1]), e.get("parametros") or [],
            c.punto_ewkb(lon, lat) if c.en_mexico(lon, lat) else None,
        ])
    return salida


def _archivos(carpeta: Path) -> list[Path]:
    """Los bloques de horas; un parcial solo si su bloque completo no está."""
    todos = sorted(carpeta.glob("*/*.csv.gz"))
    completos = {p for p in todos if not p.name.endswith("_parcial.csv.gz")}
    return [p for p in todos
            if p in completos or p.with_name(p.name.replace("_parcial", "")) not in completos]


def horas(archivos: list[Path]) -> dict[tuple[dt.date, int], float]:
    """Las horas de varios bloques de la misma estación y parámetro, sin repetir: cada
    bloque de dos años trae también el primer día del siguiente."""
    salida: dict[tuple[dt.date, int], float] = {}
    for archivo in archivos:
        with gzip.open(archivo, "rt", encoding="utf-8", newline="") as f:
            for r in csv.DictReader(f):
                valor, fecha = c.numero(r.get("valor")), _fecha(r.get("fecha"))
                if valor is not None and fecha is not None:
                    salida[(fecha, int(r.get("hora") or 0))] = valor
    return salida


def resumir(parametro: str, por_hora: dict[tuple[dt.date, int], float]) -> dict[dt.date, dict]:
    """Por día: horas dentro de rango con su promedio, mínimo y máximo, cuántas de ellas
    fueron cero y cuántas quedaron fuera de rango."""
    dias: dict[dt.date, dict] = {}
    for (fecha, _hora), valor in por_hora.items():
        d = dias.setdefault(fecha, {"horas": 0, "suma": 0.0, "minimo": None, "maximo": None, "cero": 0, "fuera": 0})
        if not dentro(parametro, valor):
            d["fuera"] += 1
            continue
        d["horas"] += 1
        d["suma"] += valor
        d["minimo"] = valor if d["minimo"] is None else min(d["minimo"], valor)
        d["maximo"] = valor if d["maximo"] is None else max(d["maximo"], valor)
        d["cero"] += valor == 0
    return dias


def leer_diario(crudos: Path):
    grupos: dict[tuple[int, str], list[Path]] = {}
    for archivo in _archivos(_carpeta(crudos)):
        grupos.setdefault((int(archivo.parent.name), archivo.name.split("_")[0]), []).append(archivo)
    for (estacion, parametro), archivos in sorted(grupos.items()):
        for fecha, d in sorted(resumir(parametro, horas(archivos)).items()):
            yield [estacion, parametro, fecha, UNIDADES.get(parametro), d["horas"],
                   d["suma"] / d["horas"] if d["horas"] else None, d["minimo"], d["maximo"], d["cero"], d["fuera"]]


async def cargar(crudos: Path) -> dict:
    estaciones = leer_estaciones(crudos)
    await c.reemplazar("fuente_sinaica_estaciones", [
        "id", "nombre", "codigo", "red_id", "cve_ent", "cve_mun", "elevacion", "fecha_ini_datos",
        "fecha_fin_datos", "parametros", "geom"], estaciones)
    # Las horas se reemplazan solo de las estaciones que están en la carpeta: bajar un
    # estado no borra lo que ya había de otro.
    con_horas = sorted({int(p.parent.name) for p in _archivos(_carpeta(crudos))})
    dias = await c.reemplazar("fuente_sinaica_diario", [
        "estacion_id", "parametro", "fecha", "unidad", "horas", "promedio", "minimo", "maximo",
        "horas_cero", "horas_fuera"], leer_diario(crudos), "estacion_id = ANY(%s)", (con_horas,))
    por = await c.consulta("""SELECT parametro, count(DISTINCT estacion_id), min(fecha), max(fecha),
                                     sum(horas), sum(horas_fuera)
                              FROM fuente_sinaica_diario WHERE estacion_id = ANY(%s)
                              GROUP BY 1 ORDER BY 2 DESC""", (con_horas,))
    return {"estaciones": len(estaciones), "con_horas": len(con_horas), "dias": dias,
            "por_parametro": {p: {"estaciones": n, "desde": str(a), "hasta": str(b), "horas": h, "fuera": f}
                              for p, n, a, b, h, f in por}}
