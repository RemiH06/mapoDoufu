"""Caminabilidad por manzana y por AGEB (docs/producto/caminabilidad.md): cada componente por
separado y con su método, nunca un puntaje que los junte.

    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente caminabilidad
    python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente ambiente_manzana

- Por manzana: el entorno urbano de INEGI (`entorno_urbano.py`), y la temperatura de superficie,
  el dosel (`scripts/caminabilidad/ambiente_manzanas.py`) y la sombra de los edificios
  (`sombra.py`) donde hay rásteres: los lugares terminados de
  `scripts/caminabilidad/lugares.csv`.
- Por AGEB: cruces de calles por km² y calles sin salida (OSM,
  `scripts/caminabilidad/nodos_red.py`), perímetro mediano de sus manzanas y la mezcla de sus
  negocios de DENUE, y el viento (`viento.py`). Una manzana sola tiene dos a cuatro cruces: por eso van por AGEB.
"""

from __future__ import annotations

import csv
import gzip
from pathlib import Path

from psycopg_pool import AsyncConnectionPool

from mapo_core import crudos as c
from mapo_core import rubros
from mapo_core import sombra
from mapo_core import zona as zona_comun
from mapo_core.consultas import TOLERANCIA_SIMPLIFICACION, dibujo, feature
from mapo_core.db import get_pool

NODOS = "caminabilidad/nodos_red.csv.gz"
AMBIENTE = "caminabilidad/ambiente_manzanas.csv"
MINIMO_NODOS = 3_000_000  # el país, el 2026-12-06: 5.3 millones
MINIMO_AMBIENTE = 750_000  # con las 23 primeras metrópolis, 755 mil
GRANDE = 15_000  # habitantes: de aquí para arriba, "ver cuáles" nombra la localidad
# Dos nodos a esta distancia o menos son el mismo cruce: una avenida de dos cuerpos o una
# glorieta dan varios. Lo mismo que consolidate_intersections de OSMnx.
JUNTAR_M = 12
# Con menos negocios la mezcla no dice nada: queda sin dato.
MINIMO_NEGOCIOS = 10
# Arriba de esto, una capa por manzana pesa más de lo que el plano mueve con fluidez.
MAX_MANZANAS = 30_000


class ConsultaInvalida(ValueError):
    """La zona pide más manzanas de las que se pintan."""


# Sombra de los edificios sobre la franja de banqueta: junio y diciembre, a las 9, 12 y 15 h.
HORAS_SOMBRA = ("sombra_jun_09", "sombra_jun_12", "sombra_jun_15", "sombra_dic_09", "sombra_dic_12", "sombra_dic_15")
# Clave del indicador: (nivel, expresión SQL, unidad). Constantes: nunca del usuario.
INDICADORES = {
    "banqueta": ("manzana", "e.banqueta", "%"),
    "rampa": ("manzana", "e.rampa", "%"),
    "paso_peatonal": ("manzana", "e.paso_peatonal", "%"),
    "arboles": ("manzana", "e.arboles", "%"),
    "alumbrado": ("manzana", "e.alumbrado", "%"),
    "restriccion_peatones": ("manzana", "e.restriccion_peatones", "%"),
    "recubrimiento": ("manzana", "e.recubrimiento", "%"),
    "temperatura": ("manzana", "round(am.lst_c::numeric, 1)", "°C"),
    "dosel": ("manzana", "round(am.dosel_franja_pct::numeric, 1)", "%"),
    "cruces": ("ageb", "round((k.cruces / nullif(k.km2, 0))::numeric)", "por km²"),
    "puntas": ("ageb", "round((100.0 * k.puntas / nullif(k.cruces + k.puntas, 0))::numeric)", "%"),
    "mezcla": ("ageb", "round(k.mezcla::numeric, 2)", ""),
    "perimetro": ("ageb", "round(k.perimetro_manzana_m::numeric)", "m"),
    "altura": ("manzana", "round(s.altura_media_m::numeric, 1)", "m"),
    **{h: ("manzana", f"round(s.{h}::numeric, 1)", "%") for h in HORAS_SOMBRA},
    # Sesión 41: árboles, relieve y todo junto (`sombra.cargar_total`).
    "copa": ("manzana", "round(t.copa_pct::numeric, 1)", "%"),
    **{h: ("manzana", f"round(t.{h}::numeric, 1)", "%") for h in sombra.HORAS_TOTAL},
    "viento": ("ageb", "round(v.viento_ms::numeric, 1)", "m/s"),
    # Sesión 43: en metros de calle (`calles.py`), con los dos lados de cada tramo.
    "alumbrado_calle": ("manzana", "round((100.0 * f.m_alumbrado_calle / nullif(f.m_alumbrado_calle_dato, 0))::numeric)",
                        "%"),
    # Sesión 45: lo demás del censo en metros de frente, de su lado (`<elemento>_metros`).
    **{f"{e}_metros": ("manzana", f"round((100.0 * f.m_{e} / nullif(f.m_{e}_dato, 0))::numeric)", "%")
       for e in ("banqueta", "rampa", "paso_peatonal", "arboles", "restriccion_peatones")},
}
# Los del entorno que van a la cédula de /perfil, en su orden.
ENTORNO_PERFIL = ("banqueta", "rampa", "paso_peatonal", "arboles", "alumbrado", "restriccion_peatones")


