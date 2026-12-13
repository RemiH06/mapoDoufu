"""Consultas a la base que comparten el modo técnico (`server.py`) y el
buscador (`buscador.py`). Una sola versión de cada una: el buscador es una
capa sobre el modo técnico, no una copia (docs/producto/buscador.md).

Los municipios van siempre como lista (`cve_muns`): el modo técnico pasa
uno, el buscador uno o varios. `None` en `cve_muns` es el estado entero.
"""

from __future__ import annotations

import json

from psycopg_pool import AsyncConnectionPool

from mapo_core import zona as zona_comun
from mapo_core.voronoi import PuntoVoronoi

# Simplificacion aplicada al leer poligonos (no al guardar): mismo
# valor y misma razon que ya usaba Gaiarda, sin esto Leaflet se pone
# lento dibujando miles de vertices de mas. Con esa tolerancia (unos
# 50 m) sobran decimales: ST_AsGeoJSON(..., 5) deja 1 m de precision y
# casi parte a la mitad lo que viaja hasta el navegador.
TOLERANCIA_SIMPLIFICACION = 0.0005


def dibujo(alias: str = "", param: str = "tolerancia") -> str:
    """El polígono de AGEB o municipio para dibujar: el simplificado como cobertura
    (`geom_mapa`, sin huecos entre vecinos; geo_downloader.simplificar_cobertura) o,
    si el estado no lo tiene, el de siempre simplificado al leer."""
    a = f"{alias}." if alias else ""
    return f"COALESCE({a}geom_mapa, ST_Simplify({a}geom, %({param})s, true))"

# Arriba de esto el Voronoi tarda segundos en calcularse y el navegador
# no lo mueve con fluidez (Guadalajara sin filtro son 97 mil negocios).
MAX_NEGOCIOS_VORONOI = 5000

# Unicos indicadores permitidos como columna dinamica en el
# choropleth. Whitelist explicita, no se interpola el nombre de
# columna directo del query param (puerta a inyeccion SQL).
INDICADORES_CHOROPLETH = {
    "pobtot", "pobfem", "pobmas", "p_0a2", "p_3a5", "p_6a11", "p_12a14",
    "p_15a17", "p_18a24", "p_60ymas", "graproes", "pea", "pea_f", "pea_m",
    "pe_inac", "pocupada", "pdesocup", "pder_ss", "tothog", "vivtot",
    "tvivhab", "prom_ocup", "vph_inter", "vph_pc", "vph_autom", "vph_cel", "vph_snbien",
}

# Denominadores naturales que no son indicador propio (sesión 29e): salen del
# renglón completo del censo (`datos_json`). INEGI pone `*` donde el dato es
# confidencial; eso llega como null, nunca como cero. Los `VPH_*` se cuentan
# sobre TVIVPARHAB, no sobre VIVPAR_HAB: en Jalisco 209 AGEB tienen más
# viviendas con internet que VIVPAR_HAB y ninguna más que TVIVPARHAB.
DENOMINADORES_CENSO = {
    "p_12ymas": "P_12YMAS", "p_12ymas_f": "P_12YMAS_F", "p_12ymas_m": "P_12YMAS_M",
    "tvivparhab": "TVIVPARHAB",
}
MAX_EXTRAS = 4

# Columnas del renglón completo que solo pide el cruce de datos propios
# (sesión 32): servicios de la vivienda y dos grupos de población.
EXTRA_CRUCE = {
    "vph_aguadv": "VPH_AGUADV", "vph_drenaj": "VPH_DRENAJ",
    "pcon_disc": "PCON_DISC", "psinder": "PSINDER",
}


def _columna_censo(nombre: str) -> str:
    if nombre in INDICADORES_CHOROPLETH:
        return f"c.{nombre}"
    clave = DENOMINADORES_CENSO.get(nombre) or EXTRA_CRUCE[nombre]
    return (f"CASE WHEN c.datos_json->>'{clave}' ~ '^[0-9]+([.][0-9]+)?$' "
            f"THEN (c.datos_json->>'{clave}')::float8 END")


def feature(cvegeo: str, nombre: str, geojson_geom: str | None, props_extra: dict | None = None) -> dict:
    propiedades = {"cvegeo": cvegeo, "nomgeo": nombre, **(props_extra or {})}
    return {
        "type": "Feature",
        "properties": propiedades,
        "geometry": json.loads(geojson_geom) if geojson_geom else None,
    }


