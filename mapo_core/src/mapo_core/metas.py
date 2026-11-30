"""Metas guiadas (sesión 29m): criterios por lugar, cada uno por separado. Ver
docs/producto/metas.md.

Una meta es una zona y una lista de criterios ("a 30 minutos o menos en auto del
restaurante", "más gente de 18 a 24 años que en la zona"). Cada lugar de la zona (el
AGEB urbano con censo o, donde no hay AGEB, la localidad del ITER, como en
/accesibilidad y /riesgos) sale con su valor y con sí, no o sin dato en cada criterio.
Nunca un puntaje: la intersección la arma quien consulta, prendiendo y apagando
criterios, y se dice cuánta gente queda fuera por falta de dato.

Todo lo que manda el navegador pasa por `validar`: catálogos cerrados y rangos; nada
se interpola en el SQL.
"""

from __future__ import annotations

import asyncio
import json
import math
import re
from dataclasses import dataclass

import numpy as np
from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool
from scipy.spatial import cKDTree

from mapo_core import accesibilidad, buscador, consultas, riesgos
from mapo_core import zona as zona_comun
from mapo_core.osrm_client import OSRMClient

MAX_CRITERIOS = 6
TIPOS = ("censo", "densidad", "servicio", "alcance", "riesgo", "competencia")
OPS = (">=", "<=", ">", "<")
# Destinos por llamada a OSRM desde el punto de la meta, y llamadas a la vez.
LOTE_OSRM = 300
A_LA_VEZ = 4
# Más rápido que esto no va nadie en auto: lo que en línea recta queda más lejos que
# los minutos a esta velocidad no se le pregunta a OSRM.
KMH_TOPE = 110
RADIOS_M = (250, 500, 1_000, 2_000, 5_000)

# Proporciones del censo (por AGEB) y del ITER (por localidad): las variables se
# llaman igual en los dos. `complemento` es "no tiene": 100 menos la proporción.
PROPORCIONES = {
    "p_18a24": ("P_18A24", "POBTOT", False, "de la gente tiene de 18 a 24 años"),
    "p_60ymas": ("P_60YMAS", "POBTOT", False, "de la gente tiene 60 años o más"),
    "pcon_disc": ("PCON_DISC", "POBTOT", False, "de la gente tiene alguna discapacidad"),
    "psinder": ("PSINDER", "POBTOT", False, "de la gente no está afiliada a ningún servicio de salud"),
    "pdesocup": ("PDESOCUP", "PEA", False, "de la población económicamente activa está desocupada"),
    "pocupada": ("POCUPADA", "P_12YMAS", False, "de la gente de 12 años o más trabaja"),
    "sin_auto": ("VPH_AUTOM", "TVIVPARHAB", True, "de las viviendas habitadas no tiene automóvil"),
    "sin_agua": ("VPH_AGUAFV", "TVIVPARHAB", False, "de las viviendas habitadas no tiene agua entubada"),
}

# De qué fuente sale cada criterio, para que `mapo` arme la cita.
_CITA_SERVICIO = {"centro_salud": "clues", "umf_imss": "clues", "hospital_publico": "clues",
                  "transporte_masivo": "osm"}


class ConsultaInvalida(ValueError):
    pass


@dataclass
class Resultado:
    """Lo de un criterio: valor y sí/no/None por lugar, y lo que se dice de él."""
    valores: list[float | None]
    cumple: list[bool | None]
    texto: str
    metodo: str
    cita: dict
    umbral: float | None = None
    aviso: str | None = None
    grupo: tuple[str, str] | None = None


# ---------------------------------------------------------------- validación

def _numero(c: dict, clave: str, minimo: float, maximo: float) -> float:
    v = c.get(clave)
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) or not minimo <= v <= maximo:
        raise ConsultaInvalida(f"{clave} va de {minimo:g} a {maximo:g}")
    return float(v)


