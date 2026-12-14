"""Ordenar y comparar lugares por un dato (sesión 60, docs/producto/buscador.md).

"¿En qué municipios hay más robos por habitante?", "¿en qué colonias de la ZMG hay más
descargas?": cada lugar de la zona con un dato de `listado_datos.DATOS`, en el orden que
se pide y con las condiciones que se pongan, cada una por separado. Un lugar sin dato no
va al final como si fuera cero: se cuenta aparte. Nunca un puntaje que junte datos.

Lo que ya está calculado por municipio y por colonia se lee de `similares_zonas`; lo
demás se cuenta al momento con las mismas reglas que usan /perfil y Riesgos."""

from __future__ import annotations

import json
from collections import Counter
from dataclasses import dataclass, field

from mapo_core import consultas, perfil, riesgos, riesgos_geologia, similares
from mapo_core.listado_datos import COLONIA, DATOS, MUNICIPIO, POR_CLAVE, TEMAS, Dato
from mapo_core.perfil import filas_de, params_muns, por_clave

MAX_FILTROS = 4
MAX_FILAS = 200
MAX_DIBUJO = 1_500
MAX_COMPARAR = 6
# Con menos gente, unos cuantos casos mueven mucho una tasa.
POCA_GENTE = 10_000
# La cifra de una colonia con menos gente no es de fiar (docs/producto/perfil.md).
MINIMO_COLONIA = 100
OPS = (">=", "<=")
ORDENES = ("mas", "menos")


class ConsultaInvalida(ValueError):
    pass


@dataclass
class Consulta:
    """Los lugares de una consulta y lo que se va leyendo de ellos."""
    nivel: str
    cve_ent: str
    cve_muns: list[str]  # vacío: el estado entero
    clases: list[str] | None = None  # del giro, si el dato es "giro"
    lugares: dict[str, dict] = field(default_factory=dict)  # por clave de 5 (municipio) o cve_col
    puntos: dict[str, list[dict]] = field(default_factory=dict)  # los que se contaron, por dato
    sueltos: dict[str, int] = field(default_factory=dict)  # los que no cayeron en ningún lugar

    @property
    def muns(self) -> list[str]:
        return sorted({u["mun"] for u in self.lugares.values()})

    @property
    def zona(self) -> dict:
        if self.cve_muns:
            return {"tipo": "municipios", "cvegeos": [self.cve_ent + m for m in self.cve_muns]}
        return {"tipo": "estado", "cve_ent": self.cve_ent}


# ---------------------------------------------------------------- lugares

async def _lugares(conn, q: Consulta) -> dict[str, dict]:
    """Municipios o colonias de la zona, con su gente (la de `similares_zonas`: por
    manzana en una colonia) y lo que ahí está calculado."""
    if q.nivel == MUNICIPIO:
        tabla, clave, mun, detalle = "municipios", "t.cvegeo", "t.cvegeo", "NULL"
    else:
        tabla, clave, mun, detalle = "colonias", "t.cve_col", "t.cve_ent || t.cve_mun", "t.nom_mun"
    filas = await filas_de(conn, f"""
        SELECT {clave} AS clave, {mun} AS mun, t.nombre, {detalle} AS detalle, s.pobtot, s.valores,
               (ST_Area(t.geom::geography) / 1e6)::float AS km2
        FROM {tabla} t LEFT JOIN similares_zonas s ON s.nivel = %(nivel)s AND s.clave = %(prefijo)s || {clave}
        WHERE t.cve_ent = %(ent)s AND (%(muns)s::text[] IS NULL OR t.cve_mun = ANY(%(muns)s))
          AND t.geom IS NOT NULL ORDER BY 1""",
        {"nivel": q.nivel, "prefijo": "mun:" if q.nivel == MUNICIPIO else "col:", "ent": q.cve_ent,
         "muns": q.cve_muns or None})
    return {f["clave"]: f for f in filas}


