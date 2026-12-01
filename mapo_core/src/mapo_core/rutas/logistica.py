"""Rutas con flota mixta (VRP) y zonas de reparto."""

import asyncio
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core import buscador, casetas, combustible, logistica
from mapo_core import zona as zona_comun
from mapo_core.db import get_pool
from mapo_core.osrm_client import OSRMClient
from mapo_core.rutas.comun import get_osrm_client, zona_de, zona_resuelta
from mapo_core.vrp import Parada, Vehiculo, resolver_vrp

router = APIRouter()


# El campo `combustible` de VehiculoEntrada taparía al módulo dentro de la clase.
_PRODUCTOS = Literal[combustible.PRODUCTOS]


_CLASES = Literal[casetas.CLASES]


class ParadaEntrada(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)
    demanda: int = Field(default=0, ge=0, le=1_000_000)
    ventana_inicio_min: int | None = Field(default=None, ge=0, le=24 * 60)
    ventana_fin_min: int | None = Field(default=None, ge=0, le=24 * 60)
    servicio_min: float = Field(default=0, ge=0, le=600)
    # Tipos de vehículo que pueden llegar (los de `VehiculoEntrada.tipo`); None = todos.
    tipos: list[str] | None = Field(default=None, max_length=20)


class VehiculoEntrada(BaseModel):
    capacidad: int = Field(ge=0, le=1_000_000)
    deposito: int | None = None
    tipo: str = Field(default="auto", max_length=40)
    clase: _CLASES = "automovil"
    combustible: _PRODUCTOS = "regular"
    rendimiento_km_l: float | None = Field(default=None, gt=0, le=100)


class SolicitudVRP(BaseModel):
    paradas: list[ParadaEntrada] = Field(max_length=logistica.MAX_PARADAS)
    vehiculos: list[VehiculoEntrada] = Field(min_length=1, max_length=50)
    deposito: int = 0
    velocidad_kmh: float = Field(default=40.0, gt=0, le=150)
    jornada_min: float | None = Field(default=None, gt=0, le=24 * 60)
    evitar_cuotas: bool = False
    # Precio del litro que da quien calcula, por producto; si no, el de la CRE.
    precio_litro: dict[_PRODUCTOS, float] | None = None


def _vehiculos(entrada: list[VehiculoEntrada], n: int) -> tuple[list[Vehiculo], list[logistica.VehiculoCosto]]:
    if any(v.deposito is not None and not 0 <= v.deposito < n for v in entrada):
        raise HTTPException(400, "el deposito de cada vehiculo debe ser un indice valido de paradas")
    return (
        [Vehiculo(capacidad=v.capacidad, deposito=v.deposito) for v in entrada],
        [logistica.VehiculoCosto(clase=v.clase, producto=v.combustible, rendimiento_km_l=v.rendimiento_km_l)
         for v in entrada],
    )