# ---------------------------------------------------------------- carga

async def cargar(crudos: Path) -> dict:
    """Red y mezcla por AGEB, en una transacción: si algo falla, queda lo de antes."""
    ruta = crudos / NODOS
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: correr scripts/caminabilidad/nodos_red.py")
    sectores = sorted(rubros.sectores())
    pool = await get_pool()
    async with pool.connection() as conn, conn.transaction():
        await conn.execute("CREATE TEMP TABLE nodos_red (id bigint, lon float8, lat float8, grado int) ON COMMIT DROP")
        async with conn.cursor().copy("COPY nodos_red FROM STDIN WITH (FORMAT csv, HEADER true)") as copia:
            with gzip.open(ruta, "rb") as f:
                while bloque := f.read(1 << 20):
                    await copia.write(bloque)
        (n,) = await (await conn.execute("SELECT count(*) FROM nodos_red")).fetchone()
        if n < MINIMO_NODOS:
            raise c.CrudoFaltante(f"solo {n} nodos de la red: se esperan más de {MINIMO_NODOS}")
        await conn.execute("CREATE TEMP TABLE clase_sector (clase text PRIMARY KEY, sector text) ON COMMIT DROP")
        async with conn.cursor().copy("COPY clase_sector FROM STDIN") as copia:
            for nombre, clase in rubros.clases().items():
                await copia.write_row((nombre, clase.sector))
        await conn.execute("DELETE FROM fuente_caminabilidad_ageb")
        await conn.execute(_SQL_RED, {"juntar": JUNTAR_M, "k": len(sectores), "minimo": MINIMO_NEGOCIOS})
        (agebs, con_cruces, con_mezcla) = await (await conn.execute(
            "SELECT count(*), count(*) FILTER (WHERE cruces > 0), count(mezcla) FROM fuente_caminabilidad_ageb")).fetchone()
    return {"nodos": n, "agebs": agebs, "con_cruces": con_cruces, "con_mezcla": con_mezcla}


