"""Perfil de una zona y zonas que se le parecen."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import ambiente, perfil, similares
from mapo_core.db import get_pool
from mapo_core.rutas.comun import zona_de

router = APIRouter()


@router.get("/perfil_zona")
async def perfil_zona(
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Perfil de una zona (clave de zona.py, o un municipio como antes de la 29h): cada
    documento con su nivel y su fuente. Ver docs/producto/perfil.md."""
    try:
        resultado = await perfil.perfil(pool, zona_de(zona, cve_ent, cve_mun))
    except perfil.ConsultaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado


@router.get("/perfil_zona/ambiente")
async def perfil_ambiente(
    zona: str = Query(max_length=6_000),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """El papel "Clima y ambiente" de una zona: clima de INEGI, ERA5, aire, agua y salud,
    cada uno con su nivel. Aparte del perfil para no hacerlo esperar."""
    try:
        resultado = await ambiente.ambiente(pool, zona_de(zona, None, None))
    except perfil.ConsultaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado


@router.get("/perfil_zona/clima_hora")
async def perfil_clima_hora(
    zona: str = Query(max_length=6_000),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """El viento y la temperatura de ERA5 de la zona a cada hora local del 21 de junio y de
    diciembre, para el 3D. Ver docs/producto/caminabilidad.md, "Sombra y viento en 3D"."""
    resultado = await ambiente.clima_hora(pool, zona_de(zona, None, None))
    if resultado is None:
        raise HTTPException(404, "sin clima de ERA5 en esa zona")
    return resultado


@router.get("/perfil_zona/similares")
async def perfil_similares(
    zona: str = Query(max_length=6_000),
    areas: str = Query(default="", max_length=200),
    margen: str = Query(default="cerca", max_length=20),
    donde: str = Query(default="todo", max_length=20),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Zonas del mismo nivel que se parecen en las áreas pedidas, con el desglose
    variable por variable. Sin puntaje. Ver docs/producto/perfil.md."""
    try:
        resultado = await similares.buscar(pool, zona_de(zona), areas=[a for a in areas.split(",") if a],
                                           margen=margen, donde=donde)
    except (similares.ConsultaInvalida, perfil.ConsultaInvalida) as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado
