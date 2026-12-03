"""Lo que ha pasado cerca de una zona (sesión 32): el grupo de `/riesgos` que va después
de los peligros. Sismos, movimientos en masa, grietas y volcanes viven en
riesgos_geologia.py; aquí, los ciclones (HURDAT2), las declaratorias de emergencia y
de desastre, y lo que junta todo. Ver docs/producto/vista-riesgos.md.

Nada se suma entre fenómenos ni se vuelve índice. Sismos, volcanes y ciclones se
buscan "alrededor" (25 a 200 km) y no entran a la matriz: a esa distancia todos los
municipios de una metrópoli darían lo mismo.
"""

from __future__ import annotations

from mapo_core import riesgos_geologia as geologia
from mapo_core import zona as zona_comun
from mapo_core.riesgos_base import (
    FICHAS, _KM, _alrededor, _bloque, _capa, _capa_geo, _cuenta, _ex, _ficha, _n, params_alrededor)

# El grupo, en su orden. Los de alrededor no entran a la matriz.
EVENTOS = ("sismos", "masa", "subsidencia", "volcanes", "ciclones", "declaratorias")
ALREDEDOR = ("sismos", "volcanes", "ciclones")

ESTADOS_CICLON = {"TD": "depresión tropical", "SD": "depresión subtropical", "TS": "tormenta tropical",
                  "SS": "tormenta subtropical", "EX": "extratropical", "LO": "baja", "WV": "onda tropical",
                  "DB": "perturbación"}
# De más a menos fuerte, para decir lo máximo que fue al pasar.
_ORDEN_ESTADO = ("TS", "SS", "TD", "SD", "EX", "LO", "WV", "DB")


# --- Ciclones ------------------------------------------------------------------
# Un tramo es la recta entre dos puntos seguidos (6 horas): un ciclón cuenta si algún
# tramo pasa a menos de la distancia, aunque ninguno de sus puntos caiga ahí. El toque
# en tierra cae sobre la costa: por distancia, nunca por "dentro".
_TRAMOS = """
p AS (SELECT c.*, lead(c.geom) OVER w AS sig, lead(c.categoria) OVER w AS cat_sig, lead(c.estado) OVER w AS est_sig
      FROM fuente_ciclones_puntos c
      WHERE c.ciclon IN (SELECT ciclon FROM fuente_ciclones_puntos WHERE geom && ST_Expand((SELECT caja FROM zg), 3))
      WINDOW w AS (PARTITION BY c.ciclon ORDER BY c.fecha_hora)),
t AS MATERIALIZED (SELECT p.*, coalesce(ST_MakeLine(p.geom, p.sig), p.geom) AS tramo FROM p),
cerca AS MATERIALIZED (SELECT * FROM t WHERE t.tramo && (SELECT caja FROM zg)
      AND ST_DWithin(t.tramo::geography, (SELECT g FROM zg), %(metros)s))
"""


async def filas_ciclones(conn, zona, km) -> list[dict]:
    params = params_alrededor(zona, km)
    cur = await _ex(conn,
        f"WITH {_alrededor(params)}, {_TRAMOS}"
        " SELECT ciclon, min(nombre) AS nombre, min(cuenca) AS cuenca, min(fecha_hora)::date::text AS fecha,"
        " max(greatest(coalesce(categoria, 0), coalesce(cat_sig, 0))) AS categoria,"
        " array_agg(DISTINCT estado) || array_agg(DISTINCT est_sig) FILTER (WHERE est_sig IS NOT NULL) AS estados,"
        f" min({_KM.format(g='tramo')}) AS km,"
        " (SELECT min(fecha_hora)::date::text FROM cerca x WHERE x.ciclon = cerca.ciclon AND x.registro = 'L'"
        "  AND ST_DWithin(x.geom::geography, (SELECT g FROM zg), %(metros)s)) AS toque"
        " FROM cerca GROUP BY ciclon", params)
    filas = await cur.fetchall()
    for f in filas:
        f["anio"] = int(f["fecha"][:4])
        f["km"] = round(f["km"], 1)
        f["fuerza"] = fuerza(f["categoria"], f["estados"])
    # Lo más fuerte primero; entre iguales, lo más reciente.
    rango = {e: len(_ORDEN_ESTADO) - i for i, e in enumerate(_ORDEN_ESTADO)}
    return sorted(filas, key=lambda f: (f["categoria"], max((rango.get(e, 0) for e in f["estados"]), default=0),
                                        f["fecha"]), reverse=True)


