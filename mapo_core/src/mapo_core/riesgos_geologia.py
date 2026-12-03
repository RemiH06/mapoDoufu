"""Lo que ha pasado cerca de una zona en el suelo (sesión 32): sismos, movimientos en
masa, grietas y hundimientos y volcanes, del inventario de INEGI y del catálogo de USGS
(docs/fuentes/riesgo-geologico.md). Son registros de lo observado: no dicen qué tan
probable es que pase, y donde nadie midió no hay registro.

Sismos y volcanes se buscan "alrededor" (kilómetros) y no cuentan gente; movimientos en
masa y subsidencia, "cerca" (metros), con la gente cerca como los peligros de riesgos.py.
"""

from __future__ import annotations

import re

from mapo_core import zona as zona_comun
from mapo_core.riesgos_base import (
    FICHAS, _EN_ALREDEDOR, _EN_CERCA, _KM, _PUNTO, _alrededor, _bloque, _capa, _capa_geo, _cerca, _contar, _cuenta,
    _ex, _ficha, _n, _partida, medida_gente, params_alrededor)

CATALOGOS = {"sismo_usgs": "USGS", "sismo": "INEGI"}
# Bandas de magnitud: (etiqueta, desde, hasta sin incluir).
BANDAS = (("7 o más", 7, None), ("6 a 6.9", 6, 7), ("4 a 5.9", 4, 6), ("menos de 4", None, 4))


def fecha_inegi(texto: str | None) -> str | None:
    """INEGI escribe la fecha como dd/mm/aaaa o mm/aaaa: se pasa a aaaa-mm-dd o aaaa-mm."""
    if not texto:
        return None
    if m := re.fullmatch(r"(\d{1,2})/(\d{1,2})/(\d{4})", texto.strip()):
        return f"{m[3]}-{int(m[2]):02d}-{int(m[1]):02d}"
    if m := re.fullmatch(r"(\d{1,2})/(\d{4})", texto.strip()):
        return f"{m[2]}-{int(m[1]):02d}"
    return texto


def _km(x) -> str:
    return "dentro de la zona" if x < 0.05 else f"a {_n(round(x, 1) if x < 10 else round(x))} km"


def _por(filas, clave, falta="sin dato") -> str:
    """"flujo 12, deslizamiento 3": cuántos hay de cada valor, de más a menos."""
    conteo: dict[str, int] = {}
    for f in filas:
        k = (f[clave] or falta).lower()
        conteo[k] = conteo.get(k, 0) + 1
    return ", ".join(f"{k} {_n(v)}" for k, v in sorted(conteo.items(), key=lambda x: (-x[1], x[0])))


# --- Sismos ----------------------------------------------------------------
async def _conteo_sismos(conn, params) -> dict:
    bandas = ", ".join(
        f"count(*) FILTER (WHERE f.magnitud >= {d})" if h is None else
        f"count(*) FILTER (WHERE f.magnitud < {h})" if d is None else
        f"count(*) FILTER (WHERE f.magnitud >= {d} AND f.magnitud < {h})" for _, d, h in BANDAS)
    cur = await _ex(conn,
        f"WITH {_alrededor(params)} SELECT f.capa, count(*) AS n, min(f.anio) AS desde, max(f.anio) AS hasta,"
        f" ARRAY[{bandas}] AS bandas, count(*) FILTER (WHERE f.magnitud IS NULL) AS sin"
        f" FROM fuente_fenomenos_geologicos f WHERE f.capa IN ('sismo', 'sismo_usgs')"
        f" AND {_EN_ALREDEDOR.format(g='f.geom')} GROUP BY 1", params)
    return {f["capa"]: f for f in await cur.fetchall()}


async def _filas_sismos(conn, params, minima: float) -> list[dict]:
    """Los de `minima` o más, de mayor a menor magnitud."""
    cur = await _ex(conn,
        f"WITH {_alrededor(params)} SELECT f.capa, f.magnitud, f.anio,"
        " CASE WHEN f.capa = 'sismo_usgs' THEN left(f.atributos->>'time', 10) ELSE f.atributos->>'REGISTRO' END AS fecha,"
        f" {_KM.format(g='f.geom')} AS km, {_PUNTO.format(g='f.geom')}"
        f" FROM fuente_fenomenos_geologicos f WHERE f.capa IN ('sismo', 'sismo_usgs') AND f.magnitud >= %(minima)s"
        f" AND {_EN_ALREDEDOR.format(g='f.geom')} ORDER BY f.magnitud DESC, f.anio DESC", {**params, "minima": minima})
    filas = await cur.fetchall()
    for f in filas:
        f["fecha"] = f["fecha"] if f["capa"] == "sismo_usgs" else fecha_inegi(f["fecha"]) or str(f["anio"])
        f["catalogo"] = CATALOGOS[f["capa"]]
        f["km"] = round(f["km"], 1)
    return filas


