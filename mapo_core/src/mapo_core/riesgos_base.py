"""Lo común de `/riesgos` (riesgos.py) y de lo que ha pasado cerca (riesgos_eventos.py):
la zona y su ampliación a "cerca", la gente que vive ahí y cerca de unos puntos, cómo
se cuenta por municipio y cómo se arma un bloque. Ver docs/producto/vista-riesgos.md.

Todo lo que manda el navegador pasa por `zona_valida` y `cerca_valido`: nada se
interpola en el SQL.
"""

from __future__ import annotations

import json
import math
import re
from decimal import Decimal

import numpy as np
from psycopg.rows import dict_row
from scipy.spatial import cKDTree

from mapo_core import zona as zona_comun

# La ficha de cada bloque (título, fuente, fecha, nivel, método): cada módulo agrega las suyas.
FICHAS: dict[str, dict] = {}


def _ficha(titulo, fuente, fecha, nivel, metodo):
    return {"titulo": titulo, "fuente": fuente, "fecha": fecha, "nivel": nivel, "metodo": metodo}

RADIO_MAX_M = zona_comun.RADIO_MAX_M
CERCAS_M = (250, 500, 1_000, 2_000, 5_000)
MAX_PUNTOS_CAPA = 2_000

# Grupos de población: variables de INEGI que vienen igual en el censo por AGEB y en el ITER.
GRUPOS = (
    ("POBTOT", "personas"),
    ("P_0A2", "de 0 a 2 años"),
    ("P_3A5", "de 3 a 5 años"),
    ("P_60YMAS", "de 60 años o más"),
    ("PCON_DISC", "con discapacidad"),
    ("PSINDER", "sin afiliación a servicios de salud"),
    ("P3YM_HLI", "de 3 años o más que hablan una lengua indígena"),
)
VIVIENDAS = (
    ("TVIVPARHAB", "viviendas particulares habitadas"),
    ("VPH_AGUAFV", "sin agua entubada en la vivienda o el terreno"),
    ("VPH_NODREN", "sin drenaje"),
)


class ZonaInvalida(ValueError):
    pass


def zona_valida(cve_ent=None, cve_mun=None, lon=None, lat=None, radio_m=None, clave=None) -> dict:
    """La zona como la entiende zona.py. Acepta la clave de zona común (`clave`) o,
    como antes de la 29b, un municipio (`cve_ent` y `cve_mun`) o un círculo."""
    if clave is None:
        if cve_ent is not None or cve_mun is not None:
            if not (isinstance(cve_ent, str) and re.fullmatch(r"\d{2}", cve_ent)
                    and isinstance(cve_mun, str) and re.fullmatch(r"\d{3}", cve_mun)):
                raise ZonaInvalida("cve_ent de 2 dígitos y cve_mun de 3")
            clave = f"mun:{cve_ent}{cve_mun}"
        elif None in (lon, lat, radio_m):
            raise ZonaInvalida("hace falta una zona, un municipio o lon, lat y radio_m")
        else:
            clave = f"cir:{lon},{lat},{radio_m}"
    try:
        return zona_comun.validar(clave)
    except zona_comun.ZonaInvalida as exc:
        raise ZonaInvalida(str(exc)) from None


def cerca_valido(cerca_m) -> int:
    try:
        cerca = int(cerca_m)
    except (TypeError, ValueError):
        raise ZonaInvalida(f"cerca_m es uno de {CERCAS_M}") from None
    if cerca not in CERCAS_M:
        raise ZonaInvalida(f"cerca_m es uno de {CERCAS_M}")
    return cerca


async def preparar(conn, zona: dict, cerca_m: int) -> dict | None:
    """La zona y la zona ampliada `cerca_m` metros se calculan una vez (el buffer en
    geography de un municipio tarda) y viajan como parámetros a todas las consultas:
    "dentro o cerca" queda como punto en polígono, que el índice resuelve rápido."""
    sql, params = zona_comun.geom_sql(zona)
    cur = await _ex(conn,
        "SELECT encode(ST_AsEWKB(geom), 'hex') AS z,"
        " encode(ST_AsEWKB(ST_Buffer(geom::geography, %(cerca_m)s)::geometry), 'hex') AS zc"
        f" FROM ({sql}) q", {**params, "cerca_m": cerca_m})
    fila = await cur.fetchone()
    if fila is None or fila["z"] is None:
        return None
    return {**zona, "cerca_m": cerca_m, "z_wkb": fila["z"], "zc_wkb": fila["zc"]}


def _zona_sql(zona: dict) -> str:
    return ("SELECT ST_GeomFromEWKB(decode(%(z_wkb)s, 'hex')) AS geom,"
            " ST_GeomFromEWKB(decode(%(zc_wkb)s, 'hex')) AS cerca")


