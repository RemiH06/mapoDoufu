"""Motor VRP (ruteo de multiples vehiculos), via OR-Tools.

A diferencia del TSP de Gaiarda (un viajero libre, sin restricciones),
esto resuelve lo que Mapo si necesita: varios vehiculos, cada uno con
capacidad de carga, su deposito y su jornada, y paradas con ventana de
tiempo, tiempo de servicio y los vehiculos que pueden llegar a ellas. Se
evaluo escribir el heuristico a mano (como el TSP de Gaiarda, vecino
mas cercano + 2-opt) y se descarto: VRP con capacidad y ventanas de
tiempo es una clase de problema distinta (hay que decidir que parada
va con que vehiculo Y en que orden, con verificacion de factibilidad
en cada movimiento), no una extension menor del TSP. OR-Tools es la
libreria que se usa en produccion para exactamente este problema.

No calcula la matriz de distancias por su cuenta: `server.py` la pide a
OSRM y la pasa ya hecha. Si no llega (OSRM no respondio), cae a
distancia en linea recta (formula de haversine), igual que el fallback
honesto que ya usa Gaiarda. Ver docs/fuentes/osrm.md.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field

from ortools.constraint_solver import pywrapcp, routing_enums_pb2

_ESCALA_METROS = 1000  # OR-Tools trabaja con costos enteros; escalamos km -> metros
_HORIZONTE_MIN = 7 * 24 * 60  # sin jornada, una semana: no limita a nadie
# Un vehiculo de mas cuesta como 10,000 km recorridos: con `minimizar_vehiculos`,
# el solver prefiere cualquier rodeo antes que sacar otro vehiculo.
_COSTO_VEHICULO = 10_000 * _ESCALA_METROS
# Dejar una parada sin atender cuesta mas que cualquier ruta posible: solo se
# deja cuando de verdad no cabe (capacidad, jornada, ventana o vehiculo).
_COSTO_OMITIR = 1_000 * _COSTO_VEHICULO


@dataclass
class Parada:
    lat: float
    lon: float
    demanda: int = 0
    ventana_inicio_min: int | None = None
    ventana_fin_min: int | None = None
    servicio_min: float = 0
    # Indices de los vehiculos que pueden atenderla; None = cualquiera, [] = ninguno
    # (con `omitibles` sale en `omitidas`; sin eso, no hay solucion).
    vehiculos: list[int] | None = None

    def __post_init__(self) -> None:
        tiene_inicio = self.ventana_inicio_min is not None
        tiene_fin = self.ventana_fin_min is not None
        if tiene_inicio != tiene_fin:
            raise ValueError("ventana_inicio_min y ventana_fin_min van juntas o ninguna")
        if tiene_inicio and self.ventana_inicio_min > self.ventana_fin_min:
            raise ValueError("ventana_inicio_min no puede ser mayor que ventana_fin_min")
        if self.servicio_min < 0:
            raise ValueError("servicio_min no puede ser negativo")


@dataclass
class Vehiculo:
    capacidad: int
    # Indice de la parada donde arranca y a donde vuelve; None = el `deposito` comun.
    deposito: int | None = None


@dataclass
class RutaVehiculo:
    vehiculo_id: int
    orden_paradas: list[int]  # indices de Parada, en orden de visita (incluye deposito al inicio/fin)
    distancia_km: float
    minutos: float = 0.0  # manejo, servicio y espera, de salir a volver
    carga: int = 0


@dataclass
class SolucionVRP:
    rutas: list[RutaVehiculo] = field(default_factory=list)
    distancia_total_km: float = 0.0
    omitidas: list[int] = field(default_factory=list)  # paradas que no cupieron


def _distancia_haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    radio_tierra_km = 6371.0
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2) ** 2
    return 2 * radio_tierra_km * math.asin(math.sqrt(a))


def matriz_haversine_km(paradas: list[Parada]) -> list[list[float]]:
    """Matriz de distancia en linea recta entre cada par de paradas."""
    return [
        [_distancia_haversine_km(a.lat, a.lon, b.lat, b.lon) for b in paradas]
        for a in paradas
    ]


def resolver_vrp(
    paradas: list[Parada],
    vehiculos: list[Vehiculo],
    deposito: int = 0,
    velocidad_kmh: float = 40.0,
    tiempo_limite_segundos: int = 5,
    matriz_km: list[list[float]] | None = None,
    matriz_min: list[list[float]] | None = None,
    jornada_min: float | None = None,
    omitibles: bool = False,
    minimizar_vehiculos: bool = False,
) -> SolucionVRP | None:
    """Resuelve el VRP. Regresa `None` si no hay solucion factible con
    esas restricciones (ej. la demanda total no cabe en la capacidad
    disponible, o una ventana de tiempo es imposible de cumplir), en
    vez de forzar una respuesta incorrecta.

    `matriz_km`/`matriz_min`: si se dan (ej. del cliente OSRM,
    distancia y duracion real por carretera), se usan tal cual en vez
    de estimarlas. Sin ellas, cae a linea recta (haversine) para
    distancia, y a `distancia / velocidad_kmh` para tiempo, igual que
    el fallback honesto que ya usa Gaiarda cuando OSRM no responde.

    Cada vehiculo sale de su `deposito` y vuelve a el; las paradas que son
    deposito de algun vehiculo no se visitan como entrega. `jornada_min`
    acota los minutos de cada vehiculo, de salir a volver. Con `omitibles`,
    lo que no cabe se regresa en `omitidas` en vez de `None`; con
    `minimizar_vehiculos`, usar un vehiculo menos pesa mas que los km.
    """
    if not paradas or not vehiculos:
        return None

    n = len(paradas)
    depositos_veh = [deposito if v.deposito is None else v.deposito for v in vehiculos]
    if any(not 0 <= d < n for d in depositos_veh):
        raise ValueError("cada deposito debe ser un indice valido de paradas")
    son_deposito = set(depositos_veh)
    for i, p in enumerate(paradas):
        if p.vehiculos is not None and any(not 0 <= v < len(vehiculos) for v in p.vehiculos):
            raise ValueError(f"la parada {i} permite un vehiculo que no existe")
        if p.vehiculos == [] and not omitibles and i not in son_deposito:
            return None

    matriz_km = matriz_km if matriz_km is not None else matriz_haversine_km(paradas)
    if matriz_min is None:
        matriz_min = [[km / velocidad_kmh * 60 for km in fila] for fila in matriz_km]

    manager = pywrapcp.RoutingIndexManager(n, len(vehiculos), depositos_veh, depositos_veh)
    routing = pywrapcp.RoutingModel(manager)

    def distancia_callback(desde_idx: int, hasta_idx: int) -> int:
        desde = manager.IndexToNode(desde_idx)
        hasta = manager.IndexToNode(hasta_idx)
        return round(matriz_km[desde][hasta] * _ESCALA_METROS)

    indice_transito = routing.RegisterTransitCallback(distancia_callback)
    routing.SetArcCostEvaluatorOfAllVehicles(indice_transito)
    if minimizar_vehiculos:
        routing.SetFixedCostOfAllVehicles(_COSTO_VEHICULO)

    def demanda_callback(idx: int) -> int:
        nodo = manager.IndexToNode(idx)
        # En el deposito se carga, no se entrega.
        return 0 if nodo in son_deposito else paradas[nodo].demanda

    indice_demanda = routing.RegisterUnaryTransitCallback(demanda_callback)
    routing.AddDimensionWithVehicleCapacity(
        indice_demanda,
        0,  # sin holgura de capacidad
        [v.capacidad for v in vehiculos],
        True,  # cada vehiculo arranca vacio
        "Capacidad",
    )

    # El tiempo de un tramo es manejar mas el servicio en la parada de donde sale.
    def tiempo_callback(desde_idx: int, hasta_idx: int) -> int:
        desde = manager.IndexToNode(desde_idx)
        hasta = manager.IndexToNode(hasta_idx)
        servicio = 0 if desde in son_deposito else paradas[desde].servicio_min
        return round(matriz_min[desde][hasta] + servicio)

    indice_tiempo = routing.RegisterTransitCallback(tiempo_callback)
    routing.AddDimension(
        indice_tiempo,
        _HORIZONTE_MIN,  # holgura maxima (tiempo de espera permitido en una parada)
        _HORIZONTE_MIN,  # tiempo maximo por vehiculo
        False,
        "Tiempo",
    )
    dimension_tiempo = routing.GetDimensionOrDie("Tiempo")
    for i, parada in enumerate(paradas):
        if parada.ventana_inicio_min is None or i in son_deposito:
            continue
        dimension_tiempo.CumulVar(manager.NodeToIndex(i)).SetRange(
            parada.ventana_inicio_min, parada.ventana_fin_min
        )
    for v in range(len(vehiculos)):
        if jornada_min is not None:
            dimension_tiempo.SetSpanUpperBoundForVehicle(round(jornada_min), v)
        # Salir lo mas tarde y volver lo mas temprano: los minutos de la ruta
        # no cuentan esperas en el deposito.
        routing.AddVariableMaximizedByFinalizer(dimension_tiempo.CumulVar(routing.Start(v)))
        routing.AddVariableMinimizedByFinalizer(dimension_tiempo.CumulVar(routing.End(v)))

    for i, parada in enumerate(paradas):
        if i in son_deposito:
            continue
        idx = manager.NodeToIndex(i)
        if omitibles:
            routing.AddDisjunction([idx], _COSTO_OMITIR)
        if parada.vehiculos is not None:
            # -1 es "nadie": hace falta para poder omitirla.
            routing.VehicleVar(idx).SetValues(([-1] if omitibles else []) + list(parada.vehiculos))

    parametros = pywrapcp.DefaultRoutingSearchParameters()
    parametros.first_solution_strategy = routing_enums_pb2.FirstSolutionStrategy.PATH_CHEAPEST_ARC
    parametros.local_search_metaheuristic = (
        routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH
    )
    parametros.time_limit.FromSeconds(tiempo_limite_segundos)

    solucion = routing.SolveWithParameters(parametros)
    if solucion is None:
        return None

    rutas = []
    visitadas: set[int] = set()
    distancia_total_km = 0.0
    for vehiculo_id in range(len(vehiculos)):
        idx = routing.Start(vehiculo_id)
        orden = []
        distancia_ruta_km = 0.0
        while not routing.IsEnd(idx):
            orden.append(manager.IndexToNode(idx))
            idx_siguiente = solucion.Value(routing.NextVar(idx))
            distancia_ruta_km += matriz_km[manager.IndexToNode(idx)][manager.IndexToNode(idx_siguiente)]
            idx = idx_siguiente
        orden.append(manager.IndexToNode(idx))
        visitadas.update(orden)

        inicio = solucion.Value(dimension_tiempo.CumulVar(routing.Start(vehiculo_id)))
        fin = solucion.Value(dimension_tiempo.CumulVar(routing.End(vehiculo_id)))
        rutas.append(
            RutaVehiculo(
                vehiculo_id=vehiculo_id,
                orden_paradas=orden,
                distancia_km=round(distancia_ruta_km, 3),
                minutos=float(fin - inicio) if len(orden) > 2 else 0.0,
                carga=sum(paradas[i].demanda for i in orden[1:-1]),
            )
        )
        distancia_total_km += distancia_ruta_km

    omitidas = [i for i in range(n) if i not in son_deposito and i not in visitadas]
    return SolucionVRP(
        rutas=rutas, distancia_total_km=round(distancia_total_km, 3), omitidas=omitidas
    )