def validar(criterios: list[dict]) -> list[dict]:
    """Los criterios como los entiende `evaluar`, o ConsultaInvalida."""
    if not 1 <= len(criterios) <= MAX_CRITERIOS:
        raise ConsultaInvalida(f"de 1 a {MAX_CRITERIOS} criterios")
    salida, ids = [], set()
    for c in criterios:
        cid, tipo, op = c.get("id"), c.get("tipo"), c.get("op", ">=")
        if not isinstance(cid, str) or not re.fullmatch(r"[a-z_]{1,20}", cid) or cid in ids:
            raise ConsultaInvalida("cada criterio lleva un id distinto de letras minúsculas")
        ids.add(cid)
        if tipo not in TIPOS:
            raise ConsultaInvalida(f"tipo es uno de {', '.join(TIPOS)}")
        if op not in OPS:
            raise ConsultaInvalida(f"op es uno de {' '.join(OPS)}")
        v = {"id": cid, "tipo": tipo, "op": op}
        if tipo == "censo":
            if c.get("proporcion") not in PROPORCIONES:
                raise ConsultaInvalida(f"proporcion es una de {', '.join(PROPORCIONES)}")
            v["proporcion"] = c["proporcion"]
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", 0, 100)
        elif tipo == "densidad":
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", 0, 200_000)
        elif tipo == "servicio":
            if c.get("servicio") not in accesibilidad.SERVICIOS:
                raise ConsultaInvalida("servicio desconocido")
            s = accesibilidad.SERVICIOS[c["servicio"]]
            modo = c.get("modo", "pie")
            if modo not in s.modos:
                raise ConsultaInvalida(f"{s.titulo} se calcula {', '.join(accesibilidad.MODOS[m] for m in s.modos)}")
            v |= {"servicio": c["servicio"], "modo": modo, "valor": _numero(c, "valor", 1, accesibilidad.MAX_MINUTOS)}
        elif tipo == "alcance":
            modo = c.get("modo", "auto")
            if modo not in ("auto", "recta"):
                raise ConsultaInvalida("el alcance es en auto o en línea recta")
            v |= {"modo": modo, "lat": _numero(c, "lat", 14, 33.5), "lon": _numero(c, "lon", -119, -85),
                  "valor": _numero(c, "valor", 1, 120) if modo == "auto" else _numero(c, "valor", 0.1, 100),
                  "punto": _nombre_punto(c.get("punto"))}
        elif tipo == "riesgo":
            peligros = c.get("peligros")
            if not isinstance(peligros, list) or not peligros or not set(peligros) <= set(riesgos.PELIGROS_CERCA):
                raise ConsultaInvalida(f"peligros es una lista de {', '.join(riesgos.PELIGROS_CERCA)}")
            if c.get("cerca_m") not in riesgos.CERCAS_M:
                raise ConsultaInvalida(f"cerca_m es uno de {riesgos.CERCAS_M}")
            v |= {"peligros": list(dict.fromkeys(peligros)), "cerca_m": c["cerca_m"]}
        else:
            giro = c.get("giro")
            if not isinstance(giro, str) or not 1 <= len(giro.strip()) <= 60:
                raise ConsultaInvalida("el giro es un texto de hasta 60 caracteres")
            if c.get("radio_m") not in RADIOS_M:
                raise ConsultaInvalida(f"radio_m es uno de {RADIOS_M}")
            v |= {"giro": giro.strip(), "radio_m": c["radio_m"], "valor": _numero(c, "valor", 0, 10_000)}
        salida.append(v)
    return salida


def _nombre_punto(nombre) -> str:
    # Lo pone la plantilla ("del restaurante"); se recorta y se limpia por si acaso.
    if not isinstance(nombre, str) or not nombre.strip():
        return "del punto"
    return re.sub(r"[^\w\s.,áéíóúüñÁÉÍÓÚÜÑ-]", "", nombre.strip())[:40]


# ---------------------------------------------------------------- cifras y textos

def _n(x: float, decimales: int = 0) -> str:
    return f"{x:,.{decimales}f}"


def _rel(op: str, valor: str) -> str:
    return {"<=": f"{valor} o menos", ">=": f"{valor} o más", ">": f"más de {valor}", "<": f"menos de {valor}"}[op]


def cumple(v: float | None, op: str, u: float) -> bool | None:
    if v is None:
        return None
    return {"<=": v <= u, ">=": v >= u, ">": v > u, "<": v < u}[op]


def _dato(d: dict | None, clave: str) -> float | None:
    """Un valor del censo o del ITER. INEGI pone '*' en lo reservado y 'N/D' en lo que no
    aplica: los dos son None, nunca cero."""
    v = (d or {}).get(clave)
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return float(v)
    if isinstance(v, str) and re.fullmatch(r"[0-9]+(\.[0-9]+)?", v):
        return float(v)
    return None


def personas(lugar: dict) -> int | None:
    v = _dato(lugar.get("d"), "POBTOT")
    return None if v is None else int(v)