async def coropleta(
    pool: AsyncConnectionPool, indicador: str, cve_ent: str | None, cve_muns: list[str] | None,
    zona: dict | None = None, extras: list[str] | None = None,
) -> list[dict]:
    """AGEBs con el valor de `indicador` del censo: los de un estado (y sus municipios)
    o, con `zona` (validada, zona.py), los que tienen su punto de dentro en ella. Si
    falta el censo de un AGEB, trae `valor_choropleth: null`, nunca un cero inventado.

    Cada AGEB trae también su área en km² (del polígono sin simplificar) y un punto
    de dentro (`centro`, para los círculos), y con `extras`, esas columnas del censo
    en `valores`: Mapo arma con ellas las tasas y los combinados (docs/producto/escalas.md)."""
    if indicador not in INDICADORES_CHOROPLETH:
        raise ValueError(f"indicador invalido: {indicador}")
    extras = list(dict.fromkeys(extras or []))
    if len(extras) > MAX_EXTRAS or any(e not in INDICADORES_CHOROPLETH and e not in DENOMINADORES_CENSO for e in extras):
        raise ValueError(f"columnas extra invalidas: {extras}")
    columnas_extra = "".join(f", {_columna_censo(e)}" for e in extras)

    params = {"cve_ent": cve_ent, "cve_muns": cve_muns, "tolerancia": TOLERANCIA_SIMPLIFICACION}
    if zona is not None:
        cte, donde, extra = zona_comun.filtro_agebs(zona)
        previo = f"WITH {cte} " if cte else ""
        params |= extra
    else:
        previo = ""
        donde = "a.cve_ent = %(cve_ent)s AND (%(cve_muns)s::text[] IS NULL OR a.cve_mun = ANY(%(cve_muns)s))"

    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""{previo}SELECT a.cvegeo, ST_AsGeoJSON({dibujo('a')}, 5), c.{indicador},
                       ST_Area(a.geom::geography) / 1e6, ST_X(pt.p), ST_Y(pt.p){columnas_extra}
                FROM agebs a
                CROSS JOIN LATERAL (SELECT ST_PointOnSurface(a.geom) AS p) pt
                LEFT JOIN fuente_censo_poblacion c
                  ON c.cvegeo = a.cvegeo AND c.nivel = 'ageb'
                WHERE {donde}
                ORDER BY a.cvegeo""",
            params,
        )
        filas = await cursor.fetchall()

    features = []
    for cvegeo, geom, valor, area, lon, lat, *otros in filas:
        if geom is None:
            continue
        props = {"indicador": indicador, "valor_choropleth": valor, "area_km2": round(area, 4),
                 "centro": [round(lon, 5), round(lat, 5)]}
        if extras:
            props["valores"] = dict(zip(extras, otros))
        features.append(feature(cvegeo, cvegeo, geom, props))
    return features


async def limite_municipios(pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str]) -> dict | None:
    """Polígono de la unión de los municipios (uno solo si la lista es de
    uno). None si alguno no está en la base."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT count(*), ST_AsGeoJSON(ST_Simplify(ST_Union(geom), %(tolerancia)s, true), 5)
               FROM municipios WHERE cve_ent = %(cve_ent)s AND cve_mun = ANY(%(cve_muns)s)""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns, "tolerancia": TOLERANCIA_SIMPLIFICACION},
        )
        encontrados, geom = await cursor.fetchone()
    if encontrados != len(set(cve_muns)) or geom is None:
        return None
    return json.loads(geom)


async def negocios(
    pool: AsyncConnectionPool,
    cve_ent: str,
    cve_muns: list[str],
    *,
    patron: str | None = None,
    clases: list[str] | None = None,
) -> list[PuntoVoronoi]:
    """Negocios de DENUE con coordenadas en los municipios. El modo técnico
    filtra por texto (`patron`, contiene); el buscador, por la lista exacta
    de clases de un rubro (`clases`). Sin ninguno de los dos, todos."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT id, nombre, lat, lon FROM fuente_denue_negocios
               WHERE cve_ent = %(cve_ent)s AND cve_mun = ANY(%(cve_muns)s)
                 AND lat IS NOT NULL AND lon IS NOT NULL
                 AND (%(patron)s::text IS NULL OR clase_actividad ILIKE %(patron)s)
                 AND (%(clases)s::text[] IS NULL OR clase_actividad = ANY(%(clases)s))""",
            {
                "cve_ent": cve_ent,
                "cve_muns": cve_muns,
                "patron": f"%{patron}%" if patron else None,
                "clases": clases,
            },
        )
        filas = await cursor.fetchall()

    return [PuntoVoronoi(id=id_, nombre=nombre, lat=lat, lon=lon) for id_, nombre, lat, lon in filas]