# Cada nodo en la AGEB que lo cubre. Los cruces se juntan dentro de su AGEB (en metros, con la
# cónica de México, EPSG:6372). La mezcla es la entropía de los sectores de Mapo de los
# negocios, dividida entre la de todos los sectores por igual: 0 es un solo sector, 1 todos.
_SQL_RED = """
    WITH n AS (
        SELECT id, max(grado) AS grado, ST_SetSRID(ST_MakePoint(min(lon), min(lat)), 4326) AS g
        FROM nodos_red GROUP BY id),
    na AS (
        SELECT a.cvegeo, n.grado, n.g FROM n JOIN agebs a ON a.geom && n.g AND ST_Covers(a.geom, n.g)),
    cl AS (
        SELECT cvegeo, ST_ClusterDBSCAN(ST_Transform(g, 6372), %(juntar)s, 1) OVER (PARTITION BY cvegeo) AS k
        FROM na WHERE grado >= 3),
    red AS (SELECT cvegeo, count(DISTINCT k) AS cruces FROM cl GROUP BY cvegeo),
    puntas AS (SELECT cvegeo, count(*) AS puntas FROM na WHERE grado = 1 GROUP BY cvegeo),
    per AS (
        SELECT ageb, percentile_cont(0.5) WITHIN GROUP (ORDER BY ST_Perimeter(geom::geography)) AS p
        FROM manzanas GROUP BY ageb),
    neg AS (
        SELECT a.cvegeo, cs.sector, count(*) AS n
        FROM fuente_denue_negocios d
        JOIN clase_sector cs ON cs.clase = d.clase_actividad
        JOIN agebs a ON a.geom && ST_SetSRID(ST_MakePoint(d.lon, d.lat), 4326)
             AND ST_Covers(a.geom, ST_SetSRID(ST_MakePoint(d.lon, d.lat), 4326))
        WHERE d.lon IS NOT NULL AND d.lat IS NOT NULL
        GROUP BY a.cvegeo, cs.sector),
    mez AS (
        SELECT cvegeo, sum(n) AS negocios, count(*) AS sectores,
               -sum(p * ln(p)) / ln(%(k)s) AS mezcla
        FROM (SELECT cvegeo, n, n::float / sum(n) OVER (PARTITION BY cvegeo) AS p FROM neg) q
        GROUP BY cvegeo)
    INSERT INTO fuente_caminabilidad_ageb
        (cvegeo, cve_ent, cve_mun, km2, cruces, puntas, perimetro_manzana_m, negocios, sectores, mezcla)
    SELECT a.cvegeo, a.cve_ent, a.cve_mun, ST_Area(a.geom::geography) / 1e6,
           coalesce(red.cruces, 0), coalesce(puntas.puntas, 0), per.p,
           coalesce(mez.negocios, 0), coalesce(mez.sectores, 0),
           CASE WHEN mez.negocios >= %(minimo)s THEN round(mez.mezcla::numeric, 3) END
    FROM agebs a
    LEFT JOIN red USING (cvegeo) LEFT JOIN puntas USING (cvegeo) LEFT JOIN mez USING (cvegeo)
    LEFT JOIN per ON per.ageb = a.cvegeo
"""


def leer_ambiente(ruta: Path) -> list[list]:
    def num(v: str) -> float | None:
        return float(v) if v not in ("", "nan") else None

    with open(ruta, encoding="utf-8", newline="") as f:
        filas = [[r["cvegeo"], r["metropoli"], num(r["lst_c"]), int(r["px_lst"]), num(r["dosel_franja_pct"]),
                  num(r["dosel_manzana_pct"])] for r in csv.DictReader(f)]
    if any(len(r[0]) != 16 for r in filas):
        raise c.CrudoFaltante(f"{ruta.name}: hay claves de manzana que no son de 16")
    return filas


async def cargar_ambiente(crudos: Path) -> dict:
    ruta = crudos / AMBIENTE
    if not ruta.exists():
        raise c.CrudoFaltante(f"No está {ruta}: correr scripts/caminabilidad/ambiente_manzanas.py")
    filas = leer_ambiente(ruta)
    if len(filas) < MINIMO_AMBIENTE:
        raise c.CrudoFaltante(f"solo {len(filas)} manzanas con temperatura y dosel")
    n = await c.reemplazar("fuente_ambiente_manzana", ["cvegeo", "metropoli", "lst_c", "px_lst", "dosel_franja_pct",
                                                      "dosel_manzana_pct"], filas)
    return {"manzanas": n, **sombra.cuantos(f[1] for f in filas)}


# ---------------------------------------------------------------- /mapa