async def _contar_puntos(conn, q: Consulta, d: Dato) -> dict[str, int]:
    """Cuántos puntos caen en cada lugar. Todos empiezan en cero: ahí sí se buscó. Contra
    el contorno entero: partirlo (ST_Subdivide) tardaba más que la cuenta."""
    puntos = q.puntos[d.clave]
    tabla, clave = ("municipios", "cvegeo") if q.nivel == MUNICIPIO else ("colonias", "cve_col")
    cuenta = dict.fromkeys(q.lugares, 0)
    for f in await filas_de(conn, f"""
            WITH p AS MATERIALIZED (SELECT i, ST_SetSRID(ST_MakePoint(x, y), 4326) AS g
                                    FROM unnest(%(x)s::float8[], %(y)s::float8[]) WITH ORDINALITY AS u(x, y, i)),
            en AS (SELECT p.i, t.{clave} AS clave FROM {tabla} t JOIN p ON t.geom && p.g AND ST_Intersects(t.geom, p.g)
                   WHERE t.cve_ent = %(ent)s AND (%(muns)s::text[] IS NULL OR t.cve_mun = ANY(%(muns)s)))
            SELECT clave, count(DISTINCT i)::int AS n FROM en GROUP BY GROUPING SETS ((clave), ())""",
            {"x": [p["lon"] for p in puntos], "y": [p["lat"] for p in puntos], "ent": q.cve_ent,
             "muns": q.cve_muns or None}):
        if f["clave"] is None:
            q.sueltos[d.clave] = len(puntos) - f["n"]
        else:
            cuenta[f["clave"]] = f["n"]
    return cuenta


# ---------------------------------------------------------------- cada origen

async def _de_similares(conn, q: Consulta, d: Dato) -> dict:
    return {k: (u["valores"] or {}).get(d.de or d.clave) for k, u in q.lugares.items()}


async def _de_poblacion(conn, q: Consulta, d: Dato) -> dict:
    return {k: u["pobtot"] for k, u in q.lugares.items()}


async def _de_puntos(conn, q: Consulta, d: Dato) -> dict:
    zona = await riesgos.preparar(conn, q.zona, 0)
    if zona is None:
        return {}
    if d.origen == "fenomenos":
        filas = await getattr(riesgos_geologia, f"filas_{d.clave}")(conn, zona)
    else:
        filas = await riesgos.puntos_cerca(conn, zona, d.de or d.clave)
    q.puntos[d.clave] = [{"lat": f["lat"], "lon": f["lon"], "nombre": d.etiqueta} for f in filas if f["dentro"]]
    return await _contar_puntos(conn, q, d)


async def _de_fuego(conn, q: Consulta, d: Dato) -> dict:
    """Los mismos focos que `riesgos.puntos_cerca` (último año, sin las fuentes fijas), por
    el índice de los focos: un estado son 16 mil, y por el otro camino eran 15 s."""
    anio = await riesgos._anio_fuego(conn)
    if anio is None:
        return {}
    await conn.execute("SET LOCAL jit = off")
    filas = await filas_de(conn, """
        SELECT m.cvegeo AS clave, ST_Y(f.geom) AS lat, ST_X(f.geom) AS lon
        FROM municipios m JOIN fuente_firms_focos f ON f.geom && m.geom AND ST_Intersects(m.geom, f.geom)
        WHERE m.cvegeo = ANY(%(c)s) AND f.sensor = 'VIIRS_SNPP' AND f.tipo IS DISTINCT FROM 2
          AND f.fecha >= make_date(%(anio)s, 1, 1) AND f.fecha < make_date(%(anio)s + 1, 1, 1)""",
        {"c": q.muns, "anio": anio})
    q.puntos[d.clave] = [{"lat": f["lat"], "lon": f["lon"], "nombre": d.etiqueta} for f in filas]
    if q.nivel == COLONIA:
        return await _contar_puntos(conn, q, d)
    return dict.fromkeys(q.lugares, 0) | Counter(f["clave"] for f in filas)


async def _de_grado(conn, q: Consulta, d: Dato) -> dict:
    """Parte de la gente urbana en AGEB de grado alto o muy alto. Una colonia toma la gente
    de sus manzanas (punto de dentro) con el grado de su AGEB."""
    alto = "r.grado IN ('Alto', 'Muy alto')"
    if q.nivel == MUNICIPIO:
        sql = f"""SELECT r.cve_ent || r.cve_mun AS clave, sum(r.pobtot) FILTER (WHERE {alto}) AS alta,
                         sum(r.pobtot) AS toda
                  FROM {d.de} r WHERE {por_clave('r')} GROUP BY 1"""
    else:
        sql = f"""SELECT c.cve_col AS clave, sum(m.pobtot) FILTER (WHERE {alto}) AS alta, sum(m.pobtot) AS toda
                  FROM colonias c JOIN manzanas m ON m.geom && c.geom AND m.pobtot > 0
                       AND ST_Intersects(c.geom, ST_PointOnSurface(m.geom))
                  JOIN {d.de} r ON r.cvegeo = m.ageb
                  WHERE {por_clave('c')} GROUP BY 1"""
    return {f["clave"]: 100 * float(f["alta"] or 0) / float(f["toda"])
            for f in await filas_de(conn, sql, params_muns(q.muns)) if f["toda"]}


async def _de_clima(conn, q: Consulta, d: Dato) -> dict:
    return {f["clave"]: f["valor"] for f in await filas_de(
        conn, "SELECT clave, valor FROM fuente_inegi_climas WHERE nivel = 'municipio' AND variable = %(v)s"
              " AND clave = ANY(%(c)s)", {"v": d.de, "c": list(q.lugares)})}


async def _de_sequia(conn, q: Consulta, d: Dato) -> dict:
    filas = await riesgos._filas_sequia(conn, [(m[:2], m[2:]) for m in q.muns])
    return {f["cve_ent"] + f["cve_mun"]: 100 * f["severa"] / f["cortes"] for f in filas if f["cortes"]}


async def _de_declaratorias(conn, q: Consulta, d: Dato) -> dict:
    return dict.fromkeys(q.lugares, 0) | {f["clave"]: f["n"] for f in await filas_de(conn, f"""
        SELECT cve_ent || cve_mun AS clave, count(DISTINCT id)::int AS n FROM fuente_declaratorias_municipios
        WHERE {por_clave()} GROUP BY 1""", params_muns(q.muns))}


# Los delitos de un estado son cientos de miles de renglones en una tabla de 30 millones y
# solo cambian al cargar el SESNSP: se guardan por municipio mientras viva el proceso, con
# la última fila de la tabla como sello.
_DELITOS: dict[tuple[int, str], float] = {}


async def _de_delitos(conn, q: Consulta, d: Dato) -> dict:
    """Todas las carpetas, promedio al año de los últimos tres años completos, por mil hab.
    Los mismos años que `similares._municipales`."""
    muns = q.muns
    sello = (await filas_de(conn, "SELECT max(id) AS m FROM fuente_sesnsp_delitos_municipal"))[0]["m"]
    if sello is None or not muns:
        return {}
    faltan = [m for m in muns if (sello, m) not in _DELITOS]
    if faltan:
        # Por índice: el plan por omisión recorre la tabla entera.
        await conn.execute("SET LOCAL enable_seqscan = off")
        await conn.execute("SET LOCAL jit = off")
        anios = [f["anio"] for f in await filas_de(conn, f"""
            SELECT anio FROM fuente_sesnsp_delitos_municipal WHERE {por_clave()}
            GROUP BY anio HAVING count(DISTINCT mes) = 12 ORDER BY anio DESC LIMIT {similares.ANIOS_DELITOS}""",
            params_muns(faltan[:1]))]
        filas = await filas_de(conn, f"""
            SELECT cve_ent || cve_mun AS clave, sum(cantidad)::float / %(n)s AS al_anio
            FROM fuente_sesnsp_delitos_municipal WHERE {por_clave()} AND anio = ANY(%(anios)s) GROUP BY 1""",
            {**params_muns(faltan), "anios": anios, "n": max(1, len(anios))}) if anios else []
        await conn.execute("SET LOCAL enable_seqscan = on")
        for f in filas:
            _DELITOS[(sello, f["clave"])] = f["al_anio"]
    return {k: 1_000 * _DELITOS[(sello, k)] / u["pobtot"] for k, u in q.lugares.items()
            if u["pobtot"] and (sello, k) in _DELITOS}


async def _de_giro(conn, q: Consulta, d: Dato) -> dict:
    if q.nivel == MUNICIPIO:
        return dict.fromkeys(q.lugares, 0) | {f["clave"]: f["n"] for f in await filas_de(conn, f"""
            SELECT cve_ent || cve_mun AS clave, count(*)::int AS n FROM fuente_denue_negocios
            WHERE {por_clave()} AND clase_actividad = ANY(%(clases)s) GROUP BY 1""",
            {**params_muns(q.muns), "clases": q.clases})}
    q.puntos[d.clave] = await filas_de(conn, f"""
        SELECT nombre, lat, lon FROM fuente_denue_negocios
        WHERE {por_clave()} AND clase_actividad = ANY(%(clases)s) AND lat IS NOT NULL""",
        {**params_muns(q.muns), "clases": q.clases})
    return await _contar_puntos(conn, q, d)


_ORIGENES = {"similares": _de_similares, "poblacion": _de_poblacion, "puntos": _de_puntos, "fenomenos": _de_puntos,
             "fuego": _de_fuego,
             "grado": _de_grado, "clima": _de_clima, "sequia": _de_sequia, "declaratorias": _de_declaratorias,
             "delitos": _de_delitos, "giro": _de_giro}
_DE_PUNTOS = ("puntos", "fenomenos", "fuego")


async def valores(conn, q: Consulta, d: Dato) -> dict[str, float | None]:
    """El dato de cada lugar, o None donde no hay."""
    v = await _ORIGENES[d.origen](conn, q, d)
    return {k: None if _pocos(q, d, u) else v.get(k) for k, u in q.lugares.items()}


def _pocos(q: Consulta, d: Dato, u: dict) -> bool:
    return q.nivel == COLONIA and not d.conteo and (u["pobtot"] or 0) < MINIMO_COLONIA


# ---------------------------------------------------------------- validar

def dato_de(clave: str | None, nivel: str) -> Dato:
    d = POR_CLAVE.get(clave or "")
    if d is None:
        raise ConsultaInvalida(f"Dato desconocido: {clave}.")
    if nivel not in d.niveles:
        raise ConsultaInvalida(f"{d.etiqueta} solo existe por municipio.")
    return d


def validar_filtros(filtros: list[dict], nivel: str) -> list[tuple[Dato, str, float]]:
    if len(filtros) > MAX_FILTROS:
        raise ConsultaInvalida(f"Caben {MAX_FILTROS} condiciones.")
    salida = []
    for f in filtros:
        d = dato_de(f.get("dato"), nivel)
        if d.origen == "giro":
            raise ConsultaInvalida("El giro no va como condición.")
        op, valor = f.get("op"), f.get("valor")
        if op not in OPS or isinstance(valor, bool) or not isinstance(valor, (int, float)) or not 0 <= valor <= 1e9:
            raise ConsultaInvalida("Cada condición lleva un dato, «o más» u «o menos» y un número desde cero.")
        salida.append((d, op, float(valor)))
    return salida


# ---------------------------------------------------------------- ordenar

def _redondo(v, d: Dato):
    return None if v is None else round(float(v), d.decimales) if d.decimales else round(float(v))


def _columna(d: Dato, etiqueta: str | None = None) -> dict:
    return {"clave": d.clave, "etiqueta": etiqueta or d.etiqueta, "unidad": d.unidad, "decimales": d.decimales}


def _fuente(d: Dato) -> dict:
    # `evento`: los de Riesgos que en mapo tienen su cita aparte (MapoWeb.Eventos).
    evento = d.clave if d.origen in ("fenomenos", "declaratorias") else None
    return {"fuente": d.fuente, "evento": evento, "datos": d.fecha, "que": d.etiqueta}


def _nivel(q: Consulta, n: int) -> str:
    return (("municipio", "municipios") if q.nivel == MUNICIPIO else ("colonia", "colonias"))[n != 1]


def _avisos(q: Consulta, d: Dato, por: dict, filas: list[str], sin_dato: int) -> list[str]:
    avisos = []
    if sin_dato:
        chicas = " o con menos de 100 habitantes" if q.nivel == COLONIA and not d.conteo else ""
        avisos.append(f"{sin_dato:,} {_nivel(q, sin_dato)} sin ese dato{chicas}: no salen en la lista, y no es que "
                      "tengan cero.")
    ceros = sum(por[k] == 0 for k in filas)
    if d.origen in (*_DE_PUNTOS, "giro", "declaratorias") and ceros:
        avisos.append(f"{ceros:,} de {len(filas):,} {_nivel(q, len(filas))} no tienen ninguno.")
    if q.nivel == COLONIA and (fuera := q.sueltos.get(d.clave)):
        avisos.append(f"{fuera:,} de {len(q.puntos[d.clave]):,} no caen en ninguna colonia (zona industrial, campo, "
                      "orilla): no cuentan en la lista, pero sí se dibujan.")
    chicos = [k for k in filas[:10] if (q.lugares[k]["pobtot"] or 0) < POCA_GENTE]
    if d.por and chicos:
        avisos.append(f"{len(chicos)} de los primeros 10 tienen menos de {POCA_GENTE:,} habitantes: ahí unos cuantos "
                      "casos mueven mucho la tasa. Pon un mínimo de habitantes para dejarlos fuera.")
    return avisos


async def consultar(pool, cve_ent: str, cve_muns: list[str], *, nivel: str, dato: str, orden: str = "mas",
                    filtros: list[dict] | None = None, clases: list[str] | None = None,
                    giro: str | None = None) -> dict:
    """Los lugares de la zona ordenados por `dato`, con las condiciones que cumplen."""
    if nivel not in (MUNICIPIO, COLONIA):
        raise ConsultaInvalida("Se ordenan municipios o colonias.")
    if orden not in ORDENES:
        raise ConsultaInvalida("El orden es de más a menos o de menos a más.")
    d = dato_de(dato, nivel)
    if d.origen == "giro" and not clases:
        raise ConsultaInvalida("Falta el giro.")
    condiciones = validar_filtros(filtros or [], nivel)
    q = Consulta(nivel, cve_ent, cve_muns, clases)
    async with pool.connection() as conn:
        q.lugares = await _lugares(conn, q)
        if not q.lugares:
            raise ConsultaInvalida("Esa zona no está en la base.")
        por = {d.clave: await valores(conn, q, d)}
        for otro, _, _ in condiciones:
            if otro.clave not in por:
                por[otro.clave] = await valores(conn, q, otro)
        cumplen, fuera = _aplicar(q, por, condiciones)
        con_dato = [k for k in cumplen if por[d.clave][k] is not None]
        signo = -1 if orden == "mas" else 1
        filas = sorted(con_dato, key=lambda k: (signo * por[d.clave][k], -(q.lugares[k]["pobtot"] or 0), k))
        # De lo que se cuenta por puntos, solo donde hay: los ceros serían mil polígonos iguales.
        con_color = [k for k in filas if por[d.clave][k] or d.origen not in _DE_PUNTOS]
        dibujo = await _dibujar(conn, q, d, por[d.clave], con_color, filas[:MAX_FILAS])

    columnas = [_columna(otro) for otro in dict.fromkeys(o for o, _, _ in condiciones)
                if otro.clave not in (d.clave, "poblacion")]
    que = f"{d.etiqueta}: {giro}" if giro else d.etiqueta
    puntos = q.puntos.get(d.clave, [])
    avisos = _avisos(q, d, por[d.clave], filas, len(cumplen) - len(con_dato))
    if len(con_color) > MAX_DIBUJO:
        avisos.append(f"En el plano van {MAX_DIBUJO:,} de {len(con_color):,}, en el orden de la lista.")
    if len(puntos) > consultas.MAX_NEGOCIOS_VORONOI:
        avisos.append(f"Son {len(puntos):,} puntos: demasiados para dibujar uno por uno.")
        puntos = []
    return {
        "intencion": "listado",
        "capas": {"coropleta": dibujo, "puntos": puntos or None},
        "cifras": {
            "que": que, "nivel": nivel, "orden": orden, "dato": _columna(d, que), "columnas": columnas,
            "casos": d.por is not None, "total": len(q.lugares), "cumplen": len(filas), "fuera": fuera,
            "nota": d.nota,
            "filas": [_fila(q.lugares[k], k, d, por, columnas) for k in filas[:MAX_FILAS]],
            "fuentes": [_fuente(o) for o in dict.fromkeys([d, *(o for o, _, _ in condiciones)])],
        },
        "avisos": avisos,
    }


def _aplicar(q: Consulta, por: dict, condiciones) -> tuple[list[str], list[dict]]:
    """Los que cumplen todas, y a cuántos deja fuera cada una por su lado."""
    fuera, cumplen = [], list(q.lugares)
    for d, op, valor in condiciones:
        v = por[d.clave]
        si = {k for k in q.lugares if v[k] is not None and (v[k] >= valor if op == ">=" else v[k] <= valor)}
        sin = sum(v[k] is None for k in q.lugares)
        fuera.append({**_columna(d), "op": op, "valor": valor, "fuera": len(q.lugares) - len(si) - sin, "sin_dato": sin})
        cumplen = [k for k in cumplen if k in si]
    return cumplen, fuera


def _fila(u: dict, k: str, d: Dato, por: dict, columnas: list[dict]) -> dict:
    v = por[d.clave][k]
    fila = {"clave": ("mun:" if len(k) == 5 else "col:") + k, "nombre": u["nombre"], "detalle": u["detalle"],
            "poblacion": u["pobtot"], "valor": _redondo(v, d), "lat": u.get("lat"), "lon": u.get("lon"),
            "extras": {c["clave"]: _redondo(por[c["clave"]][k], POR_CLAVE[c["clave"]]) for c in columnas}}
    if d.por:
        fila["casos"] = round(v * u["pobtot"] / d.por) if u["pobtot"] else None
    return fila


async def _dibujar(conn, q: Consulta, d: Dato, v: dict, filas: list[str], listadas: list[str] = ()) -> dict:
    """La capa del plano. Un conteo va por km² (docs/producto/escalas.md). También pone en
    los lugares dibujados y en los `listadas` su punto de dentro, para centrar el plano."""
    pintadas = set(filas[:MAX_DIBUJO])
    claves = list(pintadas | set(listadas))
    if q.nivel == MUNICIPIO:
        # Con muchos municipios a la vista, el contorno fino no se nota y pesa 2 MB.
        sql = ("SELECT m.cvegeo AS clave, m.geom, "
               + (f"ST_Simplify({consultas.dibujo('m')}, 0.002, true)" if len(claves) > 12 else consultas.dibujo("m"))
               + " AS g FROM municipios m WHERE m.cvegeo = ANY(%(c)s)")
        tolerancia = consultas.TOLERANCIA_SIMPLIFICACION
    else:
        sql, tolerancia = "SELECT c.cve_col AS clave, c.geom, ST_SimplifyPreserveTopology(c.geom, %(tolerancia)s) AS g" \
                          " FROM colonias c WHERE c.cve_col = ANY(%(c)s)", 0.0001
    features = []
    for f in await filas_de(conn, f"""SELECT x.clave, ST_AsGeoJSON(x.g, 5) AS gj, ST_X(p.p) AS lon, ST_Y(p.p) AS lat
            FROM ({sql}) x CROSS JOIN LATERAL (SELECT ST_PointOnSurface(x.geom) AS p) p""",
            {"c": claves, "tolerancia": tolerancia}):
        u = q.lugares[f["clave"]]
        u["lat"], u["lon"] = round(f["lat"], 5), round(f["lon"], 5)
        if f["gj"] is None or f["clave"] not in pintadas:
            continue
        x = v[f["clave"]]
        pintado = round(x / u["km2"], 2) if d.conteo and u["km2"] else x
        features.append({"type": "Feature", "geometry": json.loads(f["gj"]), "properties": {
            "cvegeo": f["clave"], "nomgeo": u["nombre"], "valor_choropleth": None if pintado is None else
            round(pintado, 2), "area_km2": round(u["km2"], 4)}})
    return {"geojson": {"type": "FeatureCollection", "features": features},
            "etiqueta": f"{d.etiqueta}, por km²" if d.conteo else f"{d.etiqueta}, {d.unidad}"}


# ---------------------------------------------------------------- comparar

async def comparar(pool, cve_ent: str, cve_muns: list[str]) -> dict:
    """Los mismos datos de varios municipios, un renglón por dato. No dice cuál es mejor."""
    if not 2 <= len(cve_muns) <= MAX_COMPARAR:
        raise ConsultaInvalida(f"Se comparan de 2 a {MAX_COMPARAR} municipios.")
    q = Consulta(MUNICIPIO, cve_ent, cve_muns)
    async with pool.connection() as conn:
        q.lugares = await _lugares(conn, q)
        if len(q.lugares) != len(set(cve_muns)):
            raise ConsultaInvalida("Algún municipio no está en la base.")
        # En el orden en que se pidieron.
        claves = [cve_ent + m for m in cve_muns]
        datos = [d for d in DATOS if MUNICIPIO in d.niveles and d.origen != "giro"]
        por = {d.clave: await valores(conn, q, d) for d in datos}
        limites = await _dibujar(conn, q, POR_CLAVE["poblacion"], por["poblacion"], claves)
    temas = [{"tema": TEMAS[t], "filas": [
        {**_columna(d), "nota": d.nota, "valores": [_redondo(por[d.clave][k], d) for k in claves]}
        for d in datos if d.tema == t and any(por[d.clave][k] is not None for k in claves)]} for t in TEMAS]
    fuentes = {d.fuente: _fuente(d) for d in datos if any(por[d.clave][k] is not None for k in claves)}
    return {
        "intencion": "comparar",
        "capas": {"coropleta": limites},
        "cifras": {"que": " y ".join([", ".join(q.lugares[k]["nombre"] for k in claves[:-1]),
                                      q.lugares[claves[-1]]["nombre"]]),
                   "municipios": [{"clave": k, "nombre": q.lugares[k]["nombre"]} for k in claves],
                   "temas": [t for t in temas if t["filas"]], "fuentes": list(fuentes.values())},
        "avisos": [],
    }
