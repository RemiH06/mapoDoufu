"""ERA5 en el papel "Clima y ambiente" de /perfil (docs/producto/perfil.md): el
climograma, la tira de años, el viento por hora y el sesgo de la lluvia medido contra
la normal del SINA por estado (docs/fuentes/era5.md).

ERA5 se cargó por estado y por municipio (10 estados). La zona usa sus municipios si
todos tienen dato; si no, sus estados. Nunca se mezclan los dos niveles."""

import math
from datetime import UTC, datetime
from statistics import mean
from zoneinfo import ZoneInfo

from mapo_core.perfil import filas_de
from mapo_core.zona import normalizar

MESES = ("enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
         "septiembre", "octubre", "noviembre", "diciembre")
# La normal 1991-2020 del SINA contra los años de ERA5 que caen en ella.
NORMAL = (1995, 2020)
# Hora local de la mayor parte de cada estado (sin horario de verano desde 2022).
_UTC = {"02": -8, "03": -7, "25": -7, "26": -7, "18": -7, "23": -5}
RUMBOS = ("del norte", "del noreste", "del este", "del sureste", "del sur", "del suroeste",
          "del oeste", "del noroeste")


async def fuente(conn, tipo: str, muns: list[str], estados: list[str]) -> dict:
    """De dónde sale el ERA5 de la zona: `{"nivel", "claves"}`."""
    if tipo != "estado" and muns:
        filas = await filas_de(conn, "SELECT count(DISTINCT clave) AS n FROM fuente_era5_mensual"
                               " WHERE nivel = 'municipio' AND clave = ANY(%(m)s)", {"m": muns})
        if filas[0]["n"] == len(muns):
            return {"nivel": "municipio", "claves": muns}
    return {"nivel": "estado", "claves": estados}


def _rumbo(grados: float) -> str:
    return RUMBOS[round(grados / 45) % 8]


def direccion(u: float, v: float) -> float:
    """De dónde viene el viento, en grados desde el norte (convención meteorológica)."""
    return round(math.degrees(math.atan2(-u, -v)) % 360)


async def mensual(conn, f: dict) -> dict | None:
    filas = await filas_de(conn, """
        SELECT variable, anio, mes, avg(valor) AS valor FROM fuente_era5_mensual
        WHERE nivel = %(n)s AND clave = ANY(%(c)s) AND variable IN ('temperatura', 'precipitacion')
        GROUP BY 1, 2, 3""", {"n": f["nivel"], "c": f["claves"]})
    if not filas:
        return None
    por = {}
    for r in filas:
        if r["valor"] is not None:
            por.setdefault(r["variable"], {}).setdefault(r["anio"], {})[r["mes"]] = r["valor"]
    temp, lluvia = por.get("temperatura", {}), por.get("precipitacion", {})
    # Solo años completos: un año con meses de menos no es un año más seco.
    completos = sorted(a for a in temp if len(temp[a]) == 12 and len(lluvia.get(a, {})) == 12)
    if not completos:
        return None
    meses = [{"mes": m, "temperatura": round(mean(temp[a][m] for a in completos), 1),
              "precipitacion": round(mean(lluvia[a][m] for a in completos))} for m in range(1, 13)]
    anios = [{"anio": a, "temperatura": round(mean(temp[a].values()), 2),
              "precipitacion": round(sum(lluvia[a].values()))} for a in completos]
    t_media = mean(x["temperatura"] for x in anios)
    p_media = mean(x["precipitacion"] for x in anios)
    for x in anios:
        x["dif_temperatura"] = round(x["temperatura"] - t_media, 2)
        x["dif_precipitacion"] = round(100 * (x["precipitacion"] / p_media - 1)) if p_media else None
    calido = max(anios, key=lambda x: x["temperatura"])
    seco = min(anios, key=lambda x: x["precipitacion"])
    return {
        "desde": completos[0], "hasta": completos[-1], "meses": meses, "anios": anios,
        "temperatura_media": round(t_media, 1), "precipitacion_anual": round(p_media),
        "hechos": [
            f"Temperatura media de {completos[0]} a {completos[-1]}: {t_media:.1f} °C; lluvia de"
            f" {round(p_media):,} mm al año.",
            f"El año más cálido, {calido['anio']} ({calido['dif_temperatura']:+.1f} °C); el más seco,"
            f" {seco['anio']} ({seco['dif_precipitacion']} % de la lluvia de siempre).",
        ],
    }


