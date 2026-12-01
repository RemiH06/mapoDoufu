"""Municipios coloreados sin dos vecinos del mismo tono."""

import asyncio
import json

from fastapi import APIRouter, Depends, Query
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel

from mapo_core.coloreado_mapa import PoligonoColoreable, colorear_mapa
from mapo_core.consultas import TOLERANCIA_SIMPLIFICACION as _TOLERANCIA_SIMPLIFICACION
from mapo_core.consultas import dibujo
from mapo_core.consultas import feature as _feature
from mapo_core.db import get_pool
from mapo_core.rutas.comun import zona_de, zona_resuelta

router = APIRouter()


class PoligonoColoreableEntrada(BaseModel):
    id: str
    geometria: dict


class SolicitudColoreado(BaseModel):
    poligonos: list[PoligonoColoreableEntrada]


@router.post("/coloreado/calcular")
def coloreado_calcular(solicitud: SolicitudColoreado) -> dict:
    """Coloreado tipo "teorema de las 4 colores": un indice de color
    por poligono, para que dos poligonos vecinos nunca compartan
    color. `num_colores` dice honestamente cuantos hicieron falta (el
    algoritmo greedy no siempre llega exactamente a 4, aunque el
    teorema garantice que alcanzan)."""
    poligonos = [PoligonoColoreable(id=p.id, geometria=p.geometria) for p in solicitud.poligonos]
    resultado = colorear_mapa(poligonos)
    return {"color_por_id": resultado.color_por_id, "num_colores": resultado.num_colores}


@router.get("/coloreado/municipios")
async def coloreado_municipios(
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Los municipios de los estados que toca la zona (o de un estado, como antes),
    cada uno con su `color_indice` ya calculado para que dos municipios vecinos nunca
    se vean del mismo color en un mapa categorico. Son los del estado entero y no
    solo los de la zona: una colonia sola no tiene vecinos que distinguir."""
    estados = [cve_ent] if zona is None and cve_ent else (await zona_resuelta(pool, zona_de(zona)))["estados"]
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"SELECT cvegeo, cve_mun, nombre, ST_AsGeoJSON({dibujo()}, 5) "
            "FROM municipios WHERE cve_ent = ANY(%(estados)s) ORDER BY cvegeo",
            {"estados": estados, "tolerancia": _TOLERANCIA_SIMPLIFICACION},
        )
        filas = await cursor.fetchall()

    poligonos = [
        PoligonoColoreable(id=cvegeo, geometria=json.loads(geom))
        for cvegeo, _cve_mun, _nombre, geom in filas
        if geom is not None
    ]
    resultado = await asyncio.to_thread(colorear_mapa, poligonos)

    features = [
        _feature(
            cvegeo,
            nombre,
            geom,
            {"cve_mun": cve_mun, "color_indice": resultado.color_por_id.get(cvegeo)},
        )
        for cvegeo, cve_mun, nombre, geom in filas
    ]

    return {
        "type": "FeatureCollection",
        "features": features,
        "num_colores": resultado.num_colores,
    }