async def capa(pool: AsyncConnectionPool, indicador: str, zona: dict) -> list[dict]:
    """Cada manzana o AGEB de la zona con el valor del indicador en `valor_choropleth`;
    `null` donde no hay dato (lo rural no tiene entorno urbano; sin rásteres, sin calor)."""
    nivel, expr, _ = INDICADORES[indicador]
    alias = "m" if nivel == "manzana" else "a"
    cte, donde, params = zona_comun.filtro_agebs(zona, alias)
    previo = f"WITH {cte} " if cte else ""
    async with pool.connection() as conn:
        if nivel == "manzana":
            (n,) = await (await conn.execute(f"{previo}SELECT count(*) FROM manzanas m WHERE {donde}", params)).fetchone()
            if n > MAX_MANZANAS:
                raise ConsultaInvalida(f"La zona tiene {n:,} manzanas y por manzana se pintan hasta {MAX_MANZANAS:,}:"
                                       " elige un municipio o una colonia.")
            sql = f"""{previo}SELECT m.cvegeo, ST_AsGeoJSON(m.geom, 5), {expr}, m.pobtot
                FROM manzanas m
                LEFT JOIN fuente_entorno_manzana e ON e.cvegeo = m.cvegeo
                LEFT JOIN fuente_ambiente_manzana am ON am.cvegeo = m.cvegeo
                LEFT JOIN fuente_sombra_manzana s ON s.cvegeo = m.cvegeo
                LEFT JOIN fuente_sombra_total_manzana t ON t.cvegeo = m.cvegeo
                LEFT JOIN fuente_frentes_manzana f ON f.cvegeo = m.cvegeo
                WHERE {donde} ORDER BY m.cvegeo"""
        else:
            sql = f"""{previo}SELECT a.cvegeo, ST_AsGeoJSON({dibujo('a')}, 5), {expr}, NULL::int
                FROM agebs a LEFT JOIN fuente_caminabilidad_ageb k ON k.cvegeo = a.cvegeo
                LEFT JOIN fuente_viento_ageb v ON v.cvegeo = a.cvegeo
                WHERE {donde} ORDER BY a.cvegeo"""
        filas = await (await conn.execute(sql, params | {"tolerancia": TOLERANCIA_SIMPLIFICACION})).fetchall()
    return [feature(cvegeo, cvegeo, geom, {"nivel": nivel, "valor_choropleth": None if v is None else float(v),
                                           "pobtot": pob})
            for cvegeo, geom, v, pob in filas if geom is not None]


async def medidas(pool: AsyncConnectionPool) -> dict:
    """Dónde hay edificios y sombra por manzana: `metropolis` (`clave` y `nombre` corto, "Tampico", sin
    "Zona metropolitana de") por nombre, y `localidades` fuera de ellas contadas por `estado`: `cuantas`
    son y `grandes`, los nombres de las de GRANDE habitantes o más (son miles: no se nombran todas). La
    columna `metropoli` trae la clave de una o la de INEGI, de 9 dígitos, de la otra. Sin que cuenten
    los acentos."""
    async with pool.connection() as conn:
        filas = await (await conn.execute(
            """SELECT s.metropoli, regexp_replace(coalesce(m.nombre, l.nombre, s.metropoli),
                   '^(Zona metropolitana|Zona conurbada|Metrópoli municipal) de (la )?| \\[.*\\]$', ''), e.nombre,
                   l.pobtot
               FROM (SELECT DISTINCT metropoli FROM fuente_sombra_manzana) s
               LEFT JOIN metropolis m ON m.clave = s.metropoli
               LEFT JOIN localidades l ON l.cvegeo = s.metropoli
               LEFT JOIN entidades e ON e.cve_ent = left(s.metropoli, 2)""")).fetchall()
    orden = zona_comun.normalizar
    metropolis = [{"clave": c, "nombre": n} for c, n, *_ in filas if not c.isdigit()]
    estados: dict[str, list] = {}
    for clave, nombre, estado, gente in filas:
        if clave.isdigit():
            estados.setdefault(estado or "", []).append((nombre, gente or 0))
    return {"metropolis": sorted(metropolis, key=lambda m: orden(m["nombre"])),
            "localidades": [{"estado": e, "cuantas": len(suyas),
                             "grandes": sorted((n for n, g in suyas if g >= GRANDE), key=orden)}
                            for e, suyas in sorted(estados.items(), key=lambda x: orden(x[0]))]}


# Con gente a esta distancia del centro del plano (grados, unos 500 m), el 3D no se mueve.
CERCA = 0.005
# Lado del cuadro en que se junta la gente para hallar dónde vive más (grados, unos 2 km).
CUADRO = 0.02


async def centro_3d(pool: AsyncConnectionPool, zona: dict, lat: float, lon: float,
                    caja: tuple[float, float, float, float]) -> list[float] | None:
    """A dónde acercar los edificios en 3D: el punto [lon, lat] con más gente de lo que se ve
    (`caja`: oeste, sur, este, norte) de la zona, entre las AGEB que tienen edificios medidos.
    `None` si ya vive gente en el centro del plano o si no hay edificios a la vista. El centro de
    un municipio grande suele ser campo: el de Culiacán cae a 30 km de la ciudad."""
    cte, donde, params = zona_comun.filtro_agebs(zona, "a")
    previo = f"{cte}, " if cte else ""
    sql = f"""WITH {previo}vivas AS (
            SELECT c.pobtot, ST_PointOnSurface(a.geom) AS p,
                   ST_DWithin(a.geom, ST_SetSRID(ST_MakePoint(%(lon)s, %(lat)s), 4326), %(cerca)s) AS cerca
            FROM agebs a JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo AND c.nivel = 'ageb'
            WHERE {donde} AND c.pobtot > 0
              AND a.geom && ST_MakeEnvelope(%(oeste)s, %(sur)s, %(este)s, %(norte)s, 4326)
              AND EXISTS (SELECT 1 FROM manzanas m JOIN fuente_sombra_manzana s ON s.cvegeo = m.cvegeo
                          WHERE m.ageb = a.cvegeo AND s.edificio_pct IS NOT NULL))
        SELECT (array_agg(ST_X(p) ORDER BY pobtot DESC))[1], (array_agg(ST_Y(p) ORDER BY pobtot DESC))[1]
        FROM vivas WHERE NOT (SELECT coalesce(bool_or(cerca), false) FROM vivas)
        GROUP BY floor(ST_X(p) / %(cuadro)s), floor(ST_Y(p) / %(cuadro)s)
        ORDER BY sum(pobtot) DESC LIMIT 1"""
    oeste, sur, este, norte = caja
    async with pool.connection() as conn:
        fila = await (await conn.execute(sql, params | {
            "lat": lat, "lon": lon, "cerca": CERCA, "cuadro": CUADRO,
            "oeste": oeste, "sur": sur, "este": este, "norte": norte})).fetchone()
    return [round(fila[0], 5), round(fila[1], 5)] if fila else None


# ---------------------------------------------------------------- /perfil

