"""Archivos del equipo: leerlos, exportarlos, ubicarlos y cruzarlos con fuentes públicas."""

import asyncio
import json
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import Response
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core import cruce, datos_geo, datos_propios, localidades
from mapo_core import exportar as exportar_mod
from mapo_core.db import get_pool
from mapo_core.osrm_client import OSRMClient
from mapo_core.rutas.comun import TABLA_POR_NIVEL, get_osrm_client

router = APIRouter()


async def _cuerpo_acotado(request: Request) -> bytes:
    """El archivo crudo, sin creerle a `Content-Length`. Phoenix ya limita el
    tamaño; esto cubre a quien llegue directo por la red interna."""
    cuerpo = bytearray()
    async for pedazo in request.stream():
        cuerpo += pedazo
        if len(cuerpo) > datos_propios.MAX_BYTES:
            raise HTTPException(status_code=413, detail="El archivo pasa de 50 MB.")
    return bytes(cuerpo)


async def _tabla(contenido: bytes, formato: str) -> datos_propios.Tabla:
    try:
        return await asyncio.to_thread(datos_geo.leer, contenido, formato)
    except datos_propios.ArchivoInvalido as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


@router.post("/datos/leer")
async def datos_leer(request: Request, formato: str) -> dict:
    """Columnas, una muestra y una sugerencia de ubicación. No guarda nada."""
    contenido = await _cuerpo_acotado(request)
    if formato in datos_geo.RASTER:
        try:
            return await asyncio.to_thread(datos_geo.leer_raster, contenido)
        except datos_propios.ArchivoInvalido as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from exc

    tabla = await _tabla(contenido, formato)
    return {
        "columnas": tabla.columnas,
        "muestra": tabla.filas[:5],
        "num_filas": len(tabla.filas),
        "avisos": tabla.avisos,
        "sugerencia": datos_propios.sugerir(tabla),
    }


_TIPOS_DESCARGA = {"zip": "application/zip", "gpkg": "application/geopackage+sqlite3",
                   "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"}


@router.post("/exportar")
async def exportar(request: Request, formato: str = Query(max_length=10)) -> Response:
    """Lo puesto en /mapa en el formato pedido (exportar.py). 422 si no se puede."""
    try:
        cuerpo = json.loads(await _cuerpo_acotado(request))
        if not isinstance(cuerpo, dict):
            raise exportar_mod.DescargaInvalida("se esperaba un objeto")
        datos, ext = await asyncio.to_thread(exportar_mod.exportar, cuerpo, formato)
    except (exportar_mod.DescargaInvalida, json.JSONDecodeError) as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    return Response(datos, media_type=_TIPOS_DESCARGA[ext], headers={"X-Extension": ext})


@router.post("/datos/raster_valores")
async def datos_raster_valores(request: Request) -> Response:
    """Los valores de la primera banda en teselas WKB de PostGIS raster, para que
    Mapo los guarde y los consulte. Binario: 4 bytes con el largo de un JSON de
    información, ese JSON, y luego cada tesela con su largo en 4 bytes delante
    (todo en big endian). No guarda nada."""
    contenido = await _cuerpo_acotado(request)
    try:
        info, teselas = await asyncio.to_thread(datos_geo.valores_raster, contenido)
    except datos_propios.ArchivoInvalido as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    cabeza = json.dumps(info).encode()
    partes = [len(cabeza).to_bytes(4, "big"), cabeza]
    for t in teselas:
        partes += [len(t).to_bytes(4, "big"), t]
    return Response(content=b"".join(partes), media_type="application/octet-stream")


