"""Rutas de transporte público de una zona."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import eic2025, transporte
from mapo_core.db import get_pool
from mapo_core.rutas.comun import zona_de

router = APIRouter()


@router.get("/transporte/zona")
async def transporte_zona(
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Rutas y paradas de transporte público que pasan por una zona (clave de zona.py,
    o un municipio como antes): las del GTFS con su frecuencia en hora pico o, si no
    hay GTFS, las de OSM. Hasta `MAX_KM2_CONSULTA`. Ver docs/fuentes/gtfs.md."""
    if zona is None and not (cve_ent and cve_mun):
        raise HTTPException(422, "hace falta una zona")
    try:
        resultado = await transporte.zona(pool, zona_de(zona, cve_ent, cve_mun))
    except transporte.ZonaMuyGrande as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    # Contexto de demanda (docs/producto/transporte.md): cómo llega la gente al trabajo en
    # cada municipio de la zona, de la Intercensal 2025. Hasta 12 municipios.
    async with pool.connection() as conn:
        resultado["demanda"] = await eic2025.movilidad(conn, resultado["zona"]["municipios"])
    return resultado