# Hasta dónde fuera de la zona se busca competencia para el Voronoi: sin ella, un
# negocio junto al límite municipal se quedaba con todo el borde (sesión 29b).
COMPETENCIA_M = 5_000


async def negocios_de_zona(
    pool: AsyncConnectionPool, zona: dict, *, patron: str | None = None, clases: list[str] | None = None,
    margen_m: int = COMPETENCIA_M,
) -> tuple[list[PuntoVoronoi], list[str]]:
    """Negocios de DENUE dentro de la zona y, marcados `fuera`, los que están a
    `margen_m` metros o menos de ella. También regresa los estados que toca ese margen
    sin DENUE cargado: ahí la competencia de fuera no se ve."""
    sql, params = zona_comun.geom_sql(zona)
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""WITH z AS MATERIALIZED ({sql}),
                    m AS MATERIALIZED (SELECT ST_Buffer(geom::geography, %(margen)s)::geometry AS g FROM z),
                    zs AS MATERIALIZED (SELECT ST_Subdivide(geom, 128) AS g FROM z),
                    ms AS MATERIALIZED (SELECT ST_Subdivide(g, 128) AS g FROM m)
               SELECT n.id, n.nombre, n.lat, n.lon,
                      NOT EXISTS (SELECT 1 FROM zs WHERE zs.g && pt.p AND ST_Intersects(zs.g, pt.p)) AS fuera
               FROM fuente_denue_negocios n
                    CROSS JOIN LATERAL (SELECT ST_SetSRID(ST_MakePoint(n.lon, n.lat), 4326) AS p) pt
               WHERE n.lat IS NOT NULL AND n.lon IS NOT NULL
                 AND n.lat BETWEEN (SELECT ST_YMin(g) FROM m) AND (SELECT ST_YMax(g) FROM m)
                 AND n.lon BETWEEN (SELECT ST_XMin(g) FROM m) AND (SELECT ST_XMax(g) FROM m)
                 AND EXISTS (SELECT 1 FROM ms WHERE ms.g && pt.p AND ST_Intersects(ms.g, pt.p))
                 AND (%(patron)s::text IS NULL OR n.clase_actividad ILIKE %(patron)s)
                 AND (%(clases)s::text[] IS NULL OR n.clase_actividad = ANY(%(clases)s))""",
            {**params, "margen": margen_m, "patron": f"%{patron}%" if patron else None, "clases": clases},
        )
        filas = await cursor.fetchall()
        cursor = await conn.execute(
            f"""WITH z AS ({sql}), m AS (SELECT ST_Buffer(geom::geography, %(margen)s)::geometry AS g FROM z)
               SELECT e.cve_ent FROM entidades e, m WHERE e.geom && m.g AND ST_Intersects(e.geom, m.g)
                 AND NOT EXISTS (SELECT 1 FROM fuente_denue_negocios d WHERE d.cve_ent = e.cve_ent)
               ORDER BY 1""", {**params, "margen": margen_m})
        sin_denue = [f[0] for f in await cursor.fetchall()]
    puntos = [PuntoVoronoi(id=i, nombre=n, lat=lat, lon=lon, fuera=f) for i, n, lat, lon, f in filas]
    return puntos, sin_denue


def aviso_voronoi(num_negocios: int) -> str | None:
    """Por qué no se puede dibujar el Voronoi con tantos negocios, o None si sí."""
    if num_negocios < 3:
        return (
            f"Solo hay {num_negocios} negocio(s) con esos filtros; se necesitan al menos 3 "
            "para un diagrama de Voronoi."
        )
    if num_negocios > MAX_NEGOCIOS_VORONOI:
        return (
            f"Hay {num_negocios} negocios con esos filtros; el máximo para dibujar el Voronoi es "
            f"{MAX_NEGOCIOS_VORONOI}. Filtra por giro."
        )
    return None


async def conteo_por_municipio(
    pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str], clases: list[str]
) -> dict[str, int]:
    """Negocios de esas clases por municipio, con o sin coordenadas (DENUE
    cuenta el negocio aunque no traiga ubicación)."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT cve_mun, count(*) FROM fuente_denue_negocios
               WHERE cve_ent = %(cve_ent)s AND cve_mun = ANY(%(cve_muns)s)
                 AND clase_actividad = ANY(%(clases)s)
               GROUP BY cve_mun""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns, "clases": clases},
        )
        conteo = dict(await cursor.fetchall())
    return {cve_mun: conteo.get(cve_mun, 0) for cve_mun in cve_muns}


