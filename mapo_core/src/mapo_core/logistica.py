"""Logística de reparto (sesión 29i): rutas con su costo y simulación de una zona.
Ver docs/producto/logistica.md.

El VRP (`vrp.py`) decide qué parada va con qué vehículo y en qué orden; aquí se le pone
encima lo que cuesta cada ruta, por separado y sin sumarlo en un número único:
- Combustible: km de la ruta entre el rendimiento del vehículo, por el precio mediano
  del litro en el estado del depósito (CRE), con el rango de los cuartiles.
- Casetas: los km de cuota que dice OSRM y las casetas de OSM que cruza la ruta, con la
  tarifa de CAPUFE como rango si se emparejaron; si no, se cuentan "sin tarifa".
- La misma ruta sin cuotas (`exclude=toll`), para comparar km y minutos.

La simulación de zona sortea entregas dentro de una zona (según las viviendas del censo
o los negocios de un rubro de DENUE), resuelve el VRP con la flota y la jornada, y lo
repite con otros sorteos: los vehículos y los costos salen como rango entre sorteos.
"""

from __future__ import annotations

import asyncio
import random
from dataclasses import dataclass

from psycopg_pool import AsyncConnectionPool

from mapo_core import casetas, combustible
from mapo_core import zona as zona_comun
from mapo_core.osrm_client import OSRMClient
from mapo_core.vrp import Parada, Vehiculo, _distancia_haversine_km, resolver_vrp

MAX_PARADAS = 200
MAX_ENTREGAS_ZONA = 150
MAX_VEHICULOS_ZONA = 40
SORTEOS = 3

MOTIVO_NADIE = "ningún vehículo de la flota puede llegar a esta parada"
MOTIVO_CARGA = "su demanda no cabe en ningún vehículo que puede llegar"
MOTIVO_JORNADA = "ir, atenderla y volver pasa de la jornada"
MOTIVO_FLOTA = "no cupo con las demás: falta flota o jornada"


@dataclass
class VehiculoCosto:
    """Lo que hace falta para el costo de un vehículo, aparte de su capacidad."""

    clase: str = "automovil"  # clase de CAPUFE
    producto: str = "regular"  # combustible de la CRE
    rendimiento_km_l: float | None = None


async def _cargadas(conn) -> bool:
    cursor = await conn.execute("SELECT EXISTS (SELECT 1 FROM fuente_casetas_osm)")
    return (await cursor.fetchone())[0]


async def matriz(osrm: OSRMClient, paradas: list[Parada], evitar_cuotas: bool) -> tuple[dict | None, str]:
    resultado = await osrm.matriz_carretera([(p.lat, p.lon) for p in paradas], excluir_cuotas=evitar_cuotas)
    return resultado, "carretera_real" if resultado is not None else "linea_recta_aproximada"


def motivos(paradas: list[Parada], vehiculos: list[Vehiculo], omitidas: list[int], matriz_min, jornada_min,
            velocidad_kmh: float, deposito: int) -> list[dict]:
    """Por qué no entró cada parada omitida: lo que se puede decir de ella sola, o
    que no cupo con las demás."""
    salida = []
    for i in omitidas:
        p = paradas[i]
        quienes = range(len(vehiculos)) if p.vehiculos is None else p.vehiculos
        if not quienes:
            motivo = MOTIVO_NADIE
        elif all(p.demanda > vehiculos[v].capacidad for v in quienes):
            motivo = MOTIVO_CARGA
        elif jornada_min is not None and all(
            _ida_y_vuelta(paradas, i, deposito if vehiculos[v].deposito is None else vehiculos[v].deposito,
                          matriz_min, velocidad_kmh) > jornada_min
            for v in quienes
        ):
            motivo = MOTIVO_JORNADA
        else:
            motivo = MOTIVO_FLOTA
        salida.append({"parada": i, "motivo": motivo})
    return salida


