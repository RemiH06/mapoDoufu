"""Minutos a cada servicio desde cada lugar de una zona."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core import accesibilidad
from mapo_core import zona as zona_comun
from mapo_core.db import get_pool

router = APIRouter()


@router.get("/accesibilidad/zona")
async def accesibilidad_zona(
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    modo: str = Query(default="pie"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Cuánta gente de una zona (clave de zona.py, o un municipio como antes) vive a
    cada minuto de cada servicio, a pie o en auto, y los minutos de cada lugar para el
    plano. Ver docs/producto/accesibilidad.md."""
    if zona is None and not (cve_ent and cve_mun):
        raise HTTPException(422, "hace falta una zona")
    try:
        modo = accesibilidad.modo_valido(modo)
        z = zona_comun.validar(zona if zona is not None else f"mun:{cve_ent}{cve_mun}")
    except (accesibilidad.ConsultaInvalida, zona_comun.ZonaInvalida) as exc:
        raise HTTPException(422, str(exc)) from None
    try:
        resultado = await accesibilidad.zona(pool, z, modo)
    except accesibilidad.ConsultaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado
