"""Aire, agua y salud en el papel "Clima y ambiente" de /perfil (docs/producto/perfil.md):
SINAICA (docs/fuentes/sinaica.md), RENAMECA año por año (renameca.md), la cloración del
SINA por municipio (sina.md) y las enfermedades de origen hídrico por estado
(morbilidad.md). Cada una con su nivel; nada se junta en un puntaje."""

from mapo_core.perfil import filas_de
from mapo_core.zona import dentro, partida_sql

# --------------------------------------------------------------------- aire

AIRE = ("PM2.5", "PM10", "O3")
CERCA_ESTACION_M = 5000
# Un día cuenta con 18 horas válidas o más, como piden las normas para 24 horas.
HORAS_DIA = 18
# Horas fuera de rango sobre las medidas: arriba de AVISO se dice; arriba de SIN_CIFRA, no hay cifra.
AVISO, SIN_CIFRA = 0.05, 0.25
CDMX = "09"


async def aire(conn, z: dict, estados: list[str]) -> dict:
    if CDMX in estados:
        return {"cdmx": True, "estaciones": [],
                "hechos": ["SINAICA no llega a los picos de la Ciudad de México: para la ciudad, la fuente es SIMAT."]}
    partida, params = partida_sql(z)
    estaciones = await filas_de(conn, f"""
        WITH {partida},
        -- Contra los pedazos de la zona y con caja antes: contra el contorno entero de un
        -- estado, cada estación tardaba 5 s en total.
        cerca AS (SELECT e.id, e.nombre,
                         (SELECT min(ST_Distance(e.geom::geography, zs.g::geography)) FROM zs
                          WHERE zs.g && ST_Expand(e.geom, %(grados)s)) AS m
                  FROM fuente_sinaica_estaciones e
                  WHERE e.geom IS NOT NULL AND e.geom && ST_Expand((SELECT geom FROM z), %(grados)s))
        SELECT id, nombre, round(m) AS m FROM cerca WHERE m <= {CERCA_ESTACION_M}
        ORDER BY m, nombre""", {**params, "grados": CERCA_ESTACION_M / 111_000 * 1.5})
    if not estaciones:
        cercana = await filas_de(conn, f"""
            WITH {partida}
            SELECT e.nombre, round(ST_Distance(e.geom::geography, (SELECT geom FROM z)::geography) / 1000) AS km
            FROM fuente_sinaica_estaciones e WHERE e.geom IS NOT NULL
              AND EXISTS (SELECT 1 FROM fuente_sinaica_diario d WHERE d.estacion_id = e.id)
            ORDER BY e.geom <-> (SELECT ST_Centroid(geom) FROM z) LIMIT 1""", params)
        hecho = f"Sin estación de SINAICA a menos de {CERCA_ESTACION_M // 1000} km."
        if cercana:
            hecho += f" La más cercana con datos: {cercana[0]['nombre']}, a {int(cercana[0]['km'])} km."
        return {"cdmx": False, "estaciones": [], "hechos": [hecho]}
    filas = await filas_de(conn, """
        WITH ultimo AS (SELECT estacion_id, parametro,
                               -- Con datos hasta la segunda quincena de diciembre, ese año está completo.
                               extract(year FROM max(fecha))::int
                               - (max(fecha) < make_date(extract(year FROM max(fecha))::int, 12, 17))::int AS anio
                        FROM fuente_sinaica_diario WHERE estacion_id = ANY(%(ids)s) AND parametro = ANY(%(p)s)
                        GROUP BY 1, 2)
        SELECT d.estacion_id, d.parametro, u.anio, max(d.unidad) AS unidad,
               count(*) FILTER (WHERE d.horas >= %(h)s) AS dias,
               avg(d.promedio) FILTER (WHERE d.horas >= %(h)s) AS promedio,
               max(d.promedio) FILTER (WHERE d.horas >= %(h)s) AS peor_dia,
               sum(d.horas_fuera)::float / nullif(sum(d.horas) + sum(d.horas_fuera), 0) AS fuera
        FROM fuente_sinaica_diario d JOIN ultimo u USING (estacion_id, parametro)
        WHERE extract(year FROM d.fecha) = u.anio
        GROUP BY 1, 2, 3""", {"ids": [e["id"] for e in estaciones], "p": list(AIRE), "h": HORAS_DIA})
    por = {}
    for r in filas:
        fuera = r["fuera"] or 0.0
        medida = {"anio": r["anio"], "unidad": r["unidad"], "dias": r["dias"], "fuera_pct": round(100 * fuera, 1),
                  "promedio": None, "peor_dia": None, "aviso": None}
        if fuera > SIN_CIFRA:
            medida["aviso"] = f"Sin cifra: {medida['fuera_pct']} % de las horas quedó fuera de rango."
        else:
            decimales = 3 if r["unidad"] == "ppm" else 1
            medida["promedio"] = round(r["promedio"], decimales) if r["promedio"] is not None else None
            medida["peor_dia"] = round(r["peor_dia"], decimales) if r["peor_dia"] is not None else None
            if fuera > AVISO:
                medida["aviso"] = f"{medida['fuera_pct']} % de las horas quedó fuera de rango: léase con cuidado."
        por.setdefault(r["estacion_id"], {})[r["parametro"]] = medida
    lista = [{"nombre": e["nombre"], "metros": int(e["m"]), "parametros": por.get(e["id"], {})} for e in estaciones]
    return {"cdmx": False, "estaciones": lista, "hechos": [
        f"{len(lista)} {'estación' if len(lista) == 1 else 'estaciones'} de SINAICA dentro de la zona o a menos de"
        f" {CERCA_ESTACION_M // 1000} km. Datos crudos, sin validar: no dicen si se rebasó la norma."]}


# ---------------------------------------------------------------------- agua

AGUA = ("COLI_FEC", "E_COLI", "SST", "N_NO3", "AS_TOT")


def mediana(valores: list[tuple[float, str | None]]) -> dict:
    """La mediana con su signo: si cae en un "<", es un límite, no una medición."""
    orden = sorted(valores, key=lambda x: x[0])
    v, censura = orden[len(orden) // 2]
    return {"valor": v, "limite": censura in ("<", ">"), "signo": censura if censura in ("<", ">") else None,
            "muestras": len(orden), "limites": sum(c in ("<", ">") for _, c in orden)}


async def renameca(conn, z: dict) -> dict:
    partida, params = partida_sql(z)
    sitios = [r["clave"] for r in await filas_de(conn, f"""
        WITH {partida}
        SELECT s.clave FROM fuente_renameca_historico_sitios s WHERE s.geom IS NOT NULL AND {dentro("s.geom")}""",
        params)]
    # Los conteos, en la base: son todos los parámetros de cada muestreo.
    por_anio = await filas_de(conn, """
        SELECT anio, count(DISTINCT clave_sitio) AS sitios, count(DISTINCT clave_monitoreo) AS muestreos
        FROM fuente_renameca_resultados WHERE clave_sitio = ANY(%(s)s) AND anio IS NOT NULL
        GROUP BY 1 ORDER BY 1""", {"s": sitios}) if sitios else []
    if not por_anio:
        return {"sitios": 0, "anios": [], "parametros": [], "hechos": ["Sin sitios de la RENAMECA dentro de la zona."]}
    filas = await filas_de(conn, """
        SELECT r.anio, r.parametro, r.valor, r.censura, p.nombre, p.unidad
        FROM fuente_renameca_resultados r LEFT JOIN fuente_renameca_parametros p ON p.clave = r.parametro
        WHERE r.clave_sitio = ANY(%(s)s) AND r.parametro = ANY(%(p)s) AND r.anio IS NOT NULL
          AND r.valor IS NOT NULL""", {"s": sitios, "p": list(AGUA)})
    parametros = []
    for p in AGUA:
        serie, nombre, unidad = {}, p, None
        for r in filas:
            if r["parametro"] == p:
                serie.setdefault(r["anio"], []).append((r["valor"], r["censura"]))
                nombre, unidad = r["nombre"] or p, r["unidad"]
        if serie:
            parametros.append({"clave": p, "nombre": nombre, "unidad": unidad,
                               "anios": [{"anio": a, **mediana(v)} for a, v in sorted(serie.items())]})
    pico = max(por_anio, key=lambda x: x["sitios"])
    ultimo = por_anio[-1]
    hechos = [f"{len(sitios)} sitios de la RENAMECA dentro de la zona, con muestreos de {por_anio[0]['anio']} a"
              f" {ultimo['anio']}. El año con más fue {pico['anio']} ({pico['sitios']}); el último, {ultimo['anio']}"
              f" ({ultimo['sitios']})."]
    if ultimo["sitios"] < pico["sitios"] / 2:
        hechos.append("La red se desplomó desde 2019: menos sitios no es agua más limpia ni más sucia.")
    return {"sitios": len(sitios), "anios": por_anio, "parametros": parametros, "hechos": hechos}


async def cloracion(conn, muns: list[str]) -> list[dict]:
    filas = await filas_de(conn, """
        SELECT clave, max(nombre) AS nombre,
               max(valor) FILTER (WHERE anio = 2010) AS v2010, max(valor) FILTER (WHERE anio = 2023) AS v2023
        FROM fuente_sina WHERE tema = 'cloracion' AND nivel = 'municipio' AND clave = ANY(%(m)s)
        GROUP BY 1 ORDER BY 1""", {"m": muns})
    return [{"cvegeo": r["clave"], "nombre": r["nombre"], "2010": r["v2010"], "2023": r["v2023"]} for r in filas]


# --------------------------------------------------------------------- salud

# Las de origen hídrico que más se notifican, y las que dicen algo del agua potable.
ENFERMEDADES = ("008", "002", "007", "006", "037", "005", "001")


async def salud(conn, estados: list[str]) -> dict | None:
    filas = await filas_de(conn, """
        SELECT cve_ent, clave, max(enfermedad) AS enfermedad, anio, max(incidencia) AS incidencia, max(nota) AS nota
        FROM fuente_morbilidad_estatal
        WHERE grupo_edad = 'total' AND clave = ANY(%(c)s) AND cve_ent = ANY(%(e)s)
        GROUP BY 1, 2, 4""", {"c": list(ENFERMEDADES), "e": [*estados, "00"]})
    if not filas:
        return None
    nombres = {r["cve_ent"]: r["nombre"] for r in await filas_de(
        conn, "SELECT cve_ent, nombre FROM entidades WHERE cve_ent = ANY(%(e)s)", {"e": estados})}
    nombres["00"] = "Nacional"
    ultimo = max(r["anio"] for r in filas)
    salida = []
    for clave in ENFERMEDADES:
        series = {}
        nombre = None
        for r in filas:
            if r["clave"] == clave:
                nombre = r["enfermedad"] if r["anio"] == ultimo or nombre is None else nombre
                series.setdefault(r["cve_ent"], {})[r["anio"]] = r["incidencia"]
        if series:
            salida.append({"clave": clave, "enfermedad": nombre, "series": [
                {"cve_ent": e, "nombre": nombres.get(e, e), "anios": sorted(series[e].items())} for e in [*estados, "00"] if e in series]})
    primero = min(r["anio"] for r in filas)
    return {"desde": primero, "hasta": ultimo, "enfermedades": salida,
            "hechos": [f"Casos probables por 100 mil habitantes, de {primero} a {ultimo}, por estado: no hay cifra por"
                       " municipio. 2020 cae por la pandemia (menos consultas), no por menos enfermedad."]}