def _hechos_catalogo(capa, c, fuertes, km) -> list[str]:
    nombre = CATALOGOS[capa]
    origen = "catálogo, magnitud 2.5 o más" if capa == "sismo_usgs" else "inventario"
    hechos = [f"{nombre} ({origen}): {_cuenta(c['n'], 'sismo', 'sismos')} a menos de {km} km de la zona, de "
              f"{c['desde']} a {c['hasta']}: " + "; ".join(f"{e}, {_n(v)}" for (e, _, _), v in zip(BANDAS, c["bandas"])) +
              (f"; sin magnitud, {_n(c['sin'])}" if c["sin"] else "") + "."]
    suyos = [f for f in fuertes if f["capa"] == capa]
    if suyos:
        f = suyos[0]
        hechos.append(f"El más fuerte en {nombre}: magnitud {f['magnitud']:.1f} el {f['fecha']}, {_km(f['km'])}.")
    if capa == "sismo_usgs":
        recientes = sorted((f for f in suyos if f["magnitud"] >= 5), key=lambda f: f["fecha"], reverse=True)
        if recientes:
            f = recientes[0]
            hechos.append(f"El más reciente de 5 o más: magnitud {f['magnitud']:.1f} el {f['fecha']}, {_km(f['km'])}.")
    if capa == "sismo" and c["sin"]:
        hechos.append(f"Los {_n(c['sin'])} sin magnitud son de 2014 en adelante: INEGI los tomó del Servicio "
                      "Sismológico Nacional sin ella.")
    return hechos


async def sismos(conn, zona, km):
    params = params_alrededor(zona, km)
    conteo = await _conteo_sismos(conn, params)
    fuertes = await _filas_sismos(conn, params, 4)
    hechos = []
    for capa in ("sismo_usgs", "sismo"):
        if capa in conteo:
            hechos += _hechos_catalogo(capa, conteo[capa], fuertes, km)
    if not hechos:
        hechos = [f"Ningún sismo registrado a menos de {km} km de la zona, ni en INEGI ni en USGS."]
    elif len(conteo) == 2:
        hechos.append("Los dos catálogos no se suman: el mismo sismo está en los dos.")
    anios = [c[k] for c in conteo.values() for k in ("desde", "hasta")]
    usgs = [f for f in fuertes if f["capa"] == "sismo_usgs"]
    # Lo que cabe en el renglón de la lista: el más fuerte de cualquiera de los dos.
    resumen = f"M {fuertes[0]['magnitud']:.1f} la mayor" if fuertes else ("menos de M 4" if conteo else "ninguno")
    return _bloque("sismos", hechos, fecha=f"{min(anios)} a {max(anios)}" if anios else "",
                   capa=_capa(usgs, ("magnitud", "fecha", "km", "catalogo"))) | {"alrededor_km": km,
                                                                                "resumen": resumen}


async def capa_sismos(conn, zona, km):
    filas = await _filas_sismos(conn, params_alrededor(zona, km), 4)
    return _capa([f for f in filas if f["capa"] == "sismo_usgs"], ("magnitud", "fecha", "km", "catalogo"))


_METODO_SISMOS = ("Epicentros a menos de la distancia elegida del borde de la zona. INEGI y USGS se muestran aparte y "
                  "no se suman: el mismo sismo está en los dos, con magnitudes que difieren unas décimas. USGS solo "
                  "registra desde 2.5. En el plano, los de USGS de 4 o más. Un epicentro lejano puede sentirse más "
                  "que uno cercano: la distancia no es la intensidad.")


# --- Movimientos en masa ---------------------------------------------------------
async def filas_masa(conn, zona):
    cur = await _ex(conn,
        f"WITH {_partida(zona)} SELECT f.tipo, f.clase, f.anio, {zona_comun.dentro('f.geom')} AS dentro,"
        f" {_PUNTO.format(g='f.geom')} FROM fuente_fenomenos_geologicos f WHERE f.capa = 'movimiento_masa'"
        f" AND f.geom && (SELECT cerca FROM zona) AND {_EN_CERCA.format(g='f.geom')}", zona)
    return await cur.fetchall()