# ---------------------------------------------------------------- criterios sin red

def criterio_censo(lugares: list[dict], c: dict) -> Resultado:
    var, den, complemento, frase = PROPORCIONES[c["proporcion"]]

    def pct(d):
        a, b = _dato(d, var), _dato(d, den)
        if a is None or not b:
            return None
        p = 100 * a / b
        return 100 - p if complemento else p

    valores = [pct(u["d"]) for u in lugares]
    umbral, de_zona = c["valor"], c["valor"] is None
    if de_zona:
        pares = [(_dato(u["d"], var), _dato(u["d"], den)) for u in lugares]
        pares = [(a, b) for a, b in pares if a is not None and b]
        suma_b = sum(b for _, b in pares)
        if not suma_b:
            return Resultado([None] * len(lugares), [None] * len(lugares), f"% {frase}", "", {"fuente": "censo"},
                             aviso="la zona no tiene ese dato")
        umbral = 100 * sum(a for a, _ in pares) / suma_b
        umbral = 100 - umbral if complemento else umbral
    umbral = round(umbral, 1)
    texto = f"{_rel(c['op'], _n(umbral, 1) + ' %')} {frase}" + (" (lo de la zona entera)" if de_zona else "")
    metodo = (f"{var} entre {den} del censo 2020 por AGEB o del ITER por localidad"
              + (", y 100 menos eso" if complemento else "")
              + ". Lo reservado por INEGI ('*') es sin dato, nunca cero."
              + (" La zona entera es la suma de sus lugares con dato." if de_zona else ""))
    return Resultado(valores, [cumple(v, c["op"], umbral) for v in valores], texto[0].upper() + texto[1:],
                     metodo, {"fuente": "censo"}, umbral=umbral)


def criterio_densidad(lugares: list[dict], c: dict) -> Resultado:
    def densidad(u):
        p = _dato(u["d"], "POBTOT")
        return None if p is None or not u.get("km2") else p / u["km2"]

    valores = [densidad(u) for u in lugares]
    umbral, de_zona = c["valor"], c["valor"] is None
    if de_zona:
        con = [(p, u["km2"]) for u in lugares if u.get("km2") and (p := _dato(u["d"], "POBTOT")) is not None]
        area = sum(k for _, k in con)
        if not area:
            return Resultado([None] * len(lugares), [None] * len(lugares), "Personas por km²", "",
                             {"fuente": "censo"}, aviso="la zona no tiene AGEB con censo")
        umbral = sum(p for p, _ in con) / area
    umbral = round(umbral)
    texto = f"{_rel(c['op'], _n(umbral))} personas por km² en su AGEB" + (
        " (la de los AGEB de la zona juntos)" if de_zona else "")
    metodo = ("Población total del censo 2020 entre el área del AGEB. Una localidad sin AGEB no tiene área en el "
              "censo: queda sin dato.")
    return Resultado(valores, [cumple(v, c["op"], umbral) for v in valores], texto, metodo, {"fuente": "censo"},
                     umbral=umbral)


def _ecef(puntos: list[dict]) -> np.ndarray:
    return riesgos._ecef(puntos)


def contar_cerca(lugares: list[dict], puntos: list[dict], radio_m: float) -> list[int]:
    """Cuántos `puntos` hay a `radio_m` metros o menos de cada lugar."""
    if not lugares:
        return []
    if not puntos:
        return [0] * len(lugares)
    arbol = cKDTree(_ecef(puntos))
    return [len(x) for x in arbol.query_ball_point(_ecef(lugares), r=radio_m + 0.001)]


def distancia_recta_km(lugares: list[dict], lat: float, lon: float) -> list[float]:
    origen = _ecef([{"lat": lat, "lon": lon}])[0]
    return (np.linalg.norm(_ecef(lugares) - origen, axis=1) / 1000).tolist() if lugares else []


# ---------------------------------------------------------------- criterios con base o red