def fuerza(categoria: int, estados: list[str | None]) -> str:
    """Lo más fuerte que fue en los tramos de cerca: la categoría si fue huracán."""
    if categoria:
        return f"huracán categoría {categoria}"
    for e in _ORDEN_ESTADO:
        if e in estados:
            return ESTADOS_CICLON[e]
    return "sin estado"


def _ciclon(f) -> str:
    nombre = "sin nombre" if f["nombre"].upper() == "UNNAMED" else f["nombre"].title()
    toque = f", tocó tierra el {f['toque']}" if f["toque"] else ""
    km = "sobre la zona" if f["km"] < 0.05 else f"a {_n(round(f['km']))} km"
    return f"{nombre} ({f['fecha']}), {f['fuerza']} {km}{toque}"


async def ciclones(conn, zona, km):
    filas = await filas_ciclones(conn, zona, km)
    if not filas:
        return _bloque("ciclones", [f"Ningún ciclón tropical pasó a menos de {km} km de la zona desde 1851 (Atlántico) "
                                    "y 1949 (Pacífico)."], fecha="") | {"alrededor_km": km, "resumen": "ninguno"}
    huracanes = [f for f in filas if f["categoria"]]
    tormentas = [f for f in filas if not f["categoria"] and f["fuerza"].startswith("tormenta")]
    cuencas = sorted({f["cuenca"] for f in filas})
    fuertes = sum(f["categoria"] >= 3 for f in huracanes)
    de_tres = f" ({_n(fuertes)} de categoría 3 o más)" if huracanes else ""
    hechos = [f"{_cuenta(len(filas), 'ciclón tropical pasó', 'ciclones tropicales pasaron')} a menos de {km} km de la "
              f"zona ({' y '.join('el Atlántico desde 1851' if c == 'atlantico' else 'el Pacífico desde 1949' for c in cuencas)}): "
              f"{_n(len(huracanes))} como huracán{de_tres}, "
              f"{_n(len(tormentas))} como tormenta y {_n(len(filas) - len(huracanes) - len(tormentas))} más débiles."]
    hechos.append("Los más fuertes al pasar: " + "; ".join(_ciclon(f) for f in filas[:5]) + ".")
    reciente = max(filas, key=lambda f: f["fecha"])
    hechos.append(f"El más reciente: {_ciclon(reciente)}.")
    toques = [f for f in filas if f["toque"]]
    if toques:
        hechos.append(f"{_cuenta(len(toques), 'tocó', 'tocaron')} tierra a menos de {km} km.")
    return _bloque("ciclones", hechos, fecha=f"{min(f['anio'] for f in filas)} a {reciente['anio']}",
                   capa=await capa_ciclones(conn, zona, km, filas)) | {
                       "alrededor_km": km, "resumen": _cuenta(len(filas), "ciclón", "ciclones")}


async def capa_ciclones(conn, zona, km, filas=None):
    """La trayectoria de cada ciclón de cerca, recortada a un recuadro de 3° más que el
    alrededor, con lo más fuerte que fue al pasar; y sus toques en tierra."""
    filas = filas if filas is not None else await filas_ciclones(conn, zona, km)
    if not filas:
        return _capa_geo([], ())
    params = {**params_alrededor(zona, km), "ciclones": [f["ciclon"] for f in filas]}
    cur = await _ex(conn,
        f"WITH {_alrededor(params)}, r AS (SELECT ST_Expand((SELECT caja FROM zg), 3) AS caja)"
        " SELECT ciclon, ST_AsGeoJSON(ST_Intersection(ST_MakeLine(geom ORDER BY fecha_hora), (SELECT caja FROM r)), 4)"
        " AS gj FROM fuente_ciclones_puntos WHERE ciclon = ANY(%(ciclones)s) GROUP BY ciclon", params)
    trazos = {f["ciclon"]: f["gj"] for f in await cur.fetchall()}
    lineas = [{**f, "gj": trazos.get(f["ciclon"]), "tipo": "trayectoria"} for f in filas
              if trazos.get(f["ciclon"]) and '"coordinates":[]' not in trazos[f["ciclon"]]]
    cur = await _ex(conn,
        f"WITH {_alrededor(params)} SELECT c.ciclon, c.nombre, c.fecha_hora::date::text AS fecha, c.categoria, c.estado,"
        f" ST_X(c.geom) AS lon, ST_Y(c.geom) AS lat, {_KM.format(g='c.geom')} AS km FROM fuente_ciclones_puntos c"
        " WHERE c.ciclon = ANY(%(ciclones)s) AND c.registro = 'L' AND c.geom && (SELECT caja FROM zg)"
        " AND ST_DWithin(c.geom::geography, (SELECT g FROM zg), %(metros)s)", params)
    toques = [{**f, "tipo": "toque", "fuerza": fuerza(f["categoria"] or 0, [f["estado"]]), "anio": int(f["fecha"][:4])}
              for f in await cur.fetchall()]
    return _capa_geo(lineas + toques, ("tipo", "nombre", "anio", "fecha", "categoria", "fuerza", "km"))