async def masa(conn, zona, cerca_m, lugares):
    filas = await filas_masa(conn, zona)
    medida = medida_gente(lugares, filas, cerca_m)
    poblacion = _cerca(medida, f"viven a menos de {_n(cerca_m)} m de un movimiento en masa registrado")
    await _contar(conn, medida, filas, lugares, lambda fs: _cuenta(len(fs), "registro", "registros"))
    if not filas:
        return _bloque("masa", [f"Ningún movimiento en masa registrado dentro de la zona ni a menos de {_n(cerca_m)} m."],
                       medida=medida)
    dentro = [f for f in filas if f["dentro"]]
    hechos = [f"{_cuenta(len(dentro), 'registro', 'registros')} dentro de la zona y {_n(len(filas) - len(dentro))} "
              f"a menos de {_n(cerca_m)} m de su borde. Por tipo: {_por(filas, 'tipo')}."]
    anios = sorted(f["anio"] for f in filas if f["anio"])
    hechos.append(f"{_n(len(anios))} traen año, de {anios[0]} a {anios[-1]}." if anios else
                  "Ninguno trae año: el inventario registra dónde se observó, casi nunca cuándo.")
    return _bloque("masa", hechos, poblacion=poblacion, capa=_capa(filas, ("tipo", "clase", "anio", "dentro")),
                   medida=medida)


# --- Grietas y hundimientos ------------------------------------------------------
async def filas_subsidencia(conn, zona):
    """Líneas (grietas) y puntos. Una línea lleva su punto medio, para contarla por
    municipio, y su GeoJSON, para dibujarla."""
    cur = await _ex(conn,
        f"WITH {_partida(zona)} SELECT f.capa, f.tipo AS causa, f.clase AS intensidad, f.anio,"
        f" {zona_comun.dentro('f.geom')} AS dentro, {_PUNTO.format(g='p.p')},"
        " CASE WHEN f.capa = 'subsidencia_linea' THEN ST_AsGeoJSON(f.geom, 5) END AS gj"
        " FROM fuente_fenomenos_geologicos f CROSS JOIN LATERAL (SELECT CASE WHEN f.capa = 'subsidencia_linea'"
        " THEN ST_LineInterpolatePoint(f.geom, 0.5) ELSE f.geom END AS p) p"
        " WHERE f.capa IN ('subsidencia_linea', 'subsidencia_punto') AND f.geom && (SELECT cerca FROM zona)"
        f" AND {_EN_CERCA.format(g='f.geom')}", zona)
    return await cur.fetchall()


async def _vertices(conn, zona):
    """Las grietas partidas cada 50 m: la gente cerca de una línea se mide contra sus
    vértices, con un error de 25 m o menos."""
    cur = await _ex(conn,
        f"WITH {_partida(zona)} SELECT {_PUNTO.format(g='d.geom')} FROM fuente_fenomenos_geologicos f,"
        " LATERAL ST_DumpPoints(ST_Segmentize(f.geom::geography, 50)::geometry) d"
        " WHERE f.capa = 'subsidencia_linea' AND f.geom && (SELECT cerca FROM zona)"
        f" AND {_EN_CERCA.format(g='f.geom')}", zona)
    return await cur.fetchall()


async def subsidencia(conn, zona, cerca_m, lugares):
    filas = await filas_subsidencia(conn, zona)
    puntos = [f for f in filas if f["capa"] == "subsidencia_punto"] + await _vertices(conn, zona)
    medida = medida_gente(lugares, puntos, cerca_m)
    poblacion = _cerca(medida, f"viven a menos de {_n(cerca_m)} m de una grieta o un hundimiento registrado")
    await _contar(conn, medida, filas, lugares, lambda fs: _cuenta(len(fs), "registro", "registros"))
    if not filas:
        return _bloque("subsidencia", ["Ninguna grieta ni hundimiento registrado dentro de la zona ni a menos de "
                                       f"{_n(cerca_m)} m."], medida=medida)
    hechos = []
    for capa, uno, varios in (("subsidencia_linea", "grieta", "grietas"),
                              ("subsidencia_punto", "punto de hundimiento", "puntos de hundimiento")):
        suyas = [f for f in filas if f["capa"] == capa]
        if suyas:
            dentro = sum(f["dentro"] for f in suyas)
            hechos.append(f"{_cuenta(dentro, uno, varios)} dentro de la zona y {_n(len(suyas) - dentro)} a menos de "
                          f"{_n(cerca_m)} m de su borde. Causa: {_por(suyas, 'causa')}. "
                          f"Intensidad: {_por(suyas, 'intensidad')}.")
    return _bloque("subsidencia", hechos, poblacion=poblacion,
                   capa=_capa_geo(filas, ("capa", "causa", "intensidad", "anio", "dentro")), medida=medida)


