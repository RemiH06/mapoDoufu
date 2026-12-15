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

from mapo_core import accesibilidad, buscador, consultas, metas_calle, riesgos, rubros, zonas
from mapo_core import zona as zona_comun
from mapo_core.metas_validar import MAX_CRITERIOS, PROPORCIONES, ConsultaInvalida, validar  # noqa: F401 (los piden otros)
from mapo_core.osrm_client import OSRMClient

# Destinos por llamada a OSRM desde el punto de la meta, y llamadas a la vez.
LOTE_OSRM = 300
A_LA_VEZ = 4
# Más rápido que esto no va nadie en auto: lo que en línea recta queda más lejos que
# los minutos a esta velocidad no se le pregunta a OSRM.
KMH_TOPE = 110

# De qué fuente sale cada criterio, para que `mapo` arme la cita.
_CITA_SERVICIO = {"centro_salud": "clues", "umf_imss": "clues", "hospital_publico": "clues",
                  "transporte_masivo": "osm", "preescolar_publico": "sep", "primaria_publica": "sep",
                  "secundaria_publica": "sep", "media_superior_publica": "sep"}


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
    corto: str | None = None


# ---------------------------------------------------------------- cifras y textos

# El encabezado de cada proporción en la tabla de lugares.
_CORTO_CENSO = {
    "p_0a5": "De 0 a 5 años", "p_6a11": "De 6 a 11 años", "p_12a17": "De 12 a 17 años", "p_18a24": "De 18 a 24 años",
    "p_60ymas": "60 años o más", "pcon_disc": "Con discapacidad", "psinder": "Sin afiliación",
    "pdesocup": "Desocupada", "pocupada": "Trabaja", "sin_auto": "Sin automóvil", "sin_agua": "Sin agua entubada",
    "sin_internet": "Sin internet", "sin_drenaje": "Sin drenaje",
}


def titulo_corto(c: dict, r: Resultado) -> str:
    """Cómo se llama la columna de un criterio, sin su umbral."""
    if r.corto:
        return r.corto
    return {
        "censo": lambda: _CORTO_CENSO[c["proporcion"]],
        "densidad": lambda: "Densidad",
        "gente": lambda: zonas.INDICADORES[c["indicador"]],
        "servicio": lambda: accesibilidad.SERVICIOS[c["servicio"]].titulo,
        "alcance": lambda: "Al punto",
        "riesgo": lambda: f"Peligros a {_n(c['cerca_m'])} m",
        "calle": lambda: metas_calle.CORTO[c["indicador"]],
    }[c["tipo"]]()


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


def _suma(d: dict | None, variables: str) -> float | None:
    """`"P_0A2+P_3A5"`: la suma, o None si falta cualquiera."""
    partes = [_dato(d, v) for v in variables.split("+")]
    return None if any(p is None for p in partes) else sum(partes)


def personas(lugar: dict) -> int | None:
    v = _dato(lugar.get("d"), "POBTOT")
    return None if v is None else int(v)


# ---------------------------------------------------------------- criterios sin red

def criterio_censo(lugares: list[dict], c: dict) -> Resultado:
    var, den, complemento, frase = PROPORCIONES[c["proporcion"]]

    def pct(d):
        a, b = _suma(d, var), _dato(d, den)
        if a is None or not b:
            return None
        p = 100 * a / b
        return 100 - p if complemento else p

    valores = [pct(u["d"]) for u in lugares]
    umbral, de_zona = c["valor"], c["valor"] is None
    if de_zona:
        pares = [(_suma(u["d"], var), _dato(u["d"], den)) for u in lugares]
        pares = [(a, b) for a, b in pares if a is not None and b]
        suma_b = sum(b for _, b in pares)
        if not suma_b:
            return Resultado([None] * len(lugares), [None] * len(lugares), f"% {frase}", "", {"fuente": "censo"},
                             aviso="la zona no tiene ese dato")
        umbral = 100 * sum(a for a, _ in pares) / suma_b
        umbral = 100 - umbral if complemento else umbral
    umbral = round(umbral, 1)
    texto = f"{_rel(c['op'], _n(umbral, 1) + ' %')} {frase}" + (" (lo de la zona entera)" if de_zona else "")
    metodo = (f"{var.replace('+', ' más ')} entre {den} del censo 2020 por AGEB o del ITER por localidad"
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


def mediana_de_agebs(lugares: list[dict], valores: list[float | None]) -> float:
    """Dónde arranca un criterio de las zonas candidatas que se dejó vacío: la mediana de
    los AGEB, como en `zonas.calcular`."""
    con = [v for u, v in zip(lugares, valores) if v is not None and u["tipo"] == "ageb"]
    return float(np.median(con)) if con else 0


def criterio_gente(lugares: list[dict], c: dict) -> Resultado:
    """El del censo de las zonas candidatas: cuánta gente, no qué parte."""
    valores = [_dato(u["d"], c["indicador"].upper()) for u in lugares]
    de_zona = c["valor"] is None
    umbral = round(mediana_de_agebs(lugares, valores)) if de_zona else c["valor"]
    texto = f"{zonas.INDICADORES[c['indicador']]}: {_rel(c['op'], _n(umbral))}" + (
        " (la mediana de los AGEB)" if de_zona else "")
    metodo = (f"{c['indicador'].upper()} del censo 2020 por AGEB o del ITER por localidad. Lo reservado por INEGI "
              "('*') es sin dato, nunca cero.")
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
    cuantos = "Ningún establecimiento" if c["op"] == "<=" and not c["valor"] else f"{_rel(c['op'], _n(c['valor']))} negocios"
    texto = f"{cuantos} de «{nombre}» a {_n(c['radio_m'])} m"
    metodo = (f"Negocios de DENUE cuyo giro es «{nombre}», contados en un círculo de {_n(c['radio_m'])} m alrededor "
              f"del punto de dentro del AGEB (o de la localidad), también los del otro lado del límite de la zona. "
              f"{_n(len(puntos))} en la zona y alrededor.")
    aviso = "del otro lado del límite hay un estado sin DENUE en Mapo: ahí no se ve la competencia" if sin_denue else None
    return Resultado(valores, [cumple(v, c["op"], c["valor"]) for v in valores], texto, metodo,
                     {"fuente": "denue"}, umbral=c["valor"], aviso=aviso, corto=nombre)


async def criterio_giro(pool: AsyncConnectionPool, osrm: OSRMClient, lugares: list[dict], c: dict) -> Resultado:
    """El de la distancia de las zonas candidatas: minutos en auto al negocio más cercano
    del giro, con los mismos puntos y lo mismo guardado (`zonas.minutos_de_agebs`)."""
    clases = rubros.clases_de(rubro=c["rubro"], sector=c["sector"], solo_publicos=c["solo_publicos"])
    nombre = rubros.rubros()[c["rubro"]].nombre if c["rubro"] else rubros.sectores()[c["sector"]]["nombre"]
    nombre += ", solo sector público" if c["solo_publicos"] else ""
    por_estado: dict[str, set[str]] = {}
    for u in lugares:
        por_estado.setdefault(u["cve_ent"], set()).add(u["cve_mun"])
    minutos: dict[str, float | None] = {}
    avisos = []
    for ent, muns in sorted(por_estado.items()):
        try:
            _, por_ageb, como = await zonas.minutos_de_agebs(pool, osrm, ent, sorted(muns), clases)
        except zonas.DemasiadasZonas as exc:
            raise ConsultaInvalida(str(exc)) from None
        minutos |= {k: m for k, (m, *_) in por_ageb.items()}
        if como == "sin_negocios":
            avisos.append("no hay ninguno con ubicación en el estado: no se puede medir")
        elif como == "linea_recta_aproximada":
            avisos.append("OSRM no respondió: los minutos son en línea recta, no por calle")
    valores = [minutos.get(u["clave"]) if u["tipo"] == "ageb" else None for u in lugares]
    de_zona = c["valor"] is None
    umbral = math.ceil(mediana_de_agebs(lugares, valores)) if de_zona else c["valor"]
    texto = f"«{nombre}» más cercano a {_rel(c['op'], _n(umbral))} minutos en auto" + (
        " (la mediana de los AGEB)" if de_zona else "")
    metodo = ("Como en las zonas candidatas: minutos por calle con OSRM (sin tráfico) desde tres puntos del AGEB donde "
              "vive gente, y cuenta el de en medio. Negocios de DENUE del mismo estado. Las localidades sin AGEB quedan "
              "sin dato.")
    return Resultado(valores, [cumple(v, c["op"], umbral) for v in valores], texto, metodo, {"fuente": "denue"},
                     umbral=umbral, aviso="; ".join(dict.fromkeys(avisos)) or None, corto=nombre)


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
        await cur.execute("SELECT cvegeo, nombre FROM municipios WHERE cvegeo = ANY(%s)",
                          (sorted({u["cve_ent"] + u["cve_mun"] for u in lugares}),))
        municipios = {m["cvegeo"]: m["nombre"] for m in await cur.fetchall()}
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
            elif c["tipo"] == "calle":
                resultados.append(await metas_calle.criterio(conn, lugares, c))
            elif c["tipo"] == "gente":
                resultados.append(criterio_gente(lugares, c))
            elif c["tipo"] == "giro":
                resultados.append(await criterio_giro(pool, osrm, lugares, c))
            else:
                resultados.append(await criterio_competencia(pool, lugares, c, z))

    salida_criterios = []
    for c, r in zip(criterios, resultados):
        salida_criterios.append({
            "id": c["id"], "tipo": c["tipo"], "op": c["op"], "corto": titulo_corto(c, r), "texto": r.texto,
            "metodo": r.metodo, "cita": r.cita,
            "umbral": r.umbral, "aviso": r.aviso, "grupo_etiqueta": r.grupo and r.grupo[1],
            **({"lat": c["lat"], "lon": c["lon"]} if c["tipo"] == "alcance" else {}),
            **resumen(lugares, r)})
    plano = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "geometry": json.loads(u["gj"]),
         "properties": {"c": u["clave"], "t": u["tipo"], "p": personas(u),
                        **({"n": u["nombre"]} if u["nombre"] else {}),
                        "k": {c["id"]: r.cumple[i] for c, r in zip(criterios, resultados)},
                        "v": {c["id"]: _redondo(r.valores[i]) for c, r in zip(criterios, resultados)}}}
        for i, u in enumerate(lugares)]}
    resuelta.pop("geojson", None)
    return {
        "zona": {k: resuelta[k] for k in ("clave", "nombre", "tipo", "estados", "km2") if k in resuelta},
        "total": _cuenta(lugares, list(range(len(lugares)))),
        "agebs": sum(u["tipo"] == "ageb" for u in lugares),
        "municipios": municipios,
        "criterios": salida_criterios,
        "plano": plano,
    }
