"""Metas guiadas: cada criterio por separado sobre los lugares de la zona."""

from fastapi import APIRouter, Depends, HTTPException
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core import metas, riesgos
from mapo_core.db import get_pool
from mapo_core.osrm_client import OSRMClient
from mapo_core.rutas.comun import get_osrm_client, zona_de

router = APIRouter()


class SolicitudMeta(BaseModel):
    zona: str = Field(max_length=6_000)
    # Cada criterio lo revisa metas.validar contra sus catálogos.
    criterios: list[dict] = Field(min_length=1, max_length=metas.MAX_CRITERIOS)


@router.post("/metas/evaluar")
async def metas_evaluar(
    solicitud: SolicitudMeta,
    pool: AsyncConnectionPool = Depends(get_pool),
    osrm: OSRMClient = Depends(get_osrm_client),
) -> dict:
    """Cada criterio de una meta guiada sobre los lugares de una zona, por separado: sí,
    no o sin dato en cada AGEB y localidad, y cuántos lugares y cuánta gente en cada
    caso. Ver docs/producto/metas.md."""
    try:
        criterios = metas.validar(solicitud.criterios)
        resultado = await metas.evaluar(pool, osrm, zona_de(solicitud.zona), criterios)
    except (metas.ConsultaInvalida, riesgos.ZonaInvalida) as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado
