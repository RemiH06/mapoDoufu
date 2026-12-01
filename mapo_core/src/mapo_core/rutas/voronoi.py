"""Área por negocio: Voronoi de puntos dados o de DENUE."""

import asyncio

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel

from mapo_core import buscador, consultas
from mapo_core import zona as zona_comun
from mapo_core.db import get_pool
from mapo_core.voronoi import PuntoVoronoi, calcular_voronoi

router = APIRouter()


class PuntoVoronoiEntrada(BaseModel):
    lat: float
    lon: float
    id: str
    nombre: str | None = None


class SolicitudVoronoi(BaseModel):
    puntos: list[PuntoVoronoiEntrada]
    limite: dict | None = None


@router.post("/voronoi/calcular")
def voronoi_calcular(solicitud: SolicitudVoronoi) -> dict:
    """Diagrama de Voronoi de `puntos`: para cada uno, el area mas
    cercana a el que a cualquier otro. Recortado a `limite` (geometria
    GeoJSON) si se da, o a la caja envolvente de los puntos si no. El
    campo `metodo` siempre dice cual de los dos se uso."""
    puntos = [PuntoVoronoi(lat=p.lat, lon=p.lon, id=p.id, nombre=p.nombre) for p in solicitud.puntos]

    try:
        resultado = calcular_voronoi(puntos, limite=solicitud.limite)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from None

    return {"celdas": resultado.celdas, "metodo": resultado.metodo}


@router.get("/voronoi/denue")
async def voronoi_denue(
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = None,
    cve_mun: str | None = None,
    clase_actividad: str | None = None,
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Voronoi de los negocios de DENUE de una zona (clave de zona.py, o un municipio
    como antes), recortado a ella: "a cuál de estos negocios le queda más cerca cada
    lugar de la zona". Los negocios a `COMPETENCIA_M` o menos fuera de la zona también
    compiten (sus celdas salen con `fuera`): sin ellos, el de junto al límite se quedaba
    con todo el borde. `clase_actividad` filtra por un término de la tabla de rubros o
    por texto en el nombre de la clase; `filtro` dice qué rubro o sector se reconoció."""
    try:
        z = zona_comun.validar(zona if zona is not None else f"mun:{cve_ent}{cve_mun}")
    except zona_comun.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
    if resuelta is None:
        raise HTTPException(404, "No hay nada cargado en Mapo con esa zona.")

    # El filtro acepta las mismas palabras que el buscador ("florería",
    # "policía"), no solo texto del nombre oficial de la clase.
    clases, filtro = buscador.giro_tecnico(clase_actividad) if clase_actividad else (None, None)
    patron = clase_actividad if clases is None else None
    puntos, sin_denue = await consultas.negocios_de_zona(pool, z, patron=patron, clases=clases)

    if aviso := consultas.aviso_voronoi(len(puntos)):
        raise HTTPException(422, aviso)

    try:
        resultado = await asyncio.to_thread(calcular_voronoi, puntos, limite=resuelta["geojson"])
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from None

    return {
        "celdas": resultado.celdas,
        "metodo": resultado.metodo,
        "num_negocios": sum(1 for p in puntos if not p.fuera),
        "num_fuera": sum(1 for p in puntos if p.fuera),
        "competencia_m": consultas.COMPETENCIA_M,
        "sin_denue": sin_denue,
        "zona": {"clave": resuelta["clave"], "nombre": resuelta["nombre"]},
        "filtro": filtro,
    }
