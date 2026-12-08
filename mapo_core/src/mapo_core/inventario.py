"""Qué datos hay en cada estado y municipio (sesión 39, docs/producto/datos.md).

El catálogo dice, por fuente cargada en la base, su tema, de quién es, a qué nivel
llega y cómo sacar estado y municipio de sus claves. `recalcular` llena
`datos_cobertura` con una consulta por fuente: en cada municipio, si hay dato y, en
las fuentes por AGEB o manzana, cuántas unidades del marco lo tienen; arriba, lo mismo
por estado y una fila para el país en las fuentes nacionales. Corre al terminar cada
comando de carga del CLI y tras cada recarga de la revisión diaria.

Nunca se suma entre fuentes: la página pinta una fuente a la vez y la ficha de un lugar
es una lista, con lo que falta dicho.

Cada `base` es un SELECT de cuatro columnas (cve_ent, cve_mun, unidad, actualizado) al
nivel más fino de la fuente. Las claves se cruzan contra `municipios`, así que los
'000', '999' y nulos de algunas fuentes (sin municipio, no especificado) no cuentan
como municipio pero sí como estado en las de registros sueltos.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass, field

from psycopg_pool import AsyncConnectionPool

from mapo_core import predial

# El orden de los temas es el de la ficha.
TEMAS = [
    "Población y territorio", "Economía y empleo", "Vivienda", "Gobierno y finanzas", "Seguridad", "Salud",
    "Educación", "Movilidad", "Calle a pie", "Clima y aire", "Agua", "Suelo, campo y naturaleza", "Riesgos",
]
# estado: un valor por estado. municipio: un valor por municipio. ageb y manzana: se mide
# qué parte de las del marco tiene dato. registros: puntos o polígonos sueltos, se
# cuentan. nacional: una sola capa del país, sin claves.
NIVELES = ("estado", "municipio", "ageb", "manzana", "registros", "nacional")


@dataclass(frozen=True)
class Fuente:
    clave: str
    nombre: str
    tema: str
    origen: str
    nivel: str
    base: str
    unidad: str | None = None  # qué se cuenta en las de registros
    nota: str | None = None
    # Registros que solo traen el estado: en un municipio se muestran como dato del estado.
    solo_estado: bool = False
    parametros: Callable[[], dict] = field(default=dict)


def _geo(tabla: str, llave: str) -> str:
    """Registros con punto y sin claves: el municipio sale de dónde cae."""
    return f"""SELECT m.cve_ent, m.cve_mun, t.{llave}::text, t.actualizado
               FROM {tabla} t JOIN municipios m ON ST_Intersects(m.geom, t.geom)"""


def _por_nivel(tabla: str, nivel: str, filtro: str = "") -> str:
    """Tablas con columnas nivel y clave (ERA5, normales de INEGI, SINA, SHF)."""
    return f"""SELECT left(clave, 2), substr(clave, 3, 3), NULL, actualizado
               FROM {tabla} WHERE nivel = '{nivel}' AND length(clave) = {5 if nivel == "municipio" else 2}{filtro}"""


def _predial() -> dict:
    claves = predial.tablas().keys()
    return {"municipios": [c for c in claves if len(c) == 5], "estados": [c for c in claves if len(c) == 2]}


_NULO = "NULL::timestamptz"

CATALOGO: list[Fuente] = [
    # Población y territorio
    Fuente("censo_ageb", "Censo 2020 por AGEB urbana", "Población y territorio", "INEGI", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_censo_poblacion WHERE length(cvegeo) = 13"),
    Fuente("censo_municipio", "Censo 2020 por municipio", "Población y territorio", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_censo_poblacion WHERE length(cvegeo) = 5"),
    Fuente("manzanas", "Manzanas con gente y viviendas (Censo 2020)", "Población y territorio", "INEGI",
           "municipio", f"SELECT cve_ent, cve_mun, NULL, {_NULO} FROM manzanas"),
    Fuente("localidades", "Localidades del Censo 2020 (ITER)", "Población y territorio", "INEGI", "registros",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM localidades", unidad="localidades"),
    Fuente("marginacion", "Marginación urbana 2020 por AGEB", "Población y territorio", "CONAPO", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_marginacion_ageb"),
    Fuente("rezago", "Rezago social 2020 por AGEB", "Población y territorio", "CONEVAL", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_rezago_social_ageb"),
    Fuente("metropolis", "Metrópolis de México 2020", "Población y territorio", "SEDATU, CONAPO e INEGI",
           "municipio",
           "SELECT left(c, 2), substr(c, 3, 3), NULL, actualizado FROM metropolis, unnest(cvegeos) c"),
    Fuente("colonias", "Colonias con polígono", "Población y territorio", "CONAPO y otras", "registros",
           "SELECT cve_ent, cve_mun, cve_col, actualizado FROM colonias", unidad="colonias"),
    Fuente("codigos_postales", "Códigos postales con polígono", "Población y territorio", "SEPOMEX", "registros",
           "SELECT cve_ent, NULL, cp, actualizado FROM codigos_postales", unidad="códigos postales",
           solo_estado=True),
    # Economía y empleo
    Fuente("denue", "Negocios (DENUE)", "Economía y empleo", "INEGI", "registros",
           "SELECT cve_ent, cve_mun, id, actualizado FROM fuente_denue_negocios", unidad="negocios"),
    Fuente("ce2024", "Censos Económicos 2024", "Economía y empleo", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_ce2024_municipal"),
    Fuente("imss", "Empleo formal (IMSS)", "Economía y empleo", "IMSS", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_imss_asegurados",
           nota="En la CDMX el IMSS no separa por alcaldía."),
    Fuente("enoe", "Desocupación (ENOE)", "Economía y empleo", "INEGI", "estado",
           "SELECT cve_ent, NULL, NULL, actualizado FROM fuente_enoe_tasa_desocupacion"),
    Fuente("enigh", "Ingreso y gasto de los hogares (ENIGH)", "Economía y empleo", "INEGI", "estado",
           "SELECT cve_ent, NULL, NULL, actualizado FROM fuente_enigh_concentradohogar",
           nota="Es una muestra: representa al estado, no al municipio."),
    Fuente("combustible", "Precios de combustible", "Economía y empleo", "CRE", "estado",
           "SELECT cve_ent, NULL, NULL, fecha FROM fuente_combustible_precios"),
    # Vivienda
    Fuente("eic2025", "Intercensal 2025: vivienda", "Vivienda", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_eic2025_vivienda"),
    Fuente("sniiv", "Créditos y subsidios para vivienda", "Vivienda", "SNIIV", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_sniiv_financiamiento"),
    Fuente("shf_municipio", "Índice de precios de la vivienda por municipio", "Vivienda", "SHF", "municipio",
           _por_nivel("fuente_shf_ipv", "municipio"),
           nota="SHF lo publica solo donde hay avalúos suficientes."),
    Fuente("shf_estado", "Índice de precios de la vivienda por estado", "Vivienda", "SHF", "estado",
           _por_nivel("fuente_shf_ipv", "estado")),
    Fuente("envi", "Renta y valor de la vivienda (ENVI 2020)", "Vivienda", "INEGI", "estado",
           "SELECT cve_ent, NULL, NULL, actualizado FROM fuente_envi2020_entidad"),
    Fuente("precio", "Precio de vivienda estimado", "Vivienda", "Mapo, con catastro y ofertas", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_precio_estimado"),
    Fuente("predial", "Tarifa de predial", "Vivienda", "Leyes de ingresos", "municipio",
           f"""SELECT cve_ent, cve_mun, NULL, {_NULO} FROM municipios
               WHERE cvegeo = ANY(%(municipios)s) OR cve_ent = ANY(%(estados)s)""",
           nota="Donde la tarifa es de una ley estatal, cuenta para todos sus municipios.",
           parametros=_predial),
    # Gobierno y finanzas
    Fuente("efipem", "Finanzas públicas municipales", "Gobierno y finanzas", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_efipem_municipal"),
    Fuente("cngmd", "Planeación territorial (CNGMD 2025)", "Gobierno y finanzas", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_cngmd_planeacion"),
    Fuente("cngmd_gobierno", "Catastro, predial y protección civil (CNGMD 2025)", "Gobierno y finanzas",
           "INEGI", "municipio", "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_cngmd_gobierno"),
    # Seguridad
    Fuente("sesnsp", "Incidencia delictiva", "Seguridad", "SESNSP", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_sesnsp_delitos_municipal"),
    # Salud
    Fuente("clues", "Establecimientos de salud (CLUES)", "Salud", "Secretaría de Salud", "registros",
           "SELECT cve_ent, cve_mun, clues, actualizado FROM fuente_clues", unidad="establecimientos"),
    Fuente("defunciones", "Defunciones por causa", "Salud", "INEGI", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_defunciones_municipal"),
    Fuente("morbilidad", "Enfermedades de origen hídrico", "Salud", "Secretaría de Salud", "estado",
           "SELECT cve_ent, NULL, NULL, actualizado FROM fuente_morbilidad_estatal"),
    # Educación
    Fuente("sep", "Escuelas (SEP)", "Educación", "SEP", "registros",
           # La SEP da el municipio por nombre: cruzar 300 mil puntos contra los polígonos
           # tardaba más de diez minutos.
           """SELECT s.cve_ent, m.cve_mun, s.cct, s.actualizado FROM fuente_sep_escuelas s
              LEFT JOIN municipios m ON m.cve_ent = s.cve_ent
                AND lower(unaccent(m.nombre)) = lower(unaccent(s.municipio))""",
           unidad="escuelas", nota="El municipio sale del nombre que da la SEP; las que no empatan cuentan solo en el estado."),
    # Movilidad
    Fuente("accesibilidad", "Minutos a servicios por AGEB", "Movilidad", "Mapo, con OSM y OSRM", "ageb",
           """SELECT a.cve_ent, a.cve_mun, a.clave, c.actualizado FROM accesibilidad_minutos a
              JOIN accesibilidad_cargas c USING (cve_ent, servicio, modo) WHERE length(a.clave) = 13"""),
    Fuente("gtfs", "Paradas de transporte con horario (GTFS)", "Movilidad", "Productores de cada GTFS",
           "registros",
           """SELECT p.cve_ent, p.cve_mun, p.feed || ':' || p.stop_id, f.actualizado
              FROM transporte_paradas p LEFT JOIN transporte_feeds f USING (feed)""", unidad="paradas"),
    Fuente("rutas", "Rutas de transporte público", "Movilidad", "GTFS y OSM", "nacional",
           f"SELECT NULL, NULL, NULL, {_NULO} FROM transporte_rutas"),
    Fuente("casetas", "Casetas y sus tarifas", "Movilidad", "CAPUFE y OSM", "nacional",
           "SELECT NULL, NULL, NULL, fecha FROM fuente_casetas_osm"),
    # Calle a pie
    Fuente("entorno", "Entorno urbano por manzana", "Calle a pie", "INEGI", "manzana",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_entorno_manzana"),
    Fuente("caminabilidad", "Cruces y mezcla de negocios por AGEB", "Calle a pie", "OSM y DENUE", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_caminabilidad_ageb"),
    Fuente("ambiente_manzana", "Calor y dosel por manzana", "Calle a pie", "Landsat y Meta", "manzana",
           "SELECT left(cvegeo, 2), substr(cvegeo, 3, 3), cvegeo, actualizado FROM fuente_ambiente_manzana"),
    Fuente("sombra", "Altura y sombra de edificios por manzana", "Calle a pie", "Google Open Buildings",
           "manzana",
           "SELECT left(cvegeo, 2), substr(cvegeo, 3, 3), cvegeo, actualizado FROM fuente_sombra_manzana"),
    Fuente("sombra_total", "Sombra de árboles y relieve por manzana", "Calle a pie", "Meta, WRI y Copernicus",
           "manzana",
           "SELECT left(cvegeo, 2), substr(cvegeo, 3, 3), cvegeo, actualizado FROM fuente_sombra_total_manzana"),
    Fuente("frentes", "Calles en metros: lo que vio el censo en cada frente", "Calle a pie", "INEGI", "manzana",
           "SELECT left(cvegeo, 2), substr(cvegeo, 3, 3), cvegeo, actualizado FROM fuente_frentes_manzana"),
    Fuente("viento", "Viento por AGEB", "Calle a pie", "Global Wind Atlas", "ageb",
           "SELECT cve_ent, cve_mun, cvegeo, actualizado FROM fuente_viento_ageb"),
    # Clima y aire
    Fuente("era5", "Temperatura, lluvia y viento mes a mes (ERA5)", "Clima y aire", "Copernicus", "municipio",
           _por_nivel("fuente_era5_mensual", "municipio")),
    Fuente("climas", "Normales de clima 1902-2011", "Clima y aire", "INEGI", "municipio",
           _por_nivel("fuente_inegi_climas", "municipio")),
    Fuente("extremos", "Extremos climáticos por estación", "Clima y aire", "INEGI y SMN", "registros",
           _geo("fuente_inegi_extremos", "estacion"), unidad="estaciones"),
    Fuente("sinaica", "Estaciones de calidad del aire", "Clima y aire", "SINAICA", "registros",
           # El municipioId de SINAICA no es la clave de INEGI: no empataba ninguno.
           _geo("fuente_sinaica_estaciones", "id"), unidad="estaciones"),
    Fuente("emisiones", "Emisiones de establecimientos (RETC)", "Clima y aire", "SEMARNAT", "registros",
           _geo("fuente_retc_establecimientos", "nra"), unidad="registros"),
    # Agua
    Fuente("cloracion", "Cloración del agua", "Agua", "Conagua (SINA)", "municipio",
           _por_nivel("fuente_sina", "municipio", " AND tema = 'cloracion'")),
    Fuente("repda", "Descargas de aguas residuales (REPDA)", "Agua", "Conagua", "registros",
           "SELECT cve_ent, cve_mun, id::text, actualizado FROM fuente_repda_descargas", unidad="descargas"),
    Fuente("renameca", "Sitios de monitoreo de calidad del agua", "Agua", "Conagua", "registros",
           _geo("fuente_renameca_sitios", "clave"), unidad="sitios"),
    Fuente("piezometria", "Pozos de piezometría", "Agua", "Conagua", "registros",
           _geo("fuente_piezometria", "pozo"), unidad="pozos"),
    Fuente("acuiferos", "Acuíferos y su disponibilidad", "Agua", "Conagua", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_acuiferos"),
    # Suelo, campo y naturaleza
    Fuente("siap", "Producción agrícola", "Suelo, campo y naturaleza", "SIAP", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_siap_agricola"),
    Fuente("uso_suelo", "Uso de suelo y vegetación", "Suelo, campo y naturaleza", "INEGI", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_uso_suelo"),
    Fuente("anp", "Áreas naturales protegidas", "Suelo, campo y naturaleza", "CONANP", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_anp"),
    Fuente("tematico", "Climas y fisiografía 1:1 000 000", "Suelo, campo y naturaleza", "INEGI", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_inegi_tematico"),
    # Riesgos
    Fuente("declaratorias", "Declaratorias de emergencia y desastre", "Riesgos", "Protección Civil",
           "municipio", "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_declaratorias_municipios"),
    Fuente("sequia", "Monitor de sequía", "Riesgos", "Conagua", "municipio",
           "SELECT cve_ent, cve_mun, NULL, actualizado FROM fuente_sequia_municipal"),
    Fuente("geologicos", "Sismos, deslaves, inundaciones y más (observados)", "Riesgos", "INEGI", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_fenomenos_geologicos"),
    Fuente("ciclones", "Trayectorias de ciclones", "Riesgos", "NOAA", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_ciclones_puntos"),
    Fuente("incendios", "Focos de incendio", "Riesgos", "NASA (FIRMS)", "nacional",
           "SELECT NULL, NULL, NULL, actualizado FROM fuente_firms_focos"),
]
POR_CLAVE = {f.clave: f for f in CATALOGO}

# La base, ya con municipio válido (cruzada contra el marco).
_MUN = """SELECT b.cve_ent, b.cve_mun, b.unidad, b.actualizado
          FROM ({base}) b (cve_ent, cve_mun, unidad, actualizado)
          JOIN municipios m ON m.cve_ent = b.cve_ent AND m.cve_mun = b.cve_mun"""
_ESTADOS = "(SELECT DISTINCT cve_ent FROM municipios)"
_INSERTAR = "INSERT INTO datos_cobertura (fuente, cve_ent, cve_mun, con_dato, total, cargada) "


def _sentencias(f: Fuente) -> list[str]:
    """Las sentencias que dejan las filas de una fuente, de abajo hacia arriba."""
    mun = _MUN.format(base=f.base)
    p = "%(fuente)s"
    if f.nivel == "nacional":
        return [_INSERTAR + f"""SELECT {p}, '', '', 1, NULL, max(b.a)::date
                FROM ({f.base}) b (e, m, u, a) HAVING count(*) > 0"""]
    if f.nivel == "estado":
        return [_INSERTAR + f"""SELECT {p}, b.e, '', 1, 1, max(b.a)::date FROM ({f.base}) b (e, m, u, a)
                WHERE b.e IN {_ESTADOS} GROUP BY b.e"""]
    if f.nivel == "registros":
        return [
            _INSERTAR + f"SELECT {p}, cve_ent, cve_mun, count(DISTINCT unidad), NULL, max(actualizado)::date "
                        f"FROM ({mun}) x GROUP BY cve_ent, cve_mun",
            _INSERTAR + f"""SELECT {p}, b.e, '', count(DISTINCT b.u), NULL, max(b.a)::date FROM ({f.base}) b (e, m, u, a)
                WHERE b.e IN {_ESTADOS} GROUP BY b.e""",
        ]
    if f.nivel == "municipio":
        return [
            _INSERTAR + f"SELECT {p}, cve_ent, cve_mun, 1, 1, max(actualizado)::date FROM ({mun}) x "
                        "GROUP BY cve_ent, cve_mun",
            _INSERTAR + f"""SELECT {p}, e.cve_ent, '', count(c.cve_mun), e.total, max(c.cargada)
                FROM (SELECT cve_ent, count(*) total FROM municipios GROUP BY cve_ent) e
                JOIN datos_cobertura c ON c.fuente = {p} AND c.cve_ent = e.cve_ent AND c.cve_mun <> ''
                GROUP BY e.cve_ent, e.total""",
        ]
    # ageb y manzana: qué parte de las unidades del marco tiene dato.
    marco = "agebs" if f.nivel == "ageb" else "manzanas"
    unidades = f"""SELECT u.cve_ent, u.cve_mun, count(DISTINCT u.cvegeo) con, max(x.actualizado) a
                   FROM ({mun}) x JOIN {marco} u ON u.cvegeo = x.unidad GROUP BY u.cve_ent, u.cve_mun"""
    return [
        _INSERTAR + f"""SELECT {p}, d.cve_ent, d.cve_mun, d.con, t.total, d.a::date FROM ({unidades}) d
            JOIN (SELECT cve_ent, cve_mun, count(*) total FROM {marco} GROUP BY 1, 2) t USING (cve_ent, cve_mun)""",
        _INSERTAR + f"""SELECT {p}, e.cve_ent, '', sum(c.con_dato), e.total, max(c.cargada)
            FROM (SELECT cve_ent, count(*) total FROM {marco} GROUP BY cve_ent) e
            JOIN datos_cobertura c ON c.fuente = {p} AND c.cve_ent = e.cve_ent AND c.cve_mun <> ''
            GROUP BY e.cve_ent, e.total""",
    ]


async def recalcular(pool: AsyncConnectionPool, claves: list[str] | None = None) -> dict[str, int]:
    """Rehace las filas de las fuentes pedidas (todas por omisión), cada una en su
    transacción: una consulta a media cuenta ve lo de antes. Regresa cuántas filas
    quedaron por fuente."""
    salida = {}
    for f in CATALOGO if claves is None else [POR_CLAVE[c] for c in claves]:
        async with pool.connection() as conn, conn.transaction():
            await conn.execute("DELETE FROM datos_cobertura WHERE fuente = %s", (f.clave,))
            for sql in _sentencias(f):
                await conn.execute(sql, {"fuente": f.clave, **f.parametros()})
            cursor = await conn.execute("SELECT count(*) FROM datos_cobertura WHERE fuente = %s", (f.clave,))
            (salida[f.clave],) = await cursor.fetchone()
    return salida


# Comandos del CLI que no cargan nada: no recalculan al terminar (cli.py).
SIN_RECALCULO = {"status", "inventario", "cobertura"}


def registrar(subparsers) -> None:
    """`python -m mapo_core.cli inventario`: recalcula todo a mano."""
    subparsers.add_parser("inventario", help="Recalcula qué datos hay por estado y municipio (/datos)"
                          ).set_defaults(fn=_cli)


async def _cli(_args) -> None:
    from mapo_core.db import get_pool, inicializar_esquema

    await inicializar_esquema()
    for clave, filas in (await recalcular(await get_pool())).items():
        print(f"{clave}: {filas} filas de cobertura")


def catalogo() -> list[dict]:
    return [{"clave": f.clave, "nombre": f.nombre, "tema": f.tema, "origen": f.origen, "nivel": f.nivel,
             "unidad": f.unidad, "nota": f.nota} for f in CATALOGO]


async def cobertura(pool: AsyncConnectionPool, fuente: str, cve_ent: str | None) -> dict:
    """Lo que pinta el plano: por estado o, con `cve_ent`, por municipio de ese estado.
    Una fuente nacional cubre todo; una estatal, vista por municipio, es la del estado."""
    f = POR_CLAVE[fuente]
    por_estado = f.nivel == "estado" or f.solo_estado
    async with pool.connection() as conn:
        if f.nivel == "nacional":
            cursor = await conn.execute(
                "SELECT con_dato, total, cargada::text FROM datos_cobertura WHERE fuente = %s AND cve_ent = ''",
                (fuente,))
            fila = await cursor.fetchone()
            return {"fuente": fuente, "nivel": f.nivel, "por_estado": False, "pais": _valor(fila) if fila else None,
                    "lugares": {}}
        if cve_ent is None or por_estado:
            sql = "SELECT cve_ent, con_dato, total, cargada::text FROM datos_cobertura WHERE fuente = %s AND cve_mun = ''"
            params: tuple = (fuente,)
        else:
            sql = """SELECT cve_ent || cve_mun, con_dato, total, cargada::text FROM datos_cobertura
                     WHERE fuente = %s AND cve_ent = %s AND cve_mun <> ''"""
            params = (fuente, cve_ent)
        cursor = await conn.execute(sql, params)
        lugares = {clave: _valor(resto) for clave, *resto in await cursor.fetchall()}
    if por_estado and cve_ent is not None:
        lugares = {cve_ent: lugares[cve_ent]} if cve_ent in lugares else {}
    return {"fuente": fuente, "nivel": f.nivel, "por_estado": por_estado, "pais": None, "lugares": lugares}


def _valor(fila) -> dict:
    con, total, cargada = fila
    return {"con": con, "total": total, "cargada": cargada}


async def lugar(pool: AsyncConnectionPool, cve_ent: str | None, cve_mun: str | None) -> dict | None:
    """La ficha de un lugar: cada fuente del catálogo con lo que tiene ahí. En el país,
    en cuántos estados hay dato. `None` si el lugar no existe en el marco."""
    async with pool.connection() as conn:
        nombre, estado = "México", None
        if cve_ent:
            cursor = await conn.execute(
                """SELECT e.nombre, (SELECT nombre FROM municipios WHERE cve_ent = %(e)s AND cve_mun = %(m)s)
                   FROM entidades e WHERE e.cve_ent = %(e)s""", {"e": cve_ent, "m": cve_mun})
            fila = await cursor.fetchone()
            if fila is None or (cve_mun and fila[1] is None):
                return None
            estado, nombre = (fila[0], fila[1]) if cve_mun else (None, fila[0])
        columnas = "SELECT fuente, cve_ent, cve_mun, con_dato, total, cargada::text, calculado_en FROM datos_cobertura"
        if cve_ent:
            cursor = await conn.execute(f"{columnas} WHERE cve_ent = '' OR (cve_ent = %s AND cve_mun IN ('', %s))",
                                        (cve_ent, cve_mun or ""))
        else:
            cursor = await conn.execute(f"{columnas} WHERE cve_mun = ''")
        filas = await cursor.fetchall()
        cursor = await conn.execute("SELECT count(DISTINCT cve_ent) FROM municipios")
        (estados_marco,) = await cursor.fetchone()
    por = {}
    calculado = None
    for fuente, e, m, con, total, cargada, en in filas:
        por.setdefault(fuente, {})[(e, m)] = {"con": con, "total": total, "cargada": cargada}
        calculado = max(calculado or en, en)
    fuentes = [_en_lugar(f, por.get(f.clave, {}), cve_ent, cve_mun, estados_marco) for f in CATALOGO]
    return {"lugar": {"cve_ent": cve_ent, "cve_mun": cve_mun, "nombre": nombre, "estado": estado},
            "temas": TEMAS, "fuentes": fuentes, "calculado_en": calculado.isoformat() if calculado else None}


def _en_lugar(f: Fuente, filas: dict, cve_ent: str | None, cve_mun: str | None, estados_marco: int) -> dict:
    """`alcance`: 'lugar' (el dato es de aquí), 'estado' (del estado entero), 'pais'
    (una capa nacional) o None (no hay). En un municipio sin dato, `en_estado` dice si
    la fuente sí está cargada en su estado (no es lo mismo que no haberla cargado)."""
    salida = {"clave": f.clave, "alcance": None, "con": None, "total": None, "cargada": None, "en_estado": None}
    if f.nivel == "nacional":
        fila = filas.get(("", ""))
        return salida | ({"alcance": "pais", "cargada": fila["cargada"]} if fila else {})
    if cve_ent is None:
        con_estados = [v for (e, m), v in filas.items() if e and m == "" and v["con"] > 0]
        if not con_estados:
            return salida
        return salida | {"alcance": "lugar", "con": len(con_estados), "total": estados_marco,
                         "cargada": max((v["cargada"] for v in con_estados if v["cargada"]), default=None)}
    fila = filas.get((cve_ent, cve_mun or ""))
    if fila and fila["con"] > 0:
        return salida | {"alcance": "lugar", **fila}
    estatal = filas.get((cve_ent, ""))
    if cve_mun and (f.nivel == "estado" or f.solo_estado) and estatal and estatal["con"] > 0:
        return salida | {"alcance": "estado", **estatal}
    return salida | {"en_estado": bool(estatal and estatal["con"] > 0)} if cve_mun else salida


async def en_municipios(pool: AsyncConnectionPool, cvegeos: list[str]) -> dict:
    """De cada fuente, en cuántos de estos municipios hay dato (para que /mapa diga, antes de
    poner un acetato, si la zona tiene o no). Las de estado cuentan los municipios de los
    estados con dato; las nacionales, todos."""
    estados = sorted({c[:2] for c in cvegeos})
    async with pool.connection() as conn:
        muns = dict(await (await conn.execute(
            """SELECT fuente, count(*) FROM datos_cobertura
               WHERE cve_mun <> '' AND con_dato > 0 AND cve_ent || cve_mun = ANY(%(c)s) GROUP BY fuente""",
            {"c": cvegeos})).fetchall())
        por_estado: dict[str, set[str]] = {}
        for fuente, ent in await (await conn.execute(
                "SELECT fuente, cve_ent FROM datos_cobertura WHERE cve_mun = '' AND con_dato > 0"
                " AND cve_ent = ANY(%(e)s)", {"e": estados})).fetchall():
            por_estado.setdefault(fuente, set()).add(ent)
        pais = {f for (f,) in await (await conn.execute(
            "SELECT fuente FROM datos_cobertura WHERE cve_ent = '' AND con_dato > 0")).fetchall()}
    salida = {}
    for f in CATALOGO:
        if f.nivel == "nacional":
            salida[f.clave] = len(cvegeos) if f.clave in pais else 0
        elif f.nivel == "estado" or f.solo_estado:
            salida[f.clave] = sum(c[:2] in por_estado.get(f.clave, ()) for c in cvegeos)
        else:
            salida[f.clave] = muns.get(f.clave, 0)
    return {"municipios": len(cvegeos), "fuentes": salida, "nombres": {f.clave: f.nombre for f in CATALOGO}}
