"""Zonas candidatas: qué AGEB cumplen criterios que se ven y se mueven.

No es un puntaje (RNF5, docs/arquitectura/decisiones.md). Hay dos criterios, se
aplican los dos y nada se suma ni se pondera: un indicador del censo con un
mínimo, y minutos en auto hasta el negocio más cercano del rubro. Los minutos
van en los dos sentidos: lejos de la competencia (al menos N) o cerca de ella
(N o menos), para los rubros que se agrupan (patrones.py). Se ordena por uno de
los dos criterios, y se dice cuántas AGEB dejó fuera cada uno.

Los minutos salen de la misma matriz de OSRM que usa /logistica, desde tres puntos
de cada AGEB donde vive gente, y cuenta el de en medio. Con Zapopan tarda segundos,
así que se calculan una vez y se guardan: mover un criterio solo vuelve a filtrar.
"""

from __future__ import annotations

import asyncio
import math
from collections import OrderedDict

import numpy as np
from psycopg_pool import AsyncConnectionPool
from scipy.spatial import cKDTree

from mapo_core import consultas
from mapo_core.isocronas import VELOCIDAD_FALLBACK_KMH
from mapo_core.osrm_client import OSRMClient

INDICADORES = {
    "pobtot": "Población total",
    "tothog": "Hogares",
    "p_0a2": "Población de 0 a 2 años",
    "p_6a11": "Población de 6 a 11 años",
    "p_18a24": "Población de 18 a 24 años",
    "p_60ymas": "Población de 60 años o más",
    "pocupada": "Población ocupada",
    "vph_autom": "Viviendas con automóvil",
}

# Destinos por AGEB, los más cercanos en línea recta: el más cercano en línea
# recta no suele ser el más cercano por calle (docs/producto/buscador.md).
VECINOS = 10

# Puntos por AGEB. Con uno solo, un coto hacía ver lejos a la AGEB entera. Medido contra
# todas las manzanas de Zapopan: 3 dejan cerca de la mitad de candidatas equivocadas y 5
# casi no mejoran (docs/producto/buscador.md).
PUNTOS_POR_AGEB = 3

# Orígenes por llamada, sean AGEB o puntos de AGEB: 25 con 10 destinos cada uno son
# 6,250 celdas como mucho; `osrm-routed` rechaza más de 10,000 por llamada y la URL no
# puede pasar de unos 25 KB.
AGEBS_POR_LOTE = 25
LLAMADAS_A_LA_VEZ = 4

# Cabe Jalisco entero (4,932 AGEB): medido el 2026-12-04 en pruebas, 6.9 s y menos de
# 100 MB, contra 5 s de la zona metropolitana. Antes era 2,000, fijado en dev a 25 s.
MAX_AGEBS = 5000

# (puntos de las AGEB, minutos por AGEB y desde dónde). Solo lo calculado por calle; la llave
# lleva la versión de DENUE del estado (`consultas.version_denue`), así que una
# recarga lo deja sin usar. Con esto, mover un criterio es una consulta al censo
# y un filtro.
_MINUTOS_GUARDADOS = 32
_guardados: OrderedDict[tuple, tuple[list[tuple], dict[str, tuple[float | None, float, float]]]] = OrderedDict()


class DemasiadasZonas(Exception):
    pass


def plano(lat: np.ndarray, lon: np.ndarray, lat_media: float) -> np.ndarray:
    """Coordenadas en km, equirectangular: basta para hallar vecinos."""
    return np.column_stack([lat * 111.32, lon * 111.32 * math.cos(math.radians(lat_media))])


async def minutos_por_calle(
    osrm: OSRMClient,
    origenes: list[tuple[float, float]],
    destinos_latlon: np.ndarray,
    vecinos: np.ndarray,
    *,
    a_la_vez: int = LLAMADAS_A_LA_VEZ,
    reintentos: int = 0,
    **opciones,
) -> list[tuple[float | None, int | None]] | None:
    """(minutos, índice del destino) de cada origen a su destino más cercano por
    calle, entre sus `vecinos` en línea recta. (None, None) si ninguno tiene ruta.
    None completo si falla cualquier lote tras `reintentos`: no se mezclan métodos.
    `opciones` va tal cual a `duraciones_matriz`."""
    limite = asyncio.Semaphore(a_la_vez)

    async def lote(inicio: int) -> list[tuple[float | None, int | None]] | None:
        filas = vecinos[inicio : inicio + AGEBS_POR_LOTE]
        destinos = sorted({int(i) for fila in filas for i in fila})
        posicion = {i: j for j, i in enumerate(destinos)}
        matriz = None
        for intento in range(reintentos + 1):
            async with limite:
                matriz = await osrm.duraciones_matriz(
                    origenes[inicio : inicio + AGEBS_POR_LOTE],
                    [(float(destinos_latlon[i, 0]), float(destinos_latlon[i, 1])) for i in destinos],
                    **opciones,
                )
            if matriz is not None:
                break
            if intento < reintentos:
                await asyncio.sleep(2**intento)
        if matriz is None:
            return None
        salida = []
        for fila_matriz, fila_vecinos in zip(matriz, filas):
            alcanzables = [(t, int(i)) for i in fila_vecinos if (t := fila_matriz[posicion[int(i)]]) is not None]
            salida.append(min(alcanzables, default=(None, None)))
        return salida

    lotes = await asyncio.gather(*(lote(i) for i in range(0, len(origenes), AGEBS_POR_LOTE)))
    if any(t is None for t in lotes):
        return None
    return [t for tiempos in lotes for t in tiempos]


def _el_de_en_medio(medidos: list[tuple[float | None, float, float]]) -> tuple[float | None, float, float]:
    """El punto con los minutos medianos de una AGEB: uno de los medidos, nunca un
    promedio, para que la isócrona de la zona salga de donde salió la cifra. Los que no
    tienen ruta no cuentan; si son todos, el primero, sin minutos."""
    con_ruta = sorted((m for m in medidos if m[0] is not None), key=lambda m: m[0])
    return con_ruta[(len(con_ruta) - 1) // 2] if con_ruta else medidos[0]


async def minutos_a_negocios(
    osrm: OSRMClient,
    agebs: list[tuple],
    habitados: dict[str, list[tuple[float, float]]],
    negocios: list[tuple[float, float]],
) -> tuple[dict[str, tuple[float | None, float, float]], str]:
    """{cvegeo: (minutos, lat, lon)} y el método, desde los puntos `habitados` de cada
    AGEB; sin ellos, desde el suyo (`puntos_de_agebs`). Sin OSRM, línea recta a
    velocidad asumida y se dice, igual que el círculo de las isócronas."""
    origenes = [(a[0], lat, lon) for a in agebs for lat, lon in habitados.get(a[0]) or [(a[3], a[4])]]
    puntos = np.array(negocios, dtype=float)
    coords = np.array([o[1:] for o in origenes], dtype=float)
    lat_media = float(coords[:, 0].mean())
    arbol = cKDTree(plano(puntos[:, 0], puntos[:, 1], lat_media))
    k = min(VECINOS, len(puntos))
    distancias, vecinos = arbol.query(plano(coords[:, 0], coords[:, 1], lat_media), k=k)
    distancias, vecinos = distancias.reshape(len(origenes), k), vecinos.reshape(len(origenes), k)

    tiempos = await minutos_por_calle(osrm, [o[1:] for o in origenes], puntos, vecinos)
    if tiempos is None:
        minutos = (distancias[:, 0] / VELOCIDAD_FALLBACK_KMH * 60).round(2).tolist()
        metodo = "linea_recta_aproximada"
    else:
        minutos, metodo = [t for t, _ in tiempos], "carretera_real"

    por_ageb: dict[str, list[tuple[float | None, float, float]]] = {}
    for (cvegeo, lat, lon), t in zip(origenes, minutos):
        por_ageb.setdefault(cvegeo, []).append((t, lat, lon))
    return {cvegeo: _el_de_en_medio(medidos) for cvegeo, medidos in por_ageb.items()}, metodo


def _para_mostrar(valor: float | None) -> float | None:
    """4000.0 regresa como 4000: va directo al campo de la pantalla."""
    return int(valor) if valor is not None and float(valor).is_integer() else valor


def _mediana(valores: list[float]) -> float | None:
    """Dónde arranca un criterio: la mediana de lo que hay. Es solo el punto
    de partida, y la pantalla lo dice."""
    return float(np.median(valores)) if valores else None


async def minutos_de_agebs(
    pool: AsyncConnectionPool,
    osrm: OSRMClient,
    cve_ent: str,
    cve_muns: list[str],
    clases: list[str],
) -> tuple[list[tuple], dict[str, tuple[float | None, float, float]], str]:
    """Las AGEB, {cvegeo: (minutos, lat, lon)} al negocio más cercano y el método
    (`sin_negocios` si no hay ninguno en el estado). Lo calculado por calle se guarda."""
    version = await consultas.version_denue(pool, cve_ent)
    llave = (version, cve_ent, tuple(sorted(cve_muns)), tuple(sorted(clases)))
    if llave in _guardados:
        _guardados.move_to_end(llave)
        return *_guardados[llave], "carretera_real"
    agebs = await consultas.puntos_de_agebs(pool, cve_ent, cve_muns)
    if len(agebs) > MAX_AGEBS:
        raise DemasiadasZonas(
            f"Son {len(agebs):,} AGEB: las zonas candidatas llegan a {MAX_AGEBS:,}. Elige menos municipios."
        )
    negocios = await consultas.ubicaciones_de_clases(pool, cve_ent, clases) if clases else []
    if not negocios or not agebs:
        return agebs, {}, "sin_negocios"
    habitados = await consultas.puntos_habitados(pool, cve_ent, cve_muns, PUNTOS_POR_AGEB)
    por_ageb, metodo = await minutos_a_negocios(osrm, agebs, habitados, negocios)
    if metodo == "carretera_real":
        _guardados[llave] = (agebs, por_ageb)
        if len(_guardados) > _MINUTOS_GUARDADOS:
            _guardados.popitem(last=False)
    return agebs, por_ageb, metodo


async def calcular(
    pool: AsyncConnectionPool,
    osrm: OSRMClient,
    cve_ent: str,
    cve_muns: list[str],
    clases: list[str],
    *,
    indicador: str,
    minimo: float | None,
    minutos: float | None,
    orden: str,
    unidad: str,
    sentido: str = "lejos",
) -> dict:
    avisos: list[str] = []
    agebs, por_ageb, metodo = await minutos_de_agebs(pool, osrm, cve_ent, cve_muns, clases)
    if metodo == "sin_negocios" and agebs:
        avisos.append(
            f"No hay {unidad} del rubro con ubicación en el estado: la distancia no descarta ninguna zona."
        )
    if metodo == "linea_recta_aproximada":
        avisos.append(
            f"OSRM no respondió: los minutos son línea recta a {VELOCIDAD_FALLBACK_KMH:.0f} km/h, no tiempo real por calle."
        )
    usa_minutos = metodo != "sin_negocios"

    valores = await consultas.valores_por_ageb(pool, cve_ent, cve_muns, indicador)
    filas = []
    for cvegeo, cve_ageb, municipio, *punto in agebs:
        minutos_ageb, lat, lon = por_ageb.get(cvegeo, (None, *punto))
        filas.append(
            {
                "cvegeo": cvegeo,
                "ageb": cve_ageb,
                "municipio": municipio,
                "lat": round(lat, 5),
                "lon": round(lon, 5),
                "valor": valores.get(cvegeo),
                "minutos": minutos_ageb,
            }
        )
    con_dato = [f for f in filas if f["valor"] is not None and (f["minutos"] is not None or not usa_minutos)]

    if minimo is None:
        mediana = _mediana([f["valor"] for f in con_dato])
        minimo = round(mediana) if mediana is not None else 0
    if minutos is None and usa_minutos:
        # El campo es de minutos enteros, y "1.9 minutos" no dice más que 2.
        mediana = _mediana([f["minutos"] for f in con_dato])
        minutos = math.ceil(mediana) if mediana is not None else 0

    def cumple_indicador(f: dict) -> bool:
        return f["valor"] >= minimo

    def cumple_minutos(f: dict) -> bool:
        if not usa_minutos:
            return True
        return f["minutos"] <= minutos if sentido == "cerca" else f["minutos"] >= minutos

    candidatas = [f for f in con_dato if cumple_indicador(f) and cumple_minutos(f)]
    clave = "minutos" if orden == "minutos" and usa_minutos else "valor"
    # Por minutos va primero lo que más cumple: lo más lejos, o lo más cerca.
    signo = 1 if clave == "minutos" and sentido == "cerca" else -1
    candidatas.sort(key=lambda f: (signo * f[clave], f["cvegeo"]))

    return {
        "indicador": indicador,
        "etiqueta": INDICADORES[indicador],
        "metodo": metodo,
        "criterios": {
            "minimo": _para_mostrar(minimo),
            "minutos": _para_mostrar(minutos),
            "orden": "minutos" if clave == "minutos" else "indicador",
            "sentido": sentido,
        },
        "total": len(filas),
        "total_candidatas": len(candidatas),
        # Cada criterio por separado: una AGEB puede fallar los dos.
        "descartes": {
            "sin_dato": len(filas) - len(con_dato),
            "por_indicador": sum(not cumple_indicador(f) for f in con_dato),
            "por_minutos": sum(not cumple_minutos(f) for f in con_dato),
        },
        # Todas: ocultar un renglón sube al siguiente y un clic en el plano trae el suyo
        # sin volver a preguntar. Cuántas se listan lo decide la pantalla.
        "filas": candidatas,
        "avisos": avisos,
    }
