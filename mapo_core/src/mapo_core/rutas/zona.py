"""La zona común: buscarla y resolverla."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import zona as zona_comun
from mapo_core.db import get_pool

router = APIRouter()


@router.get("/zona/buscar")
async def zona_buscar(q: str = Query(default="", max_length=80), pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Sugerencias del selector de zona: estados, metrópolis, municipios, colonias y CP."""
    async with pool.connection() as conn:
        return await zona_comun.buscar(conn, q)


@router.get("/zona/resolver")
async def zona_resolver(
    clave: str = Query(max_length=6_000), pool: AsyncConnectionPool = Depends(get_pool)
) -> dict:
    """Una clave de zona (zona.py) a nombre, polígono, área y municipios. 422 si la
    clave no es válida; 404 si no hay nada cargado con ella."""
    try:
        z = zona_comun.validar(clave)
    except zona_comun.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
    if resuelta is None:
        raise HTTPException(404, "no hay nada cargado en Mapo con esa zona")
    return resuelta