async def sesgo(conn, estados: list[str]) -> list[dict]:
    """La lluvia de ERA5 de cada estado contra su normal 1991-2020 del SINA (sus años
    1995 a 2020). Una razón por estado, nunca una corrección: el sesgo tiene forma."""
    ents = await filas_de(conn, "SELECT cve_ent, nombre FROM entidades WHERE cve_ent = ANY(%(e)s)", {"e": estados})
    normales = await filas_de(conn, "SELECT clave, valor FROM fuente_sina WHERE tema = 'precipitacion_normal'"
                              " AND nivel = 'estado' AND variable = 'anual'")
    era5 = {r["clave"]: r["mm"] for r in await filas_de(conn, """
        SELECT clave, sum(valor) / count(DISTINCT anio) AS mm FROM fuente_era5_mensual
        WHERE nivel = 'estado' AND clave = ANY(%(e)s) AND variable = 'precipitacion'
          AND anio BETWEEN %(a)s AND %(b)s GROUP BY 1""", {"e": estados, "a": NORMAL[0], "b": NORMAL[1]})}
    salida = []
    for e in sorted(ents, key=lambda r: r["cve_ent"]):
        nombre = normalizar(e["nombre"])
        # "Baja California" no debe ganarle a "Baja California Sur": primero el exacto.
        normal = next((n for n in normales if normalizar(n["clave"]) == nombre), None) or next(
            (n for n in normales if nombre.startswith(normalizar(n["clave"]))), None)
        if normal and normal["valor"] and e["cve_ent"] in era5:
            salida.append({"cve_ent": e["cve_ent"], "estado": e["nombre"], "normal_mm": round(normal["valor"]),
                           "era5_mm": round(era5[e["cve_ent"]]), "razon": round(era5[e["cve_ent"]] / normal["valor"], 2)})
    return salida


def _por_hora(filas: list[dict], desfase: int) -> list[list[dict | None]]:
    comp = {}
    for r in filas:
        comp.setdefault((r["mes"], (r["hora_utc"] + desfase) % 24), {})[r["variable"]] = r["valor"]
    tabla = []
    for mes in range(1, 13):
        renglon = []
        for hora in range(24):
            c = comp.get((mes, hora), {})
            if "viento_u" in c and "viento_v" in c:
                u, v = c["viento_u"], c["viento_v"]
                renglon.append({"de": direccion(u, v), "ms": round(math.hypot(u, v), 1)})
            else:
                renglon.append(None)
        tabla.append(renglon)
    return tabla


async def viento(conn, f: dict, estados: list[str]) -> dict | None:
    filas = await filas_de(conn, """
        SELECT variable, mes, hora_utc, avg(valor) AS valor, min(anios) AS anios FROM fuente_era5_hora
        WHERE nivel = %(n)s AND clave = ANY(%(c)s) AND variable IN ('viento_u', 'viento_v')
        GROUP BY 1, 2, 3""", {"n": f["nivel"], "c": f["claves"]})
    if not filas:
        return None
    desfase = _UTC.get(estados[0], -6) if estados else -6
    tabla = _por_hora(filas, desfase)
    hechos = []
    for mes in (1, 4, 7, 10):
        horas = [(h, c) for h, c in enumerate(tabla[mes - 1]) if c]
        if horas:
            h, c = max(horas, key=lambda x: x[1]["ms"])
            hechos.append(f"En {MESES[mes - 1]}, el más fuerte a las {h} h: {_rumbo(c['de'])}, a {c['ms']} m/s o más.")
    return {"horas": tabla, "utc": desfase, "anios": min(r["anios"] for r in filas), "hechos": hechos}


# Las seis horas de la sombra y de los edificios en 3D (scripts/caminabilidad/edificios.py,
# assets/js/sol.js): 21 de junio y de diciembre de 2025 a las 9, 12 y 15 h, hora local con el
# horario de verano de la frontera. Por estado y, en Juárez, por municipio.
_ZONAS = {"02": "America/Tijuana", "03": "America/Mazatlan", "18": "America/Mazatlan",
          "25": "America/Mazatlan", "26": "America/Hermosillo", "23": "America/Cancun"}
_ZONAS_MUN = {"08037": "America/Ciudad_Juarez"}
# Las dos temporadas del 3D de /mapa y sus llaves: "dic_09" (mes y hora local, el día 21).
TEMPORADAS = ((6, "jun"), (12, "dic"))


def zona_horaria(estados: list[str], muns: list[str]) -> str:
    return next((_ZONAS_MUN[m] for m in muns if m in _ZONAS_MUN), None) or         _ZONAS.get(estados[0] if estados else "", "America/Mexico_City")


async def clima_hora(conn, f: dict, zona: str) -> dict | None:
    """El viento a 10 m (de dónde viene y a qué velocidad), la temperatura a 2 m y la nubosidad
    total (% del cielo) de junio y diciembre a cada hora local del día 21 (con el horario de
    verano de la frontera), promedio de los años de ERA5 para ese mes y esa hora UTC. Lo que
    falta no se escribe."""
    filas = await filas_de(conn, """
        SELECT variable, mes, hora_utc, avg(valor) AS valor, min(anios) AS anios FROM fuente_era5_hora
        WHERE nivel = %(n)s AND clave = ANY(%(c)s) AND variable IN ('viento_u', 'viento_v', 'temperatura', 'nubes')
          AND mes IN (6, 12)
        GROUP BY 1, 2, 3""", {"n": f["nivel"], "c": f["claves"]})
    comp = {}
    for r in filas:
        comp.setdefault((r["mes"], r["hora_utc"]), {})[r["variable"]] = r["valor"]
    horas = {}
    for mes, nombre in TEMPORADAS:
        for h in range(24):
            utc = datetime(2025, mes, 21, h, tzinfo=ZoneInfo(zona)).astimezone(UTC)
            c = comp.get((utc.month, utc.hour), {})
            hora = {}
            if "viento_u" in c and "viento_v" in c:
                de = direccion(c["viento_u"], c["viento_v"])
                hora |= {"de": de, "rumbo": _rumbo(de), "ms": round(math.hypot(c["viento_u"], c["viento_v"]), 1)}
            if "temperatura" in c:
                hora["t"] = round(c["temperatura"], 1)
            if "nubes" in c:
                hora["nubes"] = round(c["nubes"])
            if hora:
                horas[f"{nombre}_{h:02d}"] = hora
    if not horas:
        return None
    return {"horas": horas, "nivel": f["nivel"], "anios": min(r["anios"] for r in filas)}


async def temperatura_hora(conn, f: dict, estados: list[str]) -> dict | None:
    """La temperatura de cada mes a cada hora local, promedio de los años (ERA5, 28 km)."""
    filas = await filas_de(conn, """
        SELECT mes, hora_utc, avg(valor) AS valor, min(anios) AS anios FROM fuente_era5_hora
        WHERE nivel = %(n)s AND clave = ANY(%(c)s) AND variable = 'temperatura'
        GROUP BY 1, 2""", {"n": f["nivel"], "c": f["claves"]})
    if not filas:
        return None
    desfase = _UTC.get(estados[0], -6) if estados else -6
    valores = {(r["mes"], (r["hora_utc"] + desfase) % 24): r["valor"] for r in filas}
    tabla = [[round(valores[(m, h)], 1) if (m, h) in valores else None for h in range(24)] for m in range(1, 13)]
    todas = [v for fila in tabla for v in fila if v is not None]
    hechos = []
    for mes in (1, 5, 7):
        fila = [(h, v) for h, v in enumerate(tabla[mes - 1]) if v is not None]
        if fila:
            (h_min, v_min), (h_max, v_max) = min(fila, key=lambda x: x[1]), max(fila, key=lambda x: x[1])
            hechos.append(f"En {MESES[mes - 1]}, de {v_min:.0f} °C a las {h_min} h a {v_max:.0f} °C a las {h_max} h.")
    return {"horas": tabla, "utc": desfase, "anios": min(r["anios"] for r in filas),
            "media": round(sum(todas) / len(todas), 1), "hechos": hechos}