def _partida(zona: dict) -> str:
    """Los CTE `zona`, `zs` (la zona en pedazos chicos, el nombre que usa zona.dentro) y
    `cs` (la zona ampliada, igual): punto en polígono contra pedazos, no contra el
    contorno entero."""
    return (f"zona AS MATERIALIZED ({_zona_sql(zona)}),"
            " zs AS MATERIALIZED (SELECT ST_Subdivide(geom, 128) AS g FROM zona),"
            " cs AS MATERIALIZED (SELECT ST_Subdivide(cerca, 128) AS g FROM zona)")


_EN_CERCA = "EXISTS (SELECT 1 FROM cs WHERE cs.g && {g} AND ST_Intersects(cs.g, {g}))"
_PUNTO = "ST_X({g}) AS lon, ST_Y({g}) AS lat"


async def _ex(conn, sql: str, params: dict):
    # Cursor propio con dict_row: la conexión vuelve al pool y los demás esperan tuplas.
    cur = conn.cursor(row_factory=dict_row)
    await cur.execute(sql, params)
    return cur


_CLAVES = tuple(k for k, _ in GRUPOS + VIVIENDAS)

# Dónde vive la gente de la zona: el AGEB urbano (con su censo) si está cargado, y si
# no, el punto de la localidad del ITER. Una localidad dentro de un AGEB cargado ya
# está contada en el AGEB. Se lee una vez por consulta: antes cada peligro la volvía a
# sumar en SQL contra el contorno entero, y la ZMG tardaba 76 s.
_UNIDADES_SQL = """
SELECT a.cve_ent || a.cve_mun AS mun, 'ageb' AS tipo, c.datos_json AS d,
       ST_X(pt.p) AS lon, ST_Y(pt.p) AS lat
FROM agebs a JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo
     -- OFFSET 0: sin él, el punto se calculaba otra vez contra cada pedazo de la zona.
     CROSS JOIN LATERAL (SELECT ST_PointOnSurface(a.geom) AS p OFFSET 0) pt
WHERE a.geom && (SELECT geom FROM zona) AND {ageb}
UNION ALL
SELECT l.cve_ent || l.cve_mun, 'localidad', l.datos, ST_X(l.geom), ST_Y(l.geom)
FROM localidades l
WHERE l.geom && (SELECT geom FROM zona) AND {loc}
  AND NOT EXISTS (SELECT 1 FROM agebs a WHERE a.geom && l.geom AND ST_Covers(a.geom, l.geom))
"""


async def _unidades(conn, zona: dict) -> list[dict]:
    sql = f"WITH {_partida(zona)} " + _UNIDADES_SQL.format(
        ageb=zona_comun.dentro("pt.p"), loc=zona_comun.dentro("l.geom"))
    cur = await _ex(conn, sql, zona)
    return await cur.fetchall()


def _ecef(puntos: list[dict]) -> np.ndarray:
    """Metros en el elipsoide WGS84: la cuerda entre dos puntos a 5 km o menos difiere de
    la distancia sobre el terreno en menos de un milímetro."""
    lon = np.radians(np.array([p["lon"] for p in puntos], dtype=float))
    lat = np.radians(np.array([p["lat"] for p in puntos], dtype=float))
    a, e2 = 6378137.0, 6.69437999014e-3
    n = a / np.sqrt(1 - e2 * np.sin(lat) ** 2)
    return np.column_stack([n * np.cos(lat) * np.cos(lon), n * np.cos(lat) * np.sin(lon), n * (1 - e2) * np.sin(lat)])


def cerca_de(unidades: list[dict], puntos: list[dict], cerca_m: int) -> list[dict]:
    """Las unidades a `cerca_m` metros o menos de algún punto."""
    if not unidades or not puntos:
        return []
    d, _ = cKDTree(_ecef(puntos)).query(_ecef(unidades), distance_upper_bound=cerca_m + 0.001)
    return [u for u, x in zip(unidades, d) if math.isfinite(x)]


def _valor(d: dict | None, clave: str) -> int | None:
    v = (d or {}).get(clave)
    if isinstance(v, int):
        return v
    return int(v) if isinstance(v, str) and re.fullmatch(r"[0-9]+", v) else None


def _poblacion(unidades: list[dict]) -> dict:
    """Suma de cada grupo. INEGI reserva con '*' los valores de lugares con pocas
    viviendas: se cuentan aparte, no como cero."""
    agebs = sum(u["tipo"] == "ageb" for u in unidades)
    fila = {"agebs": agebs, "localidades": len(unidades) - agebs}
    for k in _CLAVES:
        valores = [v for u in unidades if (v := _valor(u["d"], k)) is not None]
        fila[k] = sum(valores) if valores else None
        fila[f"{k}_reservado"] = sum((u["d"] or {}).get(k) == "*" for u in unidades)
    # Una localidad urbana sin AGEB cargados cuenta entera por su punto: avisarlo.
    urbanas = [v for u in unidades if u["tipo"] == "localidad" and (v := _valor(u["d"], "POBTOT") or 0) >= 2500]
    return {"agebs": agebs, "localidades": fila["localidades"], "grupos": _grupos(fila),
            "urbanas_por_punto": len(urbanas), "pob_urbanas_por_punto": sum(urbanas)}