# --- Declaratorias -----------------------------------------------------------
async def filas_declaratorias(conn, municipios) -> list[dict]:
    cur = await _ex(conn,
        "SELECT d.id, d.tipo, d.anio, d.fenomeno, d.evento, d.fecha_dof::text AS fecha_dof, d.dof,"
        " m.cve_ent || m.cve_mun AS cvegeo, m.nombre, m.empate FROM fuente_declaratorias_municipios m"
        " JOIN fuente_declaratorias d USING (id)"
        " WHERE (m.cve_ent, m.cve_mun) IN (SELECT * FROM unnest(%(e)s::text[], %(m)s::text[]))"
        " ORDER BY d.anio DESC, d.fecha_dof DESC NULLS LAST, d.id",
        {"e": [e for e, _ in municipios], "m": [m for _, m in municipios]})
    return await cur.fetchall()


async def _sin_empatar(conn, estados) -> list[dict]:
    cur = await _ex(conn,
        "SELECT DISTINCT m.nombre, d.anio FROM fuente_declaratorias_municipios m JOIN fuente_declaratorias d USING (id)"
        " WHERE m.cve_mun IS NULL AND m.cve_ent = ANY(%(e)s) ORDER BY 2, 1", {"e": estados})
    return await cur.fetchall()


def _fenomeno(texto: str | None) -> str:
    return (texto or "sin fenómeno").strip().lower()


def _conteo(filas) -> dict:
    ids = {}
    for f in filas:
        ids.setdefault(f["id"], f["tipo"])
    e = sum(t == "emergencia" for t in ids.values())
    d = len(ids) - e
    return {"cuenta": len(ids), "emergencias": e, "desastres": d, "corto": _n(len(ids)),
            "detalle": f"{_cuenta(e, 'emergencia', 'emergencias')} y {_cuenta(d, 'desastre', 'desastres')}"}


def medida_declaratorias(filas, municipios) -> dict:
    """Cuántas declaratorias tocan la zona y cada municipio: un conteo, sin clase."""
    claves = [e + m for e, m in municipios]
    return {"tipo": "conteo", "zona": _conteo(filas),
            "municipios": {c: _conteo([f for f in filas if f["cvegeo"] == c]) for c in claves}}


def _renglon(grupo, varios, nombres) -> dict:
    d = grupo[0]
    donde = ""
    if varios:
        donde = " En " + ", ".join(nombres.get((f["cvegeo"][:2], f["cvegeo"][2:]), f["nombre"]) for f in grupo) + "."
    raros = [f for f in grupo if f["empate"] not in ("exacto", None)]
    empate = "".join(f" Empate {f['empate']} de «{f['nombre']}»." for f in raros)
    return {"texto": f"{d['anio']}, {d['tipo']} por fenómeno {_fenomeno(d['fenomeno'])}: {d['evento'] or 'sin evento'}."
                     f"{donde}{empate}", "url": d["dof"], "fecha": d["fecha_dof"]}