async def criterio_servicio(cur, lugares: list[dict], c: dict, estados: list[str]) -> Resultado:
    s = accesibilidad.SERVICIOS[c["servicio"]]
    modo = c["modo"]
    de_lugares = sorted({(u["cve_ent"], u["cve_mun"]) for u in lugares})
    await cur.execute(
        """SELECT clave, minutos FROM accesibilidad_minutos
           WHERE (cve_ent, cve_mun) IN (SELECT * FROM unnest(%(e)s::text[], %(m)s::text[]))
             AND servicio = %(s)s AND modo = %(modo)s AND clave = ANY(%(claves)s)""",
        {"e": [e for e, _ in de_lugares], "m": [m for _, m in de_lugares], "s": s.clave, "modo": modo,
         "claves": [u["clave"] for u in lugares]})
    minutos = {r["clave"]: r["minutos"] for r in await cur.fetchall()}
    await cur.execute(
        """SELECT cve_ent, fuente, red, actualizado::date::text AS calculado FROM accesibilidad_cargas
           WHERE cve_ent = ANY(%(es)s) AND servicio = %(s)s AND modo = %(modo)s""",
        {"es": estados, "s": s.clave, "modo": modo})
    cargas = {r["cve_ent"]: r for r in await cur.fetchall()}
    cubiertos = None
    cita: dict = {"fuente": _CITA_SERVICIO.get(s.clave, "denue")}
    if s.solo_cobertura:
        await cur.execute(
            """SELECT DISTINCT cve_ent || cve_mun AS mun FROM transporte_paradas WHERE feed <> 'osm'
               AND (cve_ent, cve_mun) IN (SELECT * FROM unnest(%(e)s::text[], %(m)s::text[]))""",
            {"e": [e for e, _ in de_lugares], "m": [m for _, m in de_lugares]})
        cubiertos = {r["mun"] for r in await cur.fetchall()}
        await cur.execute(
            """SELECT DISTINCT f.feed, f.titulo, f.productor, f.pagina, f.licencia, f.fecha_ref::text AS fecha_ref
               FROM transporte_feeds f JOIN transporte_paradas p USING (feed)
               WHERE p.cve_ent = ANY(%(es)s) AND f.feed <> 'osm' ORDER BY f.feed""", {"es": estados})
        cita = {"fuente": "gtfs", "feeds": await cur.fetchall()}

    def valor(u):
        if u["cve_ent"] not in cargas or (s.solo_agebs and u["tipo"] != "ageb"):
            return None
        if cubiertos is not None and u["cve_ent"] + u["cve_mun"] not in cubiertos:
            return None
        return minutos.get(u["clave"])

    valores = [valor(u) for u in lugares]
    texto = f"{s.titulo}: {_rel(c['op'], _n(c['valor']) + ' min')} {accesibilidad.MODOS[modo]}"
    aviso = None
    if not cargas:
        aviso = "no está calculado en los estados de la zona"
    elif cubiertos is not None and not cubiertos:
        aviso = "ningún municipio de la zona tiene GTFS"
    una = next(iter(cargas.values()), None)
    metodo = accesibilidad.metodo(s, modo) + (f" Calculado el {una['calculado']}." if una else "")
    return Resultado(valores, [cumple(v, c["op"], c["valor"]) for v in valores], texto, metodo,
                     {**cita, "red": una and una["red"], "calculado": una and una["calculado"], "modo": modo},
                     umbral=c["valor"], aviso=aviso,
                     grupo=(s.grupo, s.grupo_etiqueta) if s.grupo != "POBTOT" else None)


async def minutos_desde(osrm: OSRMClient, lat: float, lon: float, lugares: list[dict],
                        tope_min: float) -> list[float | None] | None:
    """Minutos en auto del punto a cada lugar. Lo que en línea recta ya queda más lejos
    de lo que se recorre en `tope_min` a KMH_TOPE no se le pregunta a OSRM (es
    `math.inf`: seguro más lejos). None si OSRM no responde."""
    recta = distancia_recta_km(lugares, lat, lon)
    tope_km = tope_min / 60 * KMH_TOPE
    pedir = [i for i, km in enumerate(recta) if km <= tope_km]
    salida: list[float | None] = [math.inf] * len(lugares)
    limite = asyncio.Semaphore(A_LA_VEZ)

    async def lote(indices):
        async with limite:
            return indices, await osrm.duraciones_matriz(
                [(lat, lon)], [(lugares[i]["lat"], lugares[i]["lon"]) for i in indices],
                acercamiento_kmh=accesibilidad.ACERCAMIENTO_KMH)

    for indices, matriz in await asyncio.gather(*(lote(pedir[i:i + LOTE_OSRM])
                                                   for i in range(0, len(pedir), LOTE_OSRM))):
        if matriz is None:
            return None
        for i, m in zip(indices, matriz[0]):
            salida[i] = m
    return salida


