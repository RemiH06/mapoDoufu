"""El grado de rezago social (CONEVAL) o de marginación urbana (CONAPO) de cada AGEB de
una zona, para pintarlo en /mapa (docs/producto/escalas.md, "Grados"). Es el grado tal
como lo publica cada institución, de 2020: Mapo no lo recalcula ni lo junta con el otro.

Cada AGEB trae el grado con su nombre y como número de 1 (muy bajo) a 5 (muy alto) en
`valor_choropleth`, para que el plano lo pinte por clases como la coropleta. Una AGEB que
la fuente no publica trae `null`: queda sin dato, nunca en "muy bajo".
"""

from __future__ import annotations

from psycopg_pool import AsyncConnectionPool

from mapo_core import marginacion_urbana, rezago_social
from mapo_core import zona as zona_comun
from mapo_core.consultas import TOLERANCIA_SIMPLIFICACION, dibujo, feature

# Tabla y grados de cada fuente: constantes, nunca del usuario.
FUENTES = {
    "rezago": ("fuente_rezago_social_ageb", rezago_social.GRADOS),
    "marginacion": ("fuente_marginacion_ageb", marginacion_urbana.GRADOS),
}


async def agebs(pool: AsyncConnectionPool, fuente: str, zona: dict) -> list[dict]:
    """Las AGEB de la zona (las que tienen su punto de dentro en ella) con su grado y la
    población que publica la fuente."""
    tabla, grados = FUENTES[fuente]
    cte, donde, params = zona_comun.filtro_agebs(zona)
    previo = f"WITH {cte} " if cte else ""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""{previo}SELECT a.cvegeo, ST_AsGeoJSON({dibujo('a')}, 5), g.grado, g.pobtot
                FROM agebs a LEFT JOIN {tabla} g ON g.cvegeo = a.cvegeo
                WHERE {donde}
                ORDER BY a.cvegeo""",
            params | {"tolerancia": TOLERANCIA_SIMPLIFICACION},
        )
        filas = await cursor.fetchall()
    numero = {g: i + 1 for i, g in enumerate(grados)}
    return [feature(cvegeo, cvegeo, geom, {"grado": grado, "valor_choropleth": numero.get(grado),
                                           "pobtot": None if pob is None else round(pob)})
            for cvegeo, geom, grado, pob in filas if geom is not None]