async def declaratorias(conn, municipios, nombres):
    if not municipios:
        return None
    filas = await filas_declaratorias(conn, municipios)
    medida = medida_declaratorias(filas, municipios)
    grupos: dict[str, list[dict]] = {}
    for f in filas:
        grupos.setdefault(f["id"], []).append(f)
    z = medida["zona"]
    hechos = [f"De 2018 a 2025, {_cuenta(z['cuenta'], 'declaratoria toca', 'declaratorias tocan')} la zona: "
              f"{z['detalle']}." if z["cuenta"] else "Ninguna declaratoria de emergencia (desde 2018) ni de desastre "
              "(desde 2019) toca los municipios de la zona."]
    if grupos:
        por_fen: dict[str, int] = {}
        for g in grupos.values():
            por_fen[_fenomeno(g[0]["fenomeno"])] = por_fen.get(_fenomeno(g[0]["fenomeno"]), 0) + 1
        hechos.append("Por fenómeno: " + ", ".join(f"{k} {_n(v)}" for k, v in sorted(por_fen.items(), key=lambda x: -x[1])) + ".")
    if len(municipios) > 1 and grupos:
        hechos.append("Por municipio: " + ", ".join(
            f"{nombres.get((c[:2], c[2:]), c)} {m['corto']}" for c, m in medida["municipios"].items() if m["cuenta"]) + ".")
    sin = await _sin_empatar(conn, sorted({e for e, _ in municipios}))
    if sin:
        verbo = "no se empató y no se cuenta" if len(sin) == 1 else "no se empataron y no se cuentan"
        hechos.append(f"En el estado, {_cuenta(len(sin), 'nombre', 'nombres')} de municipio de las declaratorias {verbo}: " + "; ".join(f"«{s['nombre']}» ({s['anio']})" for s in sin[:6]) +
                      ("; y otros." if len(sin) > 6 else "."))
    lista = [_renglon(g, len(municipios) > 1, nombres) for g in grupos.values()]
    return _bloque("declaratorias", hechos, capa=await capa_declaratorias(conn, medida),
                   medida=medida) | {"lista": lista}


async def capa_declaratorias(conn, medida) -> dict:
    muns = medida["municipios"]
    return {"type": "FeatureCollection", "total": len(muns), "features": [
        {"type": "Feature", "geometry": m["geometry"],
         "properties": {"nombre": m["nombre"], "cuenta": muns[m["cvegeo"]]["cuenta"],
                        "detalle": muns[m["cvegeo"]]["detalle"]}}
        for m in await zona_comun.limites(conn, list(muns))]}


FICHAS.update({
    "ciclones": _ficha("Ciclones tropicales", "NOAA, HURDAT2", "", "trayectoria (un punto cada 6 horas)",
                       "Un ciclón cuenta si algún tramo de su trayectoria (la recta entre dos puntos de 6 horas) pasa a "
                       "menos de la distancia elegida; su fuerza es la máxima de esos tramos, no la de toda su vida. El "
                       "toque en tierra se busca por distancia porque cae sobre la costa. Antes de 1966 faltan ciclones "
                       "que no tocaron tierra ni barcos. No dice qué daños hubo."),
    "declaratorias": _ficha("Declaratorias de emergencia y de desastre", "SSPC, Coordinación Nacional de Protección "
                            "Civil", "2018 a 2025", "municipio",
                            "Cada declaratoria publicada en el DOF que nombra a un municipio de la zona; cubre el "
                            "municipio entero, no dice qué parte se afectó. Los nombres se empataron con el catálogo: "
                            "exacto, parcial o aproximado (revisados uno por uno). Emergencias desde 2018 y desastres "
                            "desde 2019."),
})


# --- Todo el grupo ------------------------------------------------------------
async def bloques(conn, zona, cerca_m, alrededor_km, lugares, municipios, nombres) -> list[dict]:
    salida = [await geologia.sismos(conn, zona, alrededor_km),
              await geologia.masa(conn, zona, cerca_m, lugares),
              await geologia.subsidencia(conn, zona, cerca_m, lugares),
              await geologia.volcanes(conn, zona, alrededor_km),
              await ciclones(conn, zona, alrededor_km),
              await declaratorias(conn, municipios, nombres)]
    return [b for b in salida if b is not None]


async def capa(conn, zona, clave, alrededor_km, municipios) -> dict:
    """Lo que se dibuja de un evento en el acetato "Riesgos" de /mapa."""
    if clave == "sismos":
        return await geologia.capa_sismos(conn, zona, alrededor_km)
    if clave == "masa":
        return _capa(await geologia.filas_masa(conn, zona), ("tipo", "clase", "anio", "dentro"))
    if clave == "subsidencia":
        return _capa_geo(await geologia.filas_subsidencia(conn, zona), ("capa", "causa", "intensidad", "anio", "dentro"))
    if clave == "volcanes":
        return await geologia.capa_volcanes(conn, zona, alrededor_km)
    if clave == "ciclones":
        return await capa_ciclones(conn, zona, alrededor_km)
    return await capa_declaratorias(conn, medida_declaratorias(await filas_declaratorias(conn, municipios), municipios))