def _personas(unidades: list[dict]) -> int | None:
    """Personas, con la regla de `_grupos`: sin lugares es 0; con puros reservados, None."""
    valores = [v for u in unidades if (v := _valor(u["d"], "POBTOT")) is not None]
    return sum(valores) if valores or not unidades else None


def _grupos(fila: dict) -> dict:
    # Sin ningún lugar que sumar lo cierto es cero: "sin dato" queda para cuando hay
    # lugares y todos traen el dato reservado.
    hay_lugares = (fila.get("agebs") or 0) + (fila.get("localidades") or 0) > 0
    salida = {}
    for clave, etiqueta in GRUPOS + VIVIENDAS:
        valor = fila.get(clave) if hay_lugares else 0
        salida[clave] = {"etiqueta": etiqueta, "valor": valor, "reservados": fila.get(f"{clave}_reservado", 0)}
    return salida


# --- Medidas: la cifra de cada celda de la matriz -------------------------------
# La clase (cuánta tinta) la pone la pantalla con cortes fijos, los mismos para todos
# los peligros; aquí va la cifra, de la zona entera y de cada municipio. `lugares` es
# {"todas": unidades de la zona, "municipios": [cvegeo]}.

def medida_gente(lugares: dict, puntos: list[dict], cerca_m: int) -> dict:
    """Gente que vive a `cerca_m` de alguno de `puntos`. `cercanas` son sus unidades."""
    def celda(unidades, cercanas):
        total, cerca = _personas(unidades), _personas(cercanas)
        pct = None if not total or cerca is None else round(100 * cerca / total, 4)
        return {"personas": cerca, "total": total, "pct": pct}

    cercanas = cerca_de(lugares["todas"], puntos, cerca_m)
    por_mun = {m: celda([u for u in lugares["todas"] if u["mun"] == m], [u for u in cercanas if u["mun"] == m])
               for m in lugares["municipios"]}
    return {"tipo": "gente", "zona": celda(lugares["todas"], cercanas), "municipios": por_mun, "cercanas": cercanas}


async def _municipios_de(conn, puntos: list[dict], municipios: list[str], cerca_m: int = 0) -> list[set[str]]:
    """Por punto, los municipios en los que cae; con `cerca_m`, también los que quedan a
    esos metros."""
    salida: list[set[str]] = [set() for _ in puntos]
    if not puntos or not municipios:
        return salida
    condicion = ("ST_Intersects(m.g, p.geom)" if not cerca_m
                 else "ST_DWithin(m.g::geography, p.geom::geography, %(cerca)s)")
    cur = await _ex(conn,
        "WITH ms AS MATERIALIZED (SELECT cvegeo, ST_Subdivide(geom, 128) AS g FROM municipios"
        "  WHERE cvegeo = ANY(%(muns)s)),"
        " p AS MATERIALIZED (SELECT i, ST_SetSRID(ST_MakePoint(lon, lat), 4326) AS geom FROM"
        "  unnest(%(lon)s::float8[], %(lat)s::float8[]) WITH ORDINALITY AS x(lon, lat, i))"
        f" SELECT DISTINCT p.i, m.cvegeo FROM p JOIN ms m ON m.g && ST_Expand(p.geom, %(grados)s) AND {condicion}",
        {"muns": municipios, "cerca": cerca_m, "grados": cerca_m / 100_000,
         "lon": [p["lon"] for p in puntos], "lat": [p["lat"] for p in puntos]})
    for f in await cur.fetchall():
        salida[f["i"] - 1].add(f["cvegeo"])
    return salida


async def _contar(conn, medida: dict, puntos: list[dict], lugares: dict, detalle, cerca_m: int = 0,
                  corto=lambda ps: _n(len(ps))) -> None:
    """Agrega a cada celda cuántos puntos hay (`cuenta`), cómo se dice (`detalle`) y cómo cabe
    en la matriz, cuya columna ya dice la unidad (`corto`): los de dentro de la zona o de la parte del municipio que está en ella; con `cerca_m`, también
    los que quedan a esos metros de su borde."""
    contados = puntos if cerca_m else [p for p in puntos if p["dentro"]]
    medida["zona"] |= {"cuenta": len(contados), "detalle": detalle(contados), "corto": corto(contados)}
    de = await _municipios_de(conn, contados, lugares["municipios"], cerca_m)
    for m, celda in medida["municipios"].items():
        suyos = [p for p, ms in zip(contados, de) if m in ms]
        celda |= {"cuenta": len(suyos), "detalle": detalle(suyos), "corto": corto(suyos)}


