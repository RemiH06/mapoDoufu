"""Qué datos hay en cada lugar (`/datos` de mapo; docs/producto/datos.md)."""

from contextlib import contextmanager

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import inventario
from mapo_core.db import get_pool

router = APIRouter()


@contextmanager
def _calculado():
    """El servidor no crea tablas: hasta la primera `cli inventario` no hay `datos_cobertura`."""
    try:
        yield
    except psycopg.errors.UndefinedTable as exc:
        raise HTTPException(503, "El inventario aún no se calcula (python -m mapo_core.cli inventario).") from exc


@router.get("/inventario/catalogo")
async def catalogo() -> dict:
    return {"temas": inventario.TEMAS, "fuentes": inventario.catalogo()}


@router.get("/inventario/cobertura")
async def cobertura(
    fuente: str,
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    if fuente not in inventario.POR_CLAVE:
        raise HTTPException(400, f"fuente desconocida: {fuente}")
    with _calculado():
        return await inventario.cobertura(pool, fuente, cve_ent)


@router.get("/inventario/lugar")
async def lugar(
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    if cve_mun and not cve_ent:
        raise HTTPException(400, "cve_mun pide cve_ent")
    with _calculado():
        ficha = await inventario.lugar(pool, cve_ent, cve_mun)
    if ficha is None:
        raise HTTPException(404, "ese lugar no está en el marco")
    return ficha


@router.get("/inventario/zona")
async def zona(
    cvegeos: str = Query(pattern=r"^\d{5}(,\d{5})*$", max_length=15_000),  # hasta 2,500
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Los municipios de una zona (los da /zona/resolver), separados por comas."""
    with _calculado():
        return await inventario.en_municipios(pool, sorted(set(cvegeos.split(","))))