def _ida_y_vuelta(paradas, i, d, matriz_min, velocidad_kmh) -> float:
    if matriz_min is not None:
        ida, vuelta = matriz_min[d][i], matriz_min[i][d]
    else:
        km = _distancia_haversine_km(paradas[d].lat, paradas[d].lon, paradas[i].lat, paradas[i].lon)
        ida = vuelta = km / velocidad_kmh * 60
    return ida + paradas[i].servicio_min + vuelta


async def costear(
    pool: AsyncConnectionPool, osrm: OSRMClient, paradas: list[Parada], vehiculos: list[Vehiculo],
    costos: list[VehiculoCosto], rutas, metodo: str, evitar_cuotas: bool, deposito: int,
    precios: dict[str, float] | None = None,
) -> tuple[list[dict], dict]:
    """Cada ruta con su geometría y lo que cuesta, y los totales. Las rutas vacías
    (vehículo sin paradas) no se piden a OSRM."""
    precios = precios or {}
    cache_precio: dict[tuple[int, str], dict | None] = {}
    async with pool.connection() as conn:
        hay_casetas = await _cargadas(conn)
        salida = []
        for r in rutas:
            costo = costos[r.vehiculo_id]
            d = deposito if vehiculos[r.vehiculo_id].deposito is None else vehiculos[r.vehiculo_id].deposito
            fila = {
                "vehiculo_id": r.vehiculo_id, "orden_paradas": r.orden_paradas, "distancia_km": r.distancia_km,
                "minutos": r.minutos, "carga": r.carga, "geometria": None, "km_cuota": None,
                "casetas": None, "libre": None, "combustible": None,
            }
            if len(r.orden_paradas) <= 2:
                salida.append(fila)
                continue
            km = r.distancia_km
            if metodo == "carretera_real":
                coords = [(paradas[i].lat, paradas[i].lon) for i in r.orden_paradas]
                det = await osrm.ruta(coords, excluir_cuotas=evitar_cuotas)
                if det is not None:
                    km = det["km"]
                    fila.update(geometria=det["geometria"], km_cuota=det["km_cuota"])
                    if hay_casetas and det["km_cuota"] is not None:
                        fila["casetas"] = await casetas.en_ruta(conn, det["cuota"], costo.clase)
                    if not evitar_cuotas and det["km_cuota"]:
                        libre = await osrm.ruta(coords, excluir_cuotas=True)
                        if libre is not None:
                            fila["libre"] = {"km": libre["km"], "minutos_manejo": libre["minutos"],
                                             "minutos_manejo_cuota": det["minutos"]}
            fila["combustible"] = await _combustible(conn, cache_precio, paradas[d], d, costo, km, precios)
            salida.append(fila)
    return salida, totales(salida)


async def _combustible(conn, cache, deposito: Parada, d: int, costo: VehiculoCosto, km: float,
                       precios: dict[str, float]) -> dict | None:
    if not costo.rendimiento_km_l:
        return None
    litros = km / costo.rendimiento_km_l
    if costo.producto in precios:
        p = precios[costo.producto]
        return {"litros": round(litros, 1), "precio": p, "costo": round(litros * p, 2),
                "costo_min": round(litros * p, 2), "costo_max": round(litros * p, 2),
                "producto": costo.producto, "fuente": "precio que diste"}
    clave = (d, costo.producto)
    if clave not in cache:
        cache[clave] = await combustible.precio(conn, deposito.lon, deposito.lat, costo.producto)
    ref = cache[clave]
    if ref is None:
        return {"litros": round(litros, 1), "precio": None, "costo": None, "costo_min": None, "costo_max": None,
                "producto": costo.producto, "fuente": None}
    return {"litros": round(litros, 1), "precio": ref["mediana"], "costo": round(litros * ref["mediana"], 2),
            "costo_min": round(litros * ref["p25"], 2), "costo_max": round(litros * ref["p75"], 2),
            "producto": costo.producto, "lugar": ref["lugar"], "estaciones": ref["estaciones"],
            "fecha": ref["fecha"], "fuente": ref["fuente"]}