def _cerca(medida: dict, frase: str) -> dict:
    """La gente cerca, con sus grupos, para la hoja. Saca `cercanas` de la medida."""
    return {**_poblacion(medida.pop("cercanas")), "frase": frase}


def _bloque(clave, hechos, *, fecha=None, poblacion=None, capa=None, medida=None, fuente=None):
    ficha = FICHAS[clave]
    return {"clave": clave, "titulo": ficha["titulo"], "fuente": fuente or ficha["fuente"],
            "fecha_dato": ficha["fecha"] if fecha is None else fecha, "nivel": ficha["nivel"], "metodo": ficha["metodo"],
            "hechos": hechos, "poblacion_cerca": poblacion, "capa": capa, "medida": medida}


def _capa(filas: list[dict], props) -> dict:
    """Puntos para el plano, hasta MAX_PUNTOS_CAPA; `total` dice cuántos hay de verdad."""
    return {"type": "FeatureCollection", "total": len(filas), "features": [
        {"type": "Feature", "geometry": {"type": "Point", "coordinates": [round(f["lon"], 5), round(f["lat"], 5)]},
         "properties": {k: f.get(k) for k in props}}
        for f in filas[:MAX_PUNTOS_CAPA]]}


def _poligonos(filas: list[dict], props) -> dict:
    return {"type": "FeatureCollection", "total": len(filas), "features": [
        {"type": "Feature", "geometry": json.loads(f["gj"]), "properties": {k: f.get(k) for k in props}}
        for f in filas if f["gj"]]}


def _n(x) -> str:
    """Número con separador de miles, como se escribe en México."""
    if x is None:
        return "sin dato"
    if isinstance(x, Decimal):
        x = float(x)
    if isinstance(x, float) and not x.is_integer():
        return f"{x:,.1f}"
    return f"{int(x):,}"


def _cuenta(n: int, singular: str, plural: str) -> str:
    return f"{_n(n)} {singular if n == 1 else plural}"


def _masa(kg: float) -> str:
    """Kilos hasta una tonelada; arriba, toneladas (el CO₂ de un ingenio son millones de kg)."""
    return f"{_n(kg)} kg" if kg < 1000 else f"{_n(round(kg / 1000))} t"


# --- Alrededor: lo que ha pasado a decenas de kilómetros (riesgos_eventos.py) ----------
# Sismos, volcanes y ciclones se buscan a kilómetros, no a los metros de "cerca": a esa
# distancia no se cuenta gente, se dice qué pasó y a cuánto.
ALREDEDORES_KM = (25, 50, 100, 200)


def alrededor_valido(km) -> int:
    try:
        valor = int(km)
    except (TypeError, ValueError):
        raise ZonaInvalida(f"alrededor_km es uno de {ALREDEDORES_KM}") from None
    if valor not in ALREDEDORES_KM:
        raise ZonaInvalida(f"alrededor_km es uno de {ALREDEDORES_KM}")
    return valor


def _alrededor(zona: dict) -> str:
    """Los CTE `zona` y `zg`: la zona simplificada a ~200 m en geography, para medir
    kilómetros, y su caja ampliada, para que el índice descarte lo lejano."""
    return (f"zona AS MATERIALIZED ({_zona_sql(zona)}),"
            " zg AS MATERIALIZED (SELECT ST_Simplify(geom, 0.002, true)::geography AS g,"
            " ST_Expand(geom, %(grados)s) AS caja FROM zona)")


def params_alrededor(zona: dict, km: int) -> dict:
    # Un grado de longitud mide 111 km en el ecuador y 93 a 33° N: 1.3 deja margen.
    return {**zona, "metros": km * 1000, "grados": km / 111 * 1.3 + 0.05}


_EN_ALREDEDOR = "{g} && (SELECT caja FROM zg) AND ST_DWithin({g}::geography, (SELECT g FROM zg), %(metros)s)"
_KM = "ST_Distance({g}::geography, (SELECT g FROM zg)) / 1000"


def _capa_geo(filas: list[dict], props) -> dict:
    """Como `_capa`, para filas que traen su geometría en GeoJSON (`gj`) o un punto."""
    def geometria(f):
        if f.get("gj"):
            return json.loads(f["gj"])
        return {"type": "Point", "coordinates": [round(f["lon"], 5), round(f["lat"], 5)]}

    return {"type": "FeatureCollection", "total": len(filas), "features": [
        {"type": "Feature", "geometry": geometria(f), "properties": {k: f.get(k) for k in props}}
        for f in filas[:MAX_PUNTOS_CAPA]]}
