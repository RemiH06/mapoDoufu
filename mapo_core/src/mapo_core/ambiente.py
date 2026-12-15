"""El papel "Clima y ambiente" de /perfil (sesión 32, docs/producto/perfil.md), aparte
del perfil para no hacerlo esperar: el clima de referencia de INEGI, ERA5 por mes y
por hora (ambiente_era5.py) y aire, agua y salud (ambiente_agua.py). Cada apartado con
su fuente y su nivel; ninguno se resume en un puntaje."""

from mapo_core import ambiente_agua as agua
from mapo_core import ambiente_era5 as era5
from mapo_core import ambiente_inegi as inegi
from mapo_core import husos
from mapo_core import zona as zona_comun
from mapo_core.perfil import ENTEROS, ConsultaInvalida, filas_de

# Capas de área: qué parte de la zona cae en cada clase.
AREAS = ("clima", "humedad_suelo", "canicula", "provincia_fisiografica", "subprovincia_fisiografica", "topoforma")
# Capas de línea: el rango de las que cruzan la zona o, si ninguna, la más cercana.
LINEAS = {"isoyeta": "mm", "isoterma": "°C", "evapotranspiracion": "mm"}
MAX_CLASES = 4
# Una zona grande se simplifica a unos 200 m antes de cortar: los mapas son a 1:1 000 000,
# con una precisión de cientos de metros. En Jalisco da los mismos porcentajes a dos
# decimales y el clima baja de 10 s a menos de uno. Una colonia no se toca.
SIMPLIFICAR_M2, TOLERANCIA = 1e9, 0.002


def _clases(filas: list[dict], total: float) -> list[dict]:
    orden = sorted(filas, key=lambda r: -r["m2"])
    clases = [{"clave": r["clave"], "nombre": r["nombre"], "pct": round(100 * r["m2"] / total, 1)} for r in orden[:MAX_CLASES]]
    resto = sum(r["m2"] for r in orden[MAX_CLASES:])
    if resto:
        clases.append({"clave": None, "nombre": f"{len(orden) - MAX_CLASES} más", "pct": round(100 * resto / total, 1)})
    return clases


async def clima_inegi(conn, z: dict) -> dict:
    sql, params = zona_comun.geom_sql(z)
    # Lo que cae entero dentro solo se mide; solo se corta lo de la orilla.
    areas = await filas_de(conn, f"""
        WITH g AS MATERIALIZED (
               SELECT CASE WHEN ST_Area(geom::geography) > {SIMPLIFICAR_M2}
                           THEN ST_SimplifyPreserveTopology(geom, {TOLERANCIA}) ELSE geom END AS geom
               FROM ({sql}) g0),
             z AS MATERIALIZED (SELECT ST_MakeValid(geom) AS geom, ST_Area(geom::geography) AS m2 FROM g)
        SELECT t.capa, t.clave, t.nombre, max(z.m2) AS total,
               sum(CASE WHEN ST_CoveredBy(t.geom, z.geom) THEN ST_Area(t.geom::geography)
                        ELSE ST_Area(ST_Intersection(ST_MakeValid(t.geom), z.geom)::geography) END) AS m2
        FROM fuente_inegi_tematico t, z
        WHERE t.capa = ANY(%(capas)s) AND t.geom && z.geom AND ST_Intersects(t.geom, z.geom)
        GROUP BY 1, 2, 3""", {**params, "capas": list(AREAS)})
    salida = {}
    for capa in AREAS:
        filas = [r for r in areas if r["capa"] == capa and r["m2"]]
        if filas:
            salida[capa] = _clases(filas, filas[0]["total"])
    canicula = sum(c["pct"] for c in salida.pop("canicula", []))
    salida["canicula_pct"] = round(canicula, 1)
    lineas = await filas_de(conn, f"""
        WITH z AS MATERIALIZED ({sql})
        SELECT capa, min(valor) AS desde, max(valor) AS hasta, NULL::float AS km FROM fuente_inegi_tematico t, z
        WHERE t.capa = ANY(%(capas)s) AND t.valor IS NOT NULL AND t.geom && z.geom AND ST_Intersects(t.geom, z.geom)
        GROUP BY 1""", {**params, "capas": list(LINEAS)})
    for capa in LINEAS.keys() - {r["capa"] for r in lineas}:
        lineas += await filas_de(conn, f"""
            WITH z AS MATERIALIZED ({sql})
            SELECT capa, valor AS desde, valor AS hasta,
                   round(ST_Distance(t.geom::geography, z.geom::geography) / 1000) AS km
            FROM fuente_inegi_tematico t, z WHERE t.capa = %(capa)s AND t.valor IS NOT NULL
            ORDER BY t.geom <-> ST_Centroid(z.geom) LIMIT 1""", {**params, "capa": capa})
    salida["lineas"] = {r["capa"]: {"desde": r["desde"], "hasta": r["hasta"], "km": r["km"], "unidad": LINEAS[r["capa"]]}
                        for r in lineas}
    return salida


async def clima_hora(pool, z: dict) -> dict | None:
    """El viento y la temperatura de ERA5 de la zona a cada hora de junio y diciembre, para el 3D de /mapa."""
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
        if resuelta is None or not resuelta["municipios"]:
            return None
        muns = [m["cvegeo"] for m in resuelta["municipios"]]
        estados = resuelta["estados"]
        f = await era5.fuente(conn, z["tipo"], muns, estados)
        return await era5.clima_hora(conn, f, husos.de_zona(estados, muns))


async def ambiente(pool, z: dict) -> dict | None:
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
        if resuelta is None or not resuelta["municipios"]:
            return None
        if z["tipo"] not in ENTEROS and (motivo := zona_comun.demasiado_grande(resuelta["km2"])):
            raise ConsultaInvalida(motivo)
        muns = [m["cvegeo"] for m in resuelta["municipios"]]
        estados = resuelta["estados"]
        f = await era5.fuente(conn, z["tipo"], muns, estados)
        return {
            "zona": {"clave": resuelta["clave"], "nombre": resuelta["nombre"], "estados": estados},
            "clima": {**await clima_inegi(conn, z), "normales": await inegi.normales(conn, f),
                      "extremos": await inegi.extremos(conn, z)},
            "era5": {**f, "mensual": await era5.mensual(conn, f), "viento": await era5.viento(conn, f, estados),
                     "temperatura_hora": await era5.temperatura_hora(conn, f, estados),
                     "sesgo": await era5.sesgo(conn, estados)},
            "aire": await agua.aire(conn, z, estados),
            "agua": {"renameca": await agua.renameca(conn, z), "cloracion": await agua.cloracion(conn, muns)},
            "salud": await agua.salud(conn, estados),
        }
