"""Acetato y ficha de vivienda."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import vivienda_vista
from mapo_core.db import get_pool
from mapo_core.rutas.comun import zona_de, zona_resuelta

router = APIRouter()


@router.get("/vivienda/catalogo")
async def vivienda_catalogo(pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Indicadores de la vista de precios, segmentos y años del SNIIV con
    cuántos meses trae cada uno."""
    return {**vivienda_vista.catalogo(), "anios_sniiv": await vivienda_vista.anios_sniiv(pool)}


@router.get("/vivienda/municipios")
async def vivienda_municipios(
    indicador: str = Query(),
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    anio: int | None = Query(default=None, ge=2000, le=2100),
    segmento: str | None = Query(default=None),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Municipios de los estados que toca la zona (o de un estado, como antes) con el
    valor de un indicador de una sola fuente, su nivel y su `metodo`; el precio por
    AGEB, solo dentro de la zona. Sin dato es `null`, nunca cero."""
    if zona is None and cve_ent:
        estados, z = [cve_ent], None
    else:
        z = zona_de(zona)
        estados = (await zona_resuelta(pool, z))["estados"]
    try:
        return await vivienda_vista.municipios(pool, estados, indicador, anio, segmento or None, zona=z)
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from None


@router.get("/vivienda/ficha")
async def vivienda_ficha(
    cve_ent: str = Query(pattern=r"^\d{2}$"),
    cve_mun: str = Query(pattern=r"^\d{3}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """SHF, SNIIV, Intercensal 2025 y ENVI de un municipio, por separado."""
    ficha = await vivienda_vista.ficha(pool, cve_ent, cve_mun)
    if ficha is None:
        raise HTTPException(404, "municipio no encontrado")
    return ficha