def totales(rutas: list[dict]) -> dict:
    usadas = [r for r in rutas if len(r["orden_paradas"]) > 2]
    comb = [r["combustible"] for r in usadas if r["combustible"] and r["combustible"]["costo"] is not None]
    cas = [r["casetas"] for r in usadas if r["casetas"] is not None]
    cuota = [r["km_cuota"] for r in usadas]
    return {
        "vehiculos": len(usadas),
        "km": round(sum(r["distancia_km"] for r in usadas), 1),
        "minutos_max": max((r["minutos"] for r in usadas), default=0),
        # Un total de cuota solo si todas las rutas lo traen: si no, None, no un cero.
        "km_cuota": round(sum(cuota), 1) if cuota and all(c is not None for c in cuota) else None,
        "combustible": {
            "costo": round(sum(c["costo"] for c in comb), 2), "costo_min": round(sum(c["costo_min"] for c in comb), 2),
            "costo_max": round(sum(c["costo_max"] for c in comb), 2), "rutas_sin_costo": len(usadas) - len(comb),
        },
        "casetas": None if not cas else {
            "min": round(sum(c["min"] for c in cas), 2), "max": round(sum(c["max"] for c in cas), 2),
            "cruzadas": sum(1 for c in cas for k in c["casetas"] if k["cruza"]),
            "cerca": sum(c["cerca"] for c in cas), "sin_tarifa": sum(c["sin_tarifa"] for c in cas),
            "rutas_sin_dato": len(usadas) - len(cas),
        },
    }


# ---------------------------------------------------------------- zona de reparto