@router.post("/datos/ubicar")
async def datos_ubicar(
    request: Request,
    formato: str,
    tipo: Literal["puntos", "municipio", "ageb", "vector", "raster"],
    lat: str | None = None,
    lon: str | None = None,
    clave: list[str] | None = Query(default=None),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Los renglones ya ubicados y por qué se descartó el resto. No guarda nada.
    `clave` se repite cuando viene partida en varias columnas."""
    contenido = await _cuerpo_acotado(request)
    if tipo == "raster":
        try:
            return await asyncio.to_thread(datos_geo.ubicar_raster, contenido)
        except datos_propios.ArchivoInvalido as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from exc

    tabla = await _tabla(contenido, formato)
    try:
        if tipo == "vector":
            if tabla.geometrias is None:
                raise datos_propios.ArchivoInvalido("Ese archivo no trae geometrías.")
            resultado = await asyncio.to_thread(datos_geo.ubicar_vector, tabla)
        elif tipo == "puntos":
            resultado = await asyncio.to_thread(datos_propios.ubicar_puntos, tabla, lat, lon)
        else:
            claves = datos_propios.claves_de(tabla, clave, tipo)
            async with pool.connection() as conn:
                cursor = await conn.execute(
                    f"SELECT cvegeo FROM {TABLA_POR_NIVEL[tipo]} WHERE cvegeo = ANY(%(claves)s)",
                    {"claves": list(claves)},
                )
                existentes = {fila[0] for fila in await cursor.fetchall()}
            resultado = await asyncio.to_thread(datos_propios.ubicar_claves, tabla, clave, tipo, existentes)
    except datos_propios.ArchivoInvalido as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    fechas, avisos_fechas = datos_propios.columnas_fecha(tabla)
    datos_propios.normalizar_fechas(resultado["filas"], fechas)
    return {
        "tipo": tipo,
        **resultado,
        "fechas": list(fechas),
        "columnas": tabla.columnas,
        "num_filas": len(tabla.filas),
        "avisos": tabla.avisos + avisos_fechas,
    }


class FilaCruce(BaseModel):
    lat: float | None = None
    lon: float | None = None
    clave: str | None = None
    valores: dict[str, float | None] = {}


class SolicitudCruce(BaseModel):
    tipo: Literal["puntos", "municipio", "ageb"]
    nivel: Literal["municipio", "ageb"]
    filas: list[FilaCruce] = Field(min_length=1, max_length=datos_propios.MAX_FILAS)
    agregaciones: dict[str, Literal["suma", "promedio", "mediana"]] = Field(
        default={}, max_length=datos_propios.MAX_COLUMNAS
    )
    censo: list[str] = []
    denue: str | None = None
    minutos: bool = False


class FilaGeometria(BaseModel):
    id: int
    geometria: dict


class SolicitudLocalidades(BaseModel):
    filas: list[FilaGeometria] = Field(min_length=1, max_length=datos_propios.MAX_FILAS)
    radio: float | None = Field(default=None, gt=0, le=100_000)
    ambito: Literal["rural", "urbana"] | None = None


@router.post("/localidades/distancia")
async def localidades_distancia(
    solicitud: SolicitudLocalidades, pool: AsyncConnectionPool = Depends(get_pool)
) -> dict:
    """De cada renglón a la localidad del censo más cercana, en metros, y con
    `radio`, cuántas hay y cuánta gente vive en ellas a esa distancia o menos."""
    from shapely.geometry import shape

    filas = [f.model_dump() for f in solicitud.filas]
    try:
        for f in filas:
            shape(f["geometria"])
    except Exception as exc:  # shapely lanza de todo con un GeoJSON roto
        raise HTTPException(status_code=422, detail="Alguna geometría no se pudo leer.") from exc
    return await localidades.distancia(pool, filas, solicitud.radio, solicitud.ambito)


@router.post("/cruce/calcular")
async def cruce_calcular(
    solicitud: SolicitudCruce,
    pool: AsyncConnectionPool = Depends(get_pool),
    osrm: OSRMClient = Depends(get_osrm_client),
) -> dict:
    """Una capa contra fuentes públicas, por zona. 422 con el motivo en texto."""
    try:
        return await cruce.calcular(
            pool,
            osrm,
            tipo=solicitud.tipo,
            nivel=solicitud.nivel,
            filas=[f.model_dump() for f in solicitud.filas],
            agregaciones=solicitud.agregaciones,
            censo=solicitud.censo,
            denue=solicitud.denue,
            minutos=solicitud.minutos,
        )
    except cruce.CruceInvalido as exc:
        raise HTTPException(422, str(exc)) from None