async def criterio_alcance(osrm: OSRMClient, lugares: list[dict], c: dict) -> Resultado:
    if c["modo"] == "recta":
        valores = distancia_recta_km(lugares, c["lat"], c["lon"])
        texto = f"A {_rel(c['op'], _n(c['valor'], 1) + ' km')} en línea recta {c['punto']}"
        metodo = "Distancia en línea recta del punto de dentro del AGEB (o de la localidad) al punto elegido."
        return Resultado([round(v, 2) for v in valores], [cumple(v, c["op"], c["valor"]) for v in valores],
                         texto, metodo, {"fuente": "censo"}, umbral=c["valor"])
    texto = f"A {_rel(c['op'], _n(c['valor']) + ' min')} en auto {c['punto']}"
    minutos = await minutos_desde(osrm, c["lat"], c["lon"], lugares, c["valor"])
    metodo = (f"Minutos en auto por calle con OSRM (sin tráfico) del punto elegido al punto de dentro de cada AGEB o "
              f"localidad; el tramo de cada punto al camino se suma a {accesibilidad.ACERCAMIENTO_KMH:.0f} km/h. "
              f"Lo que en línea recta queda a más de lo que se recorre a {KMH_TOPE} km/h no se calcula: es más lejos.")
    cita = {"fuente": "osm", "red": accesibilidad.RED["auto"], "modo": "auto"}
    if minutos is None:
        return Resultado([None] * len(lugares), [None] * len(lugares), texto, metodo, cita, umbral=c["valor"],
                         aviso="OSRM no respondió: no se puede decir quién queda cerca")
    valores = [None if m is None else (None if math.isinf(m) else m) for m in minutos]
    # Seguro más lejos: no se sabe cuánto, pero sí de qué lado del umbral queda.
    si_no = [None if m is None else cumple(m, c["op"], c["valor"]) for m in minutos]
    return Resultado(valores, si_no, texto, metodo, cita, umbral=c["valor"])


_TITULO_CERCA = {
    "agua_superficial": "un sitio de agua superficial en rojo",
    "agua_subterranea": "un pozo de la red en rojo",
    "descargas": "una descarga de aguas residuales con permiso",
    "retc": "un establecimiento que reportó al RETC",
    "fuego": "un foco de calor de {anio}",
}


async def criterio_riesgo(conn, lugares: list[dict], c: dict, z: dict) -> Resultado:
    zona = await riesgos.preparar(conn, z, c["cerca_m"])
    puntos, anio = [], None
    for clave in c["peligros"]:
        puntos += await riesgos.puntos_cerca(conn, zona, clave)
        if clave == "fuego":
            anio = await riesgos._anio_fuego(conn)
    cerca = contar_cerca(lugares, puntos, c["cerca_m"])
    que = [_TITULO_CERCA[p].format(anio=anio or "") for p in c["peligros"]]
    que = que[0] if len(que) == 1 else ", ".join(que[:-1]) + " o " + que[-1]
    # "Cerca" es tener al menos uno a esa distancia (op >= o >); con < o <=, ninguno.
    lejos = c["op"] in ("<", "<=")
    texto = f"A más de {_n(c['cerca_m'])} m de {que}" if lejos else f"A {_n(c['cerca_m'])} m o menos de {que}"
    metodo = ("Del punto de dentro del AGEB (o de la localidad), como en /riesgos: cercanía no dice causa. "
              f"{_n(len(puntos))} puntos en la zona y a {_n(c['cerca_m'])} m de su borde.")
    valores = [float(n) for n in cerca]
    return Resultado(valores, [cumple(v, "<" if lejos else ">", 0.5) for v in valores], texto, metodo,
                     {"fuente": "riesgos", "peligros": c["peligros"]}, umbral=c["cerca_m"])


