"""Las normales 1902-2011 y los extremos por estación de INEGI en el papel "Clima y
ambiente" de /perfil (docs/fuentes/inegi-climas.md, docs/producto/perfil.md)."""

from mapo_core.perfil import filas_de
from mapo_core.zona import partida_sql

CERCA_ESTACION_M = 10_000
MAX_ESTACIONES = 2
# Un índice que casi no pasa en la estación, o que pasa casi todos los días, no tiene
# tendencia que contar aunque INEGI la marque significativa: las noches tropicales de
# Guadalajara son 0.9 al año y los días de más de 25 °C de Puerto Vallarta, 361.
MINIMO = {"prcptot": 50.0}
MINIMO_DIAS = 5.0


async def normales(conn, f: dict) -> dict | None:
    """De los municipios o el estado de la zona (el mismo nivel que ERA5). Con varios, las
    continuas se promedian pesadas por pixeles y las clases se juntan igual."""
    filas = await filas_de(conn, """
        SELECT variable, valor, minimo, maximo, clases, celdas FROM fuente_inegi_climas
        WHERE nivel = %(n)s AND clave = ANY(%(c)s)""", {"n": f["nivel"], "c": f["claves"]})
    if not filas:
        return None
    salida = {}
    for variable in {r["variable"] for r in filas}:
        de = [r for r in filas if r["variable"] == variable]
        peso = sum(max(r["celdas"], 1) for r in de)
        if de[0]["clases"] is None:
            salida[variable] = {
                "valor": round(sum(r["valor"] * max(r["celdas"], 1) for r in de) / peso, 1),
                "minimo": round(min(r["minimo"] for r in de), 1), "maximo": round(max(r["maximo"] for r in de), 1)}
        else:
            juntas: dict[str, float] = {}
            for r in de:
                for clase, pct in r["clases"].items():
                    juntas[clase] = juntas.get(clase, 0) + pct * max(r["celdas"], 1) / peso
            salida[variable] = {"clases": sorted(([k, round(v, 1)] for k, v in juntas.items()), key=lambda x: -x[1])}
    return salida


def tendencia(indice: str, promedio: float | None, cambio: float | None, significativa: bool | None) -> str | None:
    """Cómo se lee la tendencia: None si el índice casi no pasa ahí."""
    if promedio is None or promedio < MINIMO.get(indice, MINIMO_DIAS) or cambio is None:
        return None
    if indice != "prcptot" and promedio > 365 - MINIMO_DIAS:
        return None
    return "significativa" if significativa else "no significativa"


async def extremos(conn, z: dict) -> list[dict]:
    """Las estaciones dentro de la zona o a menos de 10 km, las de registro más largo."""
    partida, params = partida_sql(z)
    filas = await filas_de(conn, f"""
        WITH {partida},
        cerca AS (SELECT DISTINCT ON (e.estacion) e.estacion,
                         (SELECT min(ST_Distance(e.geom::geography, zs.g::geography)) FROM zs
                          WHERE zs.g && ST_Expand(e.geom, %(grados)s)) AS m
                  FROM fuente_inegi_extremos e
                  WHERE e.geom && ST_Expand((SELECT geom FROM z), %(grados)s)),
        elegidas AS (SELECT c.estacion, c.m FROM cerca c JOIN fuente_inegi_extremos e USING (estacion)
                     WHERE c.m <= {CERCA_ESTACION_M}
                     GROUP BY c.estacion, c.m ORDER BY max(e.fin - e.inicio) DESC, c.m LIMIT {MAX_ESTACIONES})
        SELECT e.*, el.m FROM fuente_inegi_extremos e JOIN elegidas el USING (estacion)
        ORDER BY el.m, e.estacion""", {**params, "grados": CERCA_ESTACION_M / 111_000 * 1.5})
    estaciones: dict[str, dict] = {}
    for r in filas:
        e = estaciones.setdefault(r["estacion"], {
            "nombre": r["nombre"], "inicio": r["inicio"], "fin": r["fin"], "km": round(r["m"] / 1000, 1), "indices": {}})
        e["indices"][r["indice"]] = {
            "promedio": r["promedio"], "cambio": r["cambio_periodo"],
            "tendencia": tendencia(r["indice"], r["promedio"], r["cambio_periodo"], r["significativa"])}
    return list(estaciones.values())