async def negocios_en_poligono(
    pool: AsyncConnectionPool, poligono: dict, clases: list[str]
) -> list[PuntoVoronoi]:
    """Negocios de esas clases dentro de un polígono GeoJSON (una isócrona).
    La caja del polígono filtra primero por lat/lon; ST_Contains decide."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """WITH area AS (SELECT ST_SetSRID(ST_GeomFromGeoJSON(%(poligono)s), 4326) AS g)
               SELECT n.id, n.nombre, n.lat, n.lon FROM fuente_denue_negocios n, area
               WHERE n.clase_actividad = ANY(%(clases)s)
                 AND n.lat BETWEEN ST_YMin(area.g) AND ST_YMax(area.g)
                 AND n.lon BETWEEN ST_XMin(area.g) AND ST_XMax(area.g)
                 AND ST_Contains(area.g, ST_SetSRID(ST_MakePoint(n.lon, n.lat), 4326))""",
            {"poligono": json.dumps(poligono), "clases": clases},
        )
        filas = await cursor.fetchall()
    return [PuntoVoronoi(id=id_, nombre=nombre, lat=lat, lon=lon) for id_, nombre, lat, lon in filas]


async def censo_municipios(
    pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str], columna: str
) -> dict[str, tuple[str, int | float | None]]:
    """Nombre y valor de una columna del censo a nivel municipio (no la suma
    de sus AGEB: esa deja fuera la población rural). None si falta."""
    if columna not in INDICADORES_CHOROPLETH:
        raise ValueError(f"columna invalida: {columna}")

    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""SELECT m.cve_mun, m.nombre, c.{columna}
                FROM municipios m
                LEFT JOIN fuente_censo_poblacion c
                  ON c.cve_ent = m.cve_ent AND c.cve_mun = m.cve_mun AND c.nivel = 'municipio'
                WHERE m.cve_ent = %(cve_ent)s AND m.cve_mun = ANY(%(cve_muns)s)""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns},
        )
        filas = await cursor.fetchall()
    return {cve_mun: (nombre, valor) for cve_mun, nombre, valor in filas}


async def puntos_de_agebs(
    pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str]
) -> list[tuple[str, str, str, float, float]]:
    """(cvegeo, cve_ageb, municipio, lat, lon) de cada AGEB. El punto es
    `ST_PointOnSurface`: cae siempre dentro, un centroide puede caer fuera de
    un AGEB con forma de herradura. Con 1,840 AGEB tarda más de un segundo."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT a.cvegeo, a.cve_ageb, m.nombre, ST_Y(p.punto), ST_X(p.punto)
               FROM agebs a
               JOIN municipios m ON m.cve_ent = a.cve_ent AND m.cve_mun = a.cve_mun
               CROSS JOIN LATERAL (SELECT ST_PointOnSurface(a.geom) AS punto) p
               WHERE a.cve_ent = %(cve_ent)s AND a.cve_mun = ANY(%(cve_muns)s)
                 AND a.geom IS NOT NULL
               ORDER BY a.cvegeo""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns},
        )
        return await cursor.fetchall()


