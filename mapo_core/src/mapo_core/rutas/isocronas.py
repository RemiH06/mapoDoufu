"""Alcances en auto y la gente dentro de ellos."""

import json

from fastapi import APIRouter, Depends, HTTPException
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core.db import get_pool
from mapo_core.isocronas import MAX_ISOCRONAS, calcular_isocrona
from mapo_core.isocronas import poblacion as poblacion_isocronas
from mapo_core.osrm_client import OSRMClient
from mapo_core.rutas.comun import get_osrm_client

router = APIRouter()


class SolicitudIsocrona(BaseModel):
    # Topes aquí también, no solo en `mapo`: un `num_direcciones` de 40 cifras
    # llenaba la memoria del contenedor (sesión 30b).
    lat: float = Field(ge=-90, le=90, allow_inf_nan=False)
    lon: float = Field(ge=-180, le=180, allow_inf_nan=False)
    minutos: float = Field(le=240, allow_inf_nan=False)
    num_direcciones: int = Field(default=16, le=64)


@router.post("/isocronas/calcular")
async def isocronas_calcular(
    solicitud: SolicitudIsocrona, osrm: OSRMClient = Depends(get_osrm_client)
) -> dict:
    """Poligono del area alcanzable desde (lat, lon) en `minutos`,
    por carretera real (OSRM) si esta disponible; circulo aproximado
    si no. El campo `metodo` siempre dice cual de los dos se uso."""
    if solicitud.minutos <= 0:
        raise HTTPException(400, "minutos debe ser mayor que 0")
    if solicitud.num_direcciones < 3:
        raise HTTPException(400, "num_direcciones debe ser al menos 3")

    resultado = await calcular_isocrona(
        osrm,
        solicitud.lat,
        solicitud.lon,
        solicitud.minutos,
        num_direcciones=solicitud.num_direcciones,
    )

    return {"poligono": resultado.poligono, "metodo": resultado.metodo}


class SolicitudPoblacionIsocronas(BaseModel):
    poligonos: list[dict] = Field(min_length=1, max_length=MAX_ISOCRONAS)


@router.post("/isocronas/poblacion")
async def isocronas_poblacion(
    solicitud: SolicitudPoblacionIsocronas, pool: AsyncConnectionPool = Depends(get_pool)
) -> dict:
    """Cuánta gente vive dentro de cada isócrona, en todas y en alguna (Censo 2020 por
    AGEB y localidad, por su punto). Polígonos GeoJSON de `/isocronas/calcular`."""
    for p in solicitud.poligonos:
        if p.get("type") not in ("Polygon", "MultiPolygon") or len(json.dumps(p)) > 200_000:
            raise HTTPException(422, "cada isócrona es un polígono GeoJSON")
    try:
        return await poblacion_isocronas(pool, solicitud.poligonos)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from None