async def sortear(pool: AsyncConnectionPool, zona: dict, n: int, fuente: str, semilla: int,
                  clases: list[str] | None = None, patron: str | None = None) -> tuple[list[tuple[float, float]], int]:
    """`n` puntos (lon, lat) de entrega en la zona y de cuántos se sorteó. Con
    `viviendas`, cada entrega cae en una AGEB con probabilidad proporcional a sus
    viviendas habitadas (Censo 2020) y en un punto al azar dentro de ella (y de la
    zona); con `negocios`, son negocios reales de DENUE del rubro, sin repetir."""
    rnd = random.Random(semilla)
    if fuente == "negocios":
        from mapo_core import consultas

        puntos, _ = await consultas.negocios_de_zona(pool, zona, patron=patron, clases=clases, margen_m=0)
        dentro = sorted(((p.lon, p.lat) for p in puntos if not p.fuera))
        return (rnd.sample(dentro, n) if len(dentro) > n else dentro), len(dentro)

    cte, donde, params = zona_comun.filtro_agebs(zona)
    geometrica = bool(cte)
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""{'WITH ' + cte if cte else ''}
                SELECT a.cvegeo, c.tvivhab FROM agebs a
                JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo AND c.nivel = 'ageb'
                WHERE {donde} AND c.tvivhab > 0 ORDER BY a.cvegeo""",
            params,
        )
        agebs = await cursor.fetchall()
        if not agebs:
            return [], 0
        elegidas = rnd.choices([a for a, _ in agebs], weights=[v for _, v in agebs], k=n)
        cuantas: dict[str, int] = {}
        for a in elegidas:
            cuantas[a] = cuantas.get(a, 0) + 1
        # Con una zona dibujada, la AGEB recortada a ella (su punto de dentro está en la zona).
        geom = "ST_CollectionExtract(ST_Intersection(a.geom, (SELECT geom FROM z)), 3)" if geometrica else "a.geom"
        cursor = await conn.execute(
            f"""{'WITH ' + cte if cte else ''}
                SELECT ST_X(p.geom), ST_Y(p.geom) FROM agebs a
                JOIN unnest(%(claves)s::text[], %(cuantas)s::int[]) AS k(cvegeo, n) USING (cvegeo)
                CROSS JOIN LATERAL ST_Dump(ST_GeneratePoints({geom}, k.n, %(semilla)s)) p
                ORDER BY a.cvegeo, 1, 2""",
            {**params, "claves": list(cuantas), "cuantas": list(cuantas.values()), "semilla": semilla + 1},
        )
        filas = await cursor.fetchall()
    return [(lon, lat) for lon, lat in filas], sum(v for _, v in agebs)


async def simular(
    pool: AsyncConnectionPool, osrm: OSRMClient, zona: dict, deposito: tuple[float, float], entregas: int,
    fuente: str, vehiculo: Vehiculo, costo: VehiculoCosto, max_vehiculos: int, jornada_min: float | None,
    servicio_min: float, evitar_cuotas: bool, sorteos: int = SORTEOS, clases: list[str] | None = None,
    patron: str | None = None, precios: dict[str, float] | None = None, tiempo_limite_segundos: int = 5,
) -> dict:
    """Cuántos vehículos hacen falta para `entregas` en la zona con una jornada, y lo
    que cuesta, en `sorteos` sorteos distintos. La primera trae rutas para el plano."""
    resultados = []
    universo = 0
    for s in range(sorteos):
        puntos, universo = await sortear(pool, zona, entregas, fuente, semilla=s, clases=clases, patron=patron)
        if not puntos:
            break
        paradas = [Parada(lat=deposito[1], lon=deposito[0])] + [
            Parada(lat=lat, lon=lon, demanda=1, servicio_min=servicio_min) for lon, lat in puntos
        ]
        flota = [Vehiculo(capacidad=vehiculo.capacidad, deposito=0) for _ in range(max_vehiculos)]
        mat, metodo = await matriz(osrm, paradas, evitar_cuotas)
        solucion = await asyncio.to_thread(
            resolver_vrp, paradas, flota, deposito=0, tiempo_limite_segundos=tiempo_limite_segundos,
            matriz_km=mat["distancias_km"] if mat else None, matriz_min=mat["duraciones_min"] if mat else None,
            jornada_min=jornada_min, omitibles=True, minimizar_vehiculos=True,
        )
        if solucion is None:  # con omitibles siempre hay solución; por si acaso
            continue
        usadas = [r for r in solucion.rutas if len(r.orden_paradas) > 2]
        rutas, tot = await costear(pool, osrm, paradas, flota, [costo] * len(flota), usadas, metodo,
                                   evitar_cuotas, 0, precios)
        omitidas = motivos(paradas, flota, solucion.omitidas, mat["duraciones_min"] if mat else None,
                           jornada_min, 40.0, 0)
        resultados.append({
            "sorteo": s + 1, "metodo": metodo, "entregas": len(puntos), **tot,
            "atendidas": len(puntos) - len(omitidas),
            "fuera_de_alcance": sum(1 for o in omitidas if o["motivo"] == MOTIVO_JORNADA),
            "sin_flota": sum(1 for o in omitidas if o["motivo"] == MOTIVO_FLOTA),
            "puntos": [[lon, lat] for lon, lat in puntos],
            "omitidas": [o["parada"] for o in omitidas],
            "rutas": rutas if s == 0 else None,
        })
    return {"sorteos": resultados, "universo": universo, "resumen": resumen(resultados)}


def resumen(resultados: list[dict]) -> dict | None:
    """Mínimo y máximo entre sorteos de lo que cambia de un sorteo a otro."""
    if not resultados:
        return None

    def rango(f):
        vals = [f(r) for r in resultados]
        vals = [v for v in vals if v is not None]
        return [min(vals), max(vals)] if vals else None

    return {
        "vehiculos": rango(lambda r: r["vehiculos"]),
        "km": rango(lambda r: r["km"]),
        "minutos_max": rango(lambda r: r["minutos_max"]),
        "atendidas": rango(lambda r: r["atendidas"]),
        "fuera_de_alcance": rango(lambda r: r["fuera_de_alcance"]),
        "km_cuota": rango(lambda r: r["km_cuota"]),
        "combustible": rango(lambda r: r["combustible"]["costo"] if not r["combustible"]["rutas_sin_costo"] else None),
        "casetas_min": rango(lambda r: r["casetas"]["min"] if r["casetas"] else None),
        "casetas_max": rango(lambda r: r["casetas"]["max"] if r["casetas"] else None),
        "casetas_sin_tarifa": rango(lambda r: r["casetas"]["sin_tarifa"] if r["casetas"] else None),
    }