# --- Volcanes ----------------------------------------------------------------
_COLUMNAS_VOLCAN = ("f.tipo, f.clase AS condicion, f.atributos->>'NOMBRE' AS nombre, {km} AS km, {punto}"
                    .format(km=_KM.format(g="f.geom"), punto=_PUNTO.format(g="f.geom")))


async def filas_volcanes(conn, zona, km):
    """Los del alrededor y, aunque quede fuera, el activo o durmiente más cercano."""
    params = params_alrededor(zona, km)
    cur = await _ex(conn,
        f"WITH {_alrededor(params)} SELECT {_COLUMNAS_VOLCAN} FROM fuente_fenomenos_geologicos f"
        f" WHERE f.capa = 'volcan' AND {_EN_ALREDEDOR.format(g='f.geom')} ORDER BY 4", params)
    cerca = await cur.fetchall()
    cur = await _ex(conn,
        # Los diez más cercanos al centro y de ellos el más cercano al borde: con una zona
        # de 5,000 km² el orden por centro puede no ser el del borde.
        f"WITH {_alrededor(params)} SELECT * FROM (SELECT {_COLUMNAS_VOLCAN} FROM fuente_fenomenos_geologicos f"
        " WHERE f.capa = 'volcan' AND f.clase IN ('Activo', 'Durmiente')"
        " ORDER BY f.geom <-> (SELECT ST_PointOnSurface(geom) FROM zona) LIMIT 10) v ORDER BY km LIMIT 1", params)
    activo = await cur.fetchone()
    for v in cerca + ([activo] if activo else []):
        v["km"] = round(v["km"], 1)
    return cerca, activo


def _volcan(v) -> str:
    return f"{v['nombre'] or 'sin nombre'} ({(v['tipo'] or 'sin tipo').lower()}, {v['condicion'].lower()})"


async def volcanes(conn, zona, km):
    cerca, activo = await filas_volcanes(conn, zona, km)
    hechos = []
    if activo:
        hechos.append(f"El activo o durmiente más cercano: {_volcan(activo)}, {_km(activo['km'])}.")
    if cerca:
        hechos.append(f"A menos de {km} km: {_cuenta(len(cerca), 'aparato volcánico', 'aparatos volcánicos')} "
                      f"({_por(cerca, 'tipo')}). Condición en el inventario: {_por(cerca, 'condicion', 'sin condición')}.")
        vivos = [v for v in cerca if v["condicion"] in ("Activo", "Durmiente")]
        if vivos:
            hechos.append("Activos o durmientes: " + "; ".join(f"{_volcan(v)}, {_km(v['km'])}" for v in vivos[:6]) + ".")
    else:
        hechos.append(f"Ningún aparato volcánico a menos de {km} km.")
    dibujo = cerca + ([activo] if activo and activo["km"] > km else [])
    resumen = f"activo a {_n(round(activo['km']))} km" if activo else "ninguno activo"
    return _bloque("volcanes", hechos, capa=_capa(dibujo, ("nombre", "tipo", "condicion", "km"))) | {
        "alrededor_km": km, "resumen": resumen}


async def capa_volcanes(conn, zona, km):
    cerca, activo = await filas_volcanes(conn, zona, km)
    return _capa(cerca + ([activo] if activo and activo["km"] > km else []), ("nombre", "tipo", "condicion", "km"))


FICHAS.update({
    "sismos": _ficha("Sismos", "INEGI, Inventario Nacional de Fenómenos Geológicos; USGS, ComCat", "",
                     "punto (epicentro)", _METODO_SISMOS),
    "masa": _ficha("Movimientos en masa", "INEGI, Inventario Nacional de Fenómenos Geológicos", "edición 2023",
                   "punto (lugar observado)", "Deslizamientos, flujos, caídos y reptación que alguien registró, "
                   "no la susceptibilidad de la ladera. Donde nadie midió no hay registro, y eso no quiere decir que no "
                   "pase."),
    "subsidencia": _ficha("Grietas y hundimientos", "INEGI, Inventario Nacional de Fenómenos Geológicos",
                          "edición 2023", "línea (grieta) y punto (hundimiento)",
                          "Grietas y puntos de hundimiento registrados, con la causa y la intensidad que da INEGI. La "
                          "gente cerca de una grieta se mide contra la línea partida cada 50 m."),
    "volcanes": _ficha("Volcanes", "INEGI, Inventario Nacional de Fenómenos Geológicos", "edición 2023",
                       "punto (aparato volcánico)", "Aparatos volcánicos a menos de la distancia elegida, con la "
                       "condición que da el inventario (activo, durmiente, inactivo); la mayoría no la trae. El más "
                       "cercano de los activos o durmientes se busca en todo el país."),
})