async def resumen(conn, zona: dict) -> dict | None:
    """Lo de la zona para la cédula de /perfil: gente por manzana con todos, algunos o ningún
    frente con cada elemento; la red, la mezcla y el viento de sus AGEB; y calor, dosel, altura
    y sombra de los edificios si los hay. Medianas de las manzanas con dato."""
    cte, donde, params = zona_comun.filtro_agebs(zona, "m")
    previo = f"WITH {cte} " if cte else ""
    tramos = ", ".join(
        f"sum(coalesce(m.pobtot, 0)) FILTER (WHERE e.{c} = 100) AS {c}_todos,"
        f" sum(coalesce(m.pobtot, 0)) FILTER (WHERE e.{c} > 0 AND e.{c} < 100) AS {c}_algunos,"
        f" sum(coalesce(m.pobtot, 0)) FILTER (WHERE e.{c} = 0) AS {c}_ninguno"
        for c in ENTORNO_PERFIL)
    sombras = ", ".join(f"percentile_cont(0.5) WITHIN GROUP (ORDER BY s.{h}) AS {h}" for h in HORAS_SOMBRA)
    cur = await conn.execute(f"""{previo}SELECT count(*) AS manzanas, count(e.cvegeo) AS con_entorno,
               sum(m.pobtot) AS personas, sum(m.pobtot) FILTER (WHERE e.cvegeo IS NOT NULL) AS personas_entorno,
               count(am.cvegeo) AS con_ambiente,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY am.lst_c) AS lst,
               percentile_cont(0.1) WITHIN GROUP (ORDER BY am.lst_c) AS lst_p10,
               percentile_cont(0.9) WITHIN GROUP (ORDER BY am.lst_c) AS lst_p90,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY am.dosel_franja_pct) AS dosel,
               count(s.sombra_dic_09) AS con_sombra,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY s.altura_media_m) AS altura, {sombras}, {tramos}
        FROM manzanas m
        LEFT JOIN fuente_entorno_manzana e ON e.cvegeo = m.cvegeo
        LEFT JOIN fuente_ambiente_manzana am ON am.cvegeo = m.cvegeo
        LEFT JOIN fuente_sombra_manzana s ON s.cvegeo = m.cvegeo
        WHERE {donde}""", params)
    cols = [d.name for d in cur.description]
    f = dict(zip(cols, await cur.fetchone(), strict=True))
    if not f["manzanas"]:
        return None
    salida = {"anio": 2020, "manzanas": f["manzanas"], "con_entorno": f["con_entorno"],
              "personas": f["personas"], "personas_entorno": f["personas_entorno"],
              "entorno": [{"clave": c, "todos": f[f"{c}_todos"] or 0, "algunos": f[f"{c}_algunos"] or 0,
                           "ninguno": f[f"{c}_ninguno"] or 0} for c in ENTORNO_PERFIL] if f["con_entorno"] else None,
              "ambiente": {"manzanas": f["con_ambiente"], "temperatura_c": _r(f["lst"]),
                           "temperatura_p10": _r(f["lst_p10"]), "temperatura_p90": _r(f["lst_p90"]),
                           "dosel_franja_pct": _r(f["dosel"])} if f["con_ambiente"] else None,
              "sombra": {"manzanas": f["con_sombra"], "altura_m": _r(f["altura"]),
                         **{h: _r(f[h]) for h in HORAS_SOMBRA}} if f["con_sombra"] else None}
    salida["red"] = await _red(conn, zona)
    salida["viento"] = await _viento(conn, zona)
    return salida


def _r(x) -> float | None:
    return None if x is None else round(float(x), 1)


async def _red(conn, zona: dict) -> dict | None:
    cte, donde, params = zona_comun.filtro_agebs(zona, "a")
    previo = f"WITH {cte} " if cte else ""
    cur = await conn.execute(f"""{previo}SELECT count(*) AS agebs, sum(k.km2) AS km2, sum(k.cruces) AS cruces,
               sum(k.puntas) AS puntas, sum(k.negocios) AS negocios,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY k.mezcla) AS mezcla,
               count(k.mezcla) AS con_mezcla,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY k.perimetro_manzana_m) AS perimetro
        FROM agebs a JOIN fuente_caminabilidad_ageb k ON k.cvegeo = a.cvegeo WHERE {donde}""", params)
    cols = [d.name for d in cur.description]
    f = dict(zip(cols, await cur.fetchone(), strict=True))
    if not f["agebs"]:
        return None
    vias = f["cruces"] + f["puntas"]
    return {"agebs": f["agebs"], "cruces_km2": round(f["cruces"] / f["km2"]) if f["km2"] else None,
            "puntas_pct": round(100 * f["puntas"] / vias) if vias else None,
            "perimetro_manzana_m": None if f["perimetro"] is None else round(f["perimetro"]),
            "negocios": f["negocios"], "mezcla": None if f["mezcla"] is None else round(f["mezcla"], 2),
            "agebs_con_mezcla": f["con_mezcla"]}


async def _viento(conn, zona: dict) -> dict | None:
    cte, donde, params = zona_comun.filtro_agebs(zona, "a")
    previo = f"WITH {cte} " if cte else ""
    cur = await conn.execute(f"""{previo}SELECT count(v.viento_ms),
               percentile_cont(0.5) WITHIN GROUP (ORDER BY v.viento_ms),
               min(v.viento_ms), max(v.viento_ms)
        FROM agebs a JOIN fuente_viento_ageb v ON v.cvegeo = a.cvegeo WHERE {donde}""", params)
    n, med, lo, hi = await cur.fetchone()
    return {"agebs": n, "viento_ms": _r(med), "min_ms": _r(lo), "max_ms": _r(hi)} if n else None