@router.post("/vrp/calcular")
async def vrp_calcular(
    solicitud: SolicitudVRP,
    osrm: OSRMClient = Depends(get_osrm_client),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """VRP con flota mixta, varios depósitos, capacidad, jornada, ventanas, tiempo de
    servicio y qué tipos de vehículo pueden llegar a cada parada, via OR-Tools. Intenta
    distancia y duracion real por carretera (OSRM) primero; si el servicio no responde o
    algun tramo no es alcanzable, cae a linea recta (haversine). El campo `metodo`
    siempre dice cual de los dos se uso.

    Lo que no cabe no tira el cálculo: sale en `omitidas` con su motivo. Cada ruta trae
    su geometría (o `null` en línea recta), km de cuota, casetas, combustible y la
    misma ruta sin cuotas para comparar (docs/producto/logistica.md)."""
    if solicitud.deposito < 0 or solicitud.deposito >= len(solicitud.paradas):
        raise HTTPException(400, "deposito debe ser un indice valido de paradas")
    vehiculos, costos = _vehiculos(solicitud.vehiculos, len(solicitud.paradas))
    tipos = [v.tipo for v in solicitud.vehiculos]
    try:
        paradas = [
            Parada(
                lat=p.lat,
                lon=p.lon,
                demanda=p.demanda,
                ventana_inicio_min=p.ventana_inicio_min,
                ventana_fin_min=p.ventana_fin_min,
                servicio_min=p.servicio_min,
                vehiculos=None if p.tipos is None else [k for k, t in enumerate(tipos) if t in p.tipos],
            )
            for p in solicitud.paradas
        ]
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from None

    mat, metodo = await logistica.matriz(osrm, paradas, solicitud.evitar_cuotas)
    solucion = await asyncio.to_thread(
        resolver_vrp,
        paradas,
        vehiculos,
        deposito=solicitud.deposito,
        velocidad_kmh=solicitud.velocidad_kmh,
        matriz_km=mat["distancias_km"] if mat else None,
        matriz_min=mat["duraciones_min"] if mat else None,
        jornada_min=solicitud.jornada_min,
        omitibles=True,
    )
    if solucion is None:
        raise HTTPException(422, "No se encontro una solucion factible con esas restricciones.")

    rutas, tot = await logistica.costear(
        pool, osrm, paradas, vehiculos, costos, solucion.rutas, metodo, solicitud.evitar_cuotas,
        solicitud.deposito, solicitud.precio_litro,
    )
    return {
        "rutas": rutas,
        "distancia_total_km": solucion.distancia_total_km,
        "metodo": metodo,
        "evitar_cuotas": solicitud.evitar_cuotas,
        "totales": tot,
        "omitidas": logistica.motivos(
            paradas, vehiculos, solucion.omitidas, mat["duraciones_min"] if mat else None,
            solicitud.jornada_min, solicitud.velocidad_kmh, solicitud.deposito,
        ),
    }


class SolicitudZonaReparto(BaseModel):
    zona: str = Field(max_length=6_000)
    deposito_lat: float = Field(ge=-90, le=90)
    deposito_lon: float = Field(ge=-180, le=180)
    entregas: int = Field(ge=2, le=logistica.MAX_ENTREGAS_ZONA)
    fuente: Literal["viviendas", "negocios"] = "viviendas"
    rubro: str | None = Field(default=None, max_length=80)
    vehiculo: VehiculoEntrada
    max_vehiculos: int = Field(default=10, ge=1, le=logistica.MAX_VEHICULOS_ZONA)
    jornada_min: float | None = Field(default=480, gt=0, le=24 * 60)
    servicio_min: float = Field(default=5, ge=0, le=120)
    evitar_cuotas: bool = False
    sorteos: int = Field(default=logistica.SORTEOS, ge=1, le=logistica.SORTEOS)
    precio_litro: dict[_PRODUCTOS, float] | None = None


@router.post("/vrp/zona")
async def vrp_zona(
    solicitud: SolicitudZonaReparto,
    osrm: OSRMClient = Depends(get_osrm_client),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Zona de reparto: cuántos vehículos hacen falta para N entregas al día en una
    zona, desde un depósito, con una jornada, y lo que cuesta. Las entregas se sortean
    (viviendas del censo o negocios de un rubro) y se repite con otros sorteos: el
    resultado es un rango, no una cifra (docs/producto/logistica.md)."""
    z = zona_de(solicitud.zona)
    resuelta = await zona_resuelta(pool, z)
    if aviso := zona_comun.demasiado_grande(resuelta["km2"]):
        raise HTTPException(422, aviso)
    clases = patron = filtro = None
    if solicitud.fuente == "negocios":
        if not solicitud.rubro:
            raise HTTPException(422, "Con negocios hace falta el rubro.")
        clases, filtro = buscador.giro_tecnico(solicitud.rubro)
        patron = solicitud.rubro if clases is None else None
    vehiculos, costos = _vehiculos([solicitud.vehiculo.model_copy(update={"deposito": 0})], 1)
    resultado = await logistica.simular(
        pool, osrm, z, (solicitud.deposito_lon, solicitud.deposito_lat), solicitud.entregas, solicitud.fuente,
        vehiculos[0], costos[0], solicitud.max_vehiculos, solicitud.jornada_min, solicitud.servicio_min,
        solicitud.evitar_cuotas, solicitud.sorteos, clases=clases, patron=patron, precios=solicitud.precio_litro,
    )
    if not resultado["sorteos"]:
        raise HTTPException(
            422,
            "No hay negocios de ese rubro en la zona." if solicitud.fuente == "negocios"
            else "La zona no tiene viviendas del censo por AGEB (solo hay AGEB urbanas).",
        )
    return {**resultado, "zona": {"clave": resuelta["clave"], "nombre": resuelta["nombre"]}, "filtro": filtro}
