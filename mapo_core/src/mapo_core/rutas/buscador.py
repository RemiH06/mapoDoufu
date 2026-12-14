"""El buscador: catálogo, interpretar, sugerir, resolver, zonas candidatas y patrones."""

from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core import buscador, consultas
from mapo_core import buscador_resolver as respuestas
from mapo_core import buscador_sugerir as sugerencias
from mapo_core.db import get_pool
from mapo_core.osrm_client import OSRMClient
from mapo_core.rutas.comun import get_osrm_client

router = APIRouter()


@router.get("/buscador/catalogo")
def buscador_catalogo() -> dict:
    """Intenciones, sectores con sus rubros y grupos de edad: lo que llena
    las plantillas con huecos del modo buscador."""
    return buscador.catalogo()


class SolicitudInterpretar(BaseModel):
    texto: str = Field(max_length=300)
    cve_ent: str


@router.post("/buscador/interpretar")
async def buscador_interpretar(solicitud: SolicitudInterpretar, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Pregunta en español común -> plantilla con lo reconocido, lo que falta
    y los avisos. Determinista, sin modelo de lenguaje (docs/producto/buscador.md)."""
    return await buscador.entender(pool, solicitud.texto, solicitud.cve_ent)


@router.post("/buscador/sugerir")
async def buscador_sugerir(solicitud: SolicitudInterpretar, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Autocompletado de la pregunta con el mismo vocabulario del analizador:
    inicios de pregunta y rubros, sectores y municipios que empiezan con lo
    último que se escribió."""
    municipios = await consultas.municipios_de(pool, solicitud.cve_ent)
    return sugerencias.sugerir(solicitud.texto, solicitud.cve_ent, municipios)


class SolicitudResolver(BaseModel):
    cve_ent: str
    plantilla: buscador.Plantilla


@router.post("/buscador/resolver")
async def buscador_resolver(
    solicitud: SolicitudResolver,
    pool: AsyncConnectionPool = Depends(get_pool),
    osrm: OSRMClient = Depends(get_osrm_client),
) -> dict:
    """Plantilla completa -> capas y cifras, con las mismas consultas del
    modo técnico. 422 con `faltan` si a la plantilla le falta un hueco."""
    try:
        return await respuestas.resolver(pool, osrm, solicitud.cve_ent, solicitud.plantilla)
    except buscador.PlantillaInvalida as exc:
        raise HTTPException(422, {"mensaje": str(exc), "faltan": exc.faltan}) from None


class SolicitudZonas(BaseModel):
    cve_ent: str
    plantilla: buscador.Plantilla
    indicador: str = "pobtot"
    minimo: float | None = Field(default=None, ge=0)
    minutos: float | None = Field(default=None, ge=0)
    orden: Literal["indicador", "minutos"] = "indicador"
    sentido: Literal["lejos", "cerca"] = "lejos"


@router.post("/buscador/zonas")
async def buscador_zonas(
    solicitud: SolicitudZonas,
    pool: AsyncConnectionPool = Depends(get_pool),
    osrm: OSRMClient = Depends(get_osrm_client),
) -> dict:
    """Zonas candidatas de un `donde_poner`. Va aparte de `/buscador/resolver`
    porque la primera vez tarda segundos: los minutos se calculan con OSRM y
    luego mover un criterio solo vuelve a filtrar."""
    try:
        return await respuestas.zonas(
            pool,
            osrm,
            solicitud.cve_ent,
            solicitud.plantilla,
            indicador=solicitud.indicador,
            minimo=solicitud.minimo,
            minutos=solicitud.minutos,
            orden=solicitud.orden,
            sentido=solicitud.sentido,
        )
    except buscador.PlantillaInvalida as exc:
        raise HTTPException(422, {"mensaje": str(exc), "faltan": exc.faltan}) from None


@router.post("/buscador/patron")
async def buscador_patron(solicitud: SolicitudResolver, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Si el rubro se agrupa, en qué plazas, junto a qué y dónde. Aparte de
    `/buscador/resolver` porque tarda unos segundos (199 sorteos)."""
    try:
        return await respuestas.patron(pool, solicitud.cve_ent, solicitud.plantilla)
    except buscador.PlantillaInvalida as exc:
        raise HTTPException(422, {"mensaje": str(exc), "faltan": exc.faltan}) from None