async def puntos_habitados(
    pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str], cuantos: int
) -> dict[str, list[tuple[float, float]]]:
    """{cvegeo de la AGEB: [(lat, lon), ...]}, `cuantos` puntos en manzanas con gente,
    repartidos por población: las manzanas se recorren en orden de geohash (vecinas
    juntas) y cada punto cae en la que contiene su parte de la gente (con 3: 1/6, 1/2 y
    5/6). Una manzana muy poblada puede salir repetida, y así pesa lo que le toca. La
    AGEB sin manzanas con gente no viene."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """WITH habitadas AS (
                 SELECT m.ageb, m.pobtot, p.punto,
                        sum(m.pobtot) OVER (PARTITION BY m.ageb ORDER BY ST_GeoHash(p.punto, 8), m.cvegeo) AS hasta,
                        sum(m.pobtot) OVER (PARTITION BY m.ageb) AS total
                 FROM manzanas m
                 CROSS JOIN LATERAL (SELECT ST_PointOnSurface(m.geom) AS punto) p
                 WHERE m.cve_ent = %(cve_ent)s AND m.cve_mun = ANY(%(cve_muns)s) AND m.pobtot > 0)
               SELECT h.ageb, ST_Y(h.punto), ST_X(h.punto)
               FROM habitadas h
               JOIN generate_series(1, %(cuantos)s::int) i
                 ON (2 * i - 1) * h.total > 2 * %(cuantos)s::int * (h.hasta - h.pobtot)
                AND (2 * i - 1) * h.total <= 2 * %(cuantos)s::int * h.hasta
               ORDER BY h.ageb, i""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns, "cuantos": cuantos},
        )
        puntos: dict[str, list[tuple[float, float]]] = {}
        for ageb, lat, lon in await cursor.fetchall():
            puntos.setdefault(ageb, []).append((lat, lon))
        return puntos


async def valores_por_ageb(
    pool: AsyncConnectionPool, cve_ent: str, cve_muns: list[str], indicador: str
) -> dict[str, int | float | None]:
    """{cvegeo: valor} del censo. Un AGEB sin censo no viene: es `None` al leer."""
    if indicador not in INDICADORES_CHOROPLETH:
        raise ValueError(f"indicador invalido: {indicador}")

    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""SELECT cvegeo, {indicador} FROM fuente_censo_poblacion
                WHERE nivel = 'ageb' AND cve_ent = %(cve_ent)s AND cve_mun = ANY(%(cve_muns)s)""",
            {"cve_ent": cve_ent, "cve_muns": cve_muns},
        )
        return dict(await cursor.fetchall())


async def version_denue(pool: AsyncConnectionPool, cve_ent: str):
    """Cuándo se cargó el DENUE de un estado (`max(actualizado)`), o None. Va en la
    llave de lo que el buscador guarda en memoria: una recarga por el CLI, por la
    revisión diaria o desde un respaldo cambia la llave y lo guardado ya no se usa.
    Con el índice (cve_ent, actualizado) es una lectura del índice."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            "SELECT max(actualizado) FROM fuente_denue_negocios WHERE cve_ent = %(e)s", {"e": cve_ent}
        )
        return (await cursor.fetchone())[0]


async def ubicaciones_de_clases(
    pool: AsyncConnectionPool, cve_ent: str, clases: list[str]
) -> list[tuple[float, float]]:
    """(lat, lon) de los negocios de esas clases en todo el estado, no solo en
    los municipios de la pregunta: la competencia cruza la frontera municipal."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT lat, lon FROM fuente_denue_negocios
               WHERE cve_ent = %(cve_ent)s AND clase_actividad = ANY(%(clases)s)
                 AND lat IS NOT NULL AND lon IS NOT NULL""",
            {"cve_ent": cve_ent, "clases": clases},
        )
        return await cursor.fetchall()


async def municipios_de(pool: AsyncConnectionPool, cve_ent: str) -> list[tuple[str, str]]:
    """(cve_mun, nombre) de los municipios de un estado."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            "SELECT cve_mun, nombre FROM municipios WHERE cve_ent = %(cve_ent)s ORDER BY cve_mun",
            {"cve_ent": cve_ent},
        )
        return await cursor.fetchall()


async def laboral_de(pool: AsyncConnectionPool, cve_ent: str) -> dict | None:
    """Tasa de desocupacion del trimestre mas reciente disponible para
    esta entidad. La ENOE no tiene representatividad a nivel municipio
    (diseno muestral por entidad), asi que esto es del estado completo,
    nunca del municipio especifico. None si no hay ningun trimestre
    cargado todavia."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT anio, trimestre, tasa_desocupacion, pea_ponderada
               FROM fuente_enoe_tasa_desocupacion WHERE cve_ent = %(cve_ent)s
               ORDER BY anio DESC, trimestre DESC LIMIT 1""",
            {"cve_ent": cve_ent},
        )
        fila = await cursor.fetchone()

    if fila is None:
        return None
    anio, trimestre, tasa_desocupacion, pea_ponderada = fila
    return {
        "anio": anio,
        "trimestre": trimestre,
        "tasa_desocupacion": round(tasa_desocupacion, 2),
        "pea_ponderada": round(pea_ponderada),
    }