async def criterio_competencia(pool: AsyncConnectionPool, lugares: list[dict], c: dict, z: dict) -> Resultado:
    clases, filtro = buscador.giro_tecnico(c["giro"])
    patron = c["giro"] if clases is None else None
    negocios, sin_denue = await consultas.negocios_de_zona(pool, z, patron=patron, clases=clases,
                                                           margen_m=max(c["radio_m"], 1_000))
    puntos = [{"lat": n.lat, "lon": n.lon} for n in negocios]
    valores = [float(n) for n in contar_cerca(lugares, puntos, c["radio_m"])]
    nombre = filtro or c["giro"]
    texto = f"{_rel(c['op'], _n(c['valor']))} negocios de «{nombre}» a {_n(c['radio_m'])} m"
    metodo = (f"Negocios de DENUE cuyo giro es «{nombre}», contados en un círculo de {_n(c['radio_m'])} m alrededor "
              f"del punto de dentro del AGEB (o de la localidad), también los del otro lado del límite de la zona. "
              f"{_n(len(puntos))} en la zona y alrededor.")
    aviso = "del otro lado del límite hay un estado sin DENUE en Mapo: ahí no se ve la competencia" if sin_denue else None
    return Resultado(valores, [cumple(v, c["op"], c["valor"]) for v in valores], texto, metodo,
                     {"fuente": "denue"}, umbral=c["valor"], aviso=aviso)


# ---------------------------------------------------------------- todo junto

def _cuenta(lugares: list[dict], idx: list[int], grupo: str | None = None) -> dict:
    p = [personas(lugares[i]) for i in idx]
    salida = {"lugares": len(idx), "personas": sum(x for x in p if x is not None),
              "reservados": sum(x is None for x in p)}
    if grupo:
        salida["grupo"] = int(sum(v for i in idx if (v := _dato(lugares[i]["d"], grupo)) is not None))
    return salida


def resumen(lugares: list[dict], r: Resultado) -> dict:
    """Cuántos lugares y cuánta gente cumple, no cumple y no tiene el dato."""
    g = r.grupo[0] if r.grupo else None
    por = {k: [i for i, x in enumerate(r.cumple) if x is v] for k, v in (("si", True), ("no", False), ("sin_dato", None))}
    return {k: _cuenta(lugares, idx, g) for k, idx in por.items()}


def _redondo(v: float | None) -> float | None:
    return None if v is None else round(v, 2)


async def evaluar(pool: AsyncConnectionPool, osrm: OSRMClient, z: dict, criterios: list[dict]) -> dict | None:
    """Cada criterio sobre los lugares de la zona `z` (ya validada). None si no toca nada."""
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
        if resuelta is None or not resuelta["estados"]:
            return None
        if motivo := zona_comun.demasiado_grande(resuelta["km2"]):
            raise ConsultaInvalida(motivo)
        cur = conn.cursor(row_factory=dict_row)
        tolerancia = 0.0001 if resuelta["km2"] < 5_000 else 0.0004
        lugares = await accesibilidad.lugares_de_zona(cur, z, tolerancia)
        resultados: list[Resultado] = []
        for c in criterios:
            if c["tipo"] == "censo":
                resultados.append(criterio_censo(lugares, c))
            elif c["tipo"] == "densidad":
                resultados.append(criterio_densidad(lugares, c))
            elif c["tipo"] == "servicio":
                resultados.append(await criterio_servicio(cur, lugares, c, resuelta["estados"]))
            elif c["tipo"] == "riesgo":
                resultados.append(await criterio_riesgo(conn, lugares, c, z))
            elif c["tipo"] == "alcance":
                resultados.append(await criterio_alcance(osrm, lugares, c))
            else:
                resultados.append(await criterio_competencia(pool, lugares, c, z))

    salida_criterios = []
    for c, r in zip(criterios, resultados):
        salida_criterios.append({
            "id": c["id"], "tipo": c["tipo"], "texto": r.texto, "metodo": r.metodo, "cita": r.cita,
            "umbral": r.umbral, "aviso": r.aviso, "grupo_etiqueta": r.grupo and r.grupo[1],
            **({"lat": c["lat"], "lon": c["lon"]} if c["tipo"] == "alcance" else {}),
            **resumen(lugares, r)})
    plano = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "geometry": json.loads(u["gj"]),
         "properties": {"c": u["clave"], "t": u["tipo"], "p": personas(u),
                        "k": {c["id"]: r.cumple[i] for c, r in zip(criterios, resultados)},
                        "v": {c["id"]: _redondo(r.valores[i]) for c, r in zip(criterios, resultados)}}}
        for i, u in enumerate(lugares)]}
    resuelta.pop("geojson", None)
    return {
        "zona": {k: resuelta[k] for k in ("clave", "nombre", "tipo", "estados", "km2") if k in resuelta},
        "total": _cuenta(lugares, list(range(len(lugares)))),
        "agebs": sum(u["tipo"] == "ageb" for u in lugares),
        "criterios": salida_criterios,
        "plano": plano,
    }
