"""Cliente del motor de ruteo real por carretera (OSRM).

Vendorizado y adaptado de Gaiarda (`gaiarda/src/gaiarda/ruteo_osrm.py`):
la API HTTP de OSRM es identica self-hosted o demo publico, asi que
este cliente funciona igual apuntando a cualquiera de los dos.

Diferencias deliberadas contra la version de Gaiarda (no es una copia
literal, es una adaptacion a como ya esta armado mapo_core):
- httpx async, no requests sincrono (mapo_core ya es async de punta a
  punta, ver gaiarda_client.py).
- Variable de entorno propia (MAPO_OSRM_URL), independiente de la de
  Gaiarda (GAIARDA_OSRM_URL): mapo_core no depende del codigo de
  Gaiarda para nada (mapo <-> mapo_core <-> Gaiarda, cada quien su
  propia config), aunque en la practica apunten al mismo servidor.
- Duraciones en minutos, no horas: vrp.py ya trabaja las ventanas de
  tiempo en minutos.

Mismo principio honesto que el original: nunca inventa una distancia.
Si el servicio no responde, o un tramo no es alcanzable por carretera
(OSRM regresa null en esa celda), regresa `None` completo (una matriz
a medias no sirve para el VRP), y quien llama decide si cae de vuelta
a haversine.
"""

from __future__ import annotations

import math
import os

import httpx

OSRM_URL_ENV_VAR = "MAPO_OSRM_URL"
OSRM_BASE_URL_DEMO = "https://router.project-osrm.org"
TIMEOUT_SEGUNDOS = 15.0
# `--max-table-size` de osrm-routed: 100 puntos, o sea 10,000 celdas por llamada.
MAX_CELDAS = 10_000
HUECO_KM = 1.0


def _url_por_defecto() -> str:
    # `or`: el compose de produccion la pasa vacia cuando no hay OSRM propio
    return (os.environ.get(OSRM_URL_ENV_VAR) or OSRM_BASE_URL_DEMO).rstrip("/")


def _coords_url(coords: list[tuple[float, float]]) -> str:
    # OSRM espera "lon,lat;lon,lat;...": al reves del orden (lat, lon)
    # que usa el resto de mapo_core (ver vrp.Parada).
    return ";".join(f"{lon},{lat}" for lat, lon in coords)


class OSRMClient:
    def __init__(
        self,
        base_url: str | None = None,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self._client = httpx.AsyncClient(
            base_url=base_url or _url_por_defecto(),
            transport=transport,
            timeout=TIMEOUT_SEGUNDOS,
        )

    async def aclose(self) -> None:
        await self._client.aclose()

    async def matriz_carretera(
        self, coords: list[tuple[float, float]], excluir_cuotas: bool = False
    ) -> dict | None:
        """Matriz real de distancias (km) y duraciones (min) por
        carretera entre TODOS los pares de puntos, con el servicio `table`
        de OSRM (no N^2 llamadas sueltas). `osrm-routed` rechaza mas de
        `MAX_CELDAS` por llamada: con mas puntos se pide por bloques de filas.
        Con `excluir_cuotas`, sin vias de cuota (`exclude=toll`, la clase que
        el perfil `car.lua` le da a `toll=yes` de OSM).

        `None` si el servicio no responde, o si algun tramo no es
        alcanzable por carretera (una matriz incompleta rompe las
        sumas del VRP, se descarta entera en vez de repararla).
        """
        if len(coords) < 2:
            return {"distancias_km": [[0.0]], "duraciones_min": [[0.0]]}

        n = len(coords)
        filas_por_llamada = max(1, MAX_CELDAS // n)
        distancias_m: list = []
        duraciones_s: list = []
        for desde in range(0, n, filas_por_llamada):
            params = {"annotations": "distance,duration"}
            if n > filas_por_llamada:
                params["sources"] = ";".join(map(str, range(desde, min(n, desde + filas_por_llamada))))
            if excluir_cuotas:
                params["exclude"] = "toll"
            try:
                respuesta = await self._client.get(f"/table/v1/driving/{_coords_url(coords)}", params=params)
                respuesta.raise_for_status()
                datos = respuesta.json()
            except (httpx.HTTPError, ValueError):
                return None
            if datos.get("code") != "Ok" or datos.get("distances") is None or datos.get("durations") is None:
                return None
            distancias_m += datos["distances"]
            duraciones_s += datos["durations"]

        if any(d is None for fila in distancias_m for d in fila):
            return None
        if any(d is None for fila in duraciones_s for d in fila):
            return None

        return {
            "distancias_km": [[round(d / 1000, 3) for d in fila] for fila in distancias_m],
            "duraciones_min": [[round(d / 60, 2) for d in fila] for fila in duraciones_s],
        }

    async def duraciones_desde(
        self, origen: tuple[float, float], destinos: list[tuple[float, float]]
    ) -> list[float] | None:
        """Duracion (minutos) desde `origen` a cada punto de `destinos`,
        en una sola llamada al servicio `table` de OSRM con `sources=0`.

        A diferencia de `matriz_carretera` (que pide la matriz completa
        NxN entre todos los pares), esto solo pide una fila: mucho mas
        barato cuando el origen es fijo y solo interesa que tan lejos
        se llega desde ahi (isocronas). `None` si el servicio no
        responde o algun destino no es alcanzable.
        """
        coords = [origen, *destinos]
        try:
            respuesta = await self._client.get(
                f"/table/v1/driving/{_coords_url(coords)}",
                params={"sources": "0", "annotations": "duration"},
            )
            respuesta.raise_for_status()
            datos = respuesta.json()
        except (httpx.HTTPError, ValueError):
            return None

        if datos.get("code") != "Ok":
            return None

        duraciones_s = datos.get("durations")
        if not duraciones_s:
            return None
        fila = duraciones_s[0]
        if any(d is None for d in fila):
            return None

        return [round(d / 60, 2) for d in fila[1:]]

    async def duraciones_matriz(
        self,
        origenes: list[tuple[float, float]],
        destinos: list[tuple[float, float]],
        acercamiento_kmh: float | None = None,
    ) -> list[list[float | None]] | None:
        """Duracion (minutos) de cada origen a cada destino, en una llamada a
        `table` con `sources` y `destinations`: una fila por origen.

        A diferencia de `matriz_carretera`, un tramo sin ruta no tira la
        matriz: se queda `None` en su celda, porque aqui cada fila se lee por
        separado. `None` completo si el servicio no responde. `osrm-routed`
        rechaza mas de 10,000 celdas por llamada (`--max-table-size`).

        OSRM mide desde el punto del camino más cercano a cada coordenada, no
        desde la coordenada. Con `acercamiento_kmh`, ese tramo (de ida y de
        llegada) se suma a esa velocidad: una ranchería a 2 km del camino no
        queda a cero minutos de él.
        """
        indices = range(len(origenes) + len(destinos))
        try:
            respuesta = await self._client.get(
                f"/table/v1/driving/{_coords_url([*origenes, *destinos])}",
                params={
                    "sources": ";".join(map(str, indices[: len(origenes)])),
                    "destinations": ";".join(map(str, indices[len(origenes) :])),
                    "annotations": "duration",
                },
            )
            respuesta.raise_for_status()
            datos = respuesta.json()
        except (httpx.HTTPError, ValueError):
            return None

        if datos.get("code") != "Ok" or not datos.get("durations"):
            return None
        if acercamiento_kmh is None:
            return [[None if d is None else round(d / 60, 2) for d in fila] for fila in datos["durations"]]

        def tramo(puntos: list[dict] | None, n: int) -> list[float]:
            # minutos = metros / (km/h * 1000 / 60)
            metros = [float(p.get("distance") or 0) for p in (puntos or [])]
            return [m / (acercamiento_kmh * 1000 / 60) for m in metros] if len(metros) == n else [0.0] * n

        ida = tramo(datos.get("sources"), len(origenes))
        llegada = tramo(datos.get("destinations"), len(destinos))
        return [
            [None if d is None else round(d / 60 + ida[i] + llegada[j], 2) for j, d in enumerate(fila)]
            for i, fila in enumerate(datos["durations"])
        ]

    async def ruta(
        self, coords_en_orden: list[tuple[float, float]], excluir_cuotas: bool = False
    ) -> dict | None:
        """La ruta real por carretera siguiendo el orden de visita ya
        decidido: `geometria` (GeoJSON LineString), `km`, `minutos`, `km_cuota`
        y `cuota` (MultiLineString de los tramos de cuota, para cruzarlo con las
        casetas). `None` si el servicio no responde o no hay una ruta continua
        entre todos los puntos en ese orden.

        OSRM no sabe de precios, pero cada interseccion dice las clases del
        camino que sale de ella (`toll` en las vias `toll=yes` de OSM): un
        tramo entre dos intersecciones es de cuota si la de donde sale lo es.
        El demo publico no da clases: ahi `km_cuota` sale `None`, no cero.
        """
        if len(coords_en_orden) < 2:
            return None

        params = {"overview": "full", "geometries": "geojson", "steps": "true"}
        if excluir_cuotas:
            params["exclude"] = "toll"
        try:
            respuesta = await self._client.get(
                f"/route/v1/driving/{_coords_url(coords_en_orden)}", params=params
            )
            respuesta.raise_for_status()
            datos = respuesta.json()
        except (httpx.HTTPError, ValueError):
            return None

        if datos.get("code") != "Ok" or not datos.get("routes"):
            return None
        r = datos["routes"][0]
        km_cuota, cuota, hay_clases = _tramos_de_cuota(r.get("legs") or [])
        return {
            "geometria": r["geometry"],
            "km": round(r["distance"] / 1000, 3),
            "minutos": round(r["duration"] / 60, 2),
            "km_cuota": round(km_cuota, 3) if hay_clases else None,
            "cuota": {"type": "MultiLineString", "coordinates": cuota},
        }


def _km(a: list[float], b: list[float]) -> float:
    (lon1, lat1), (lon2, lat2) = a, b
    p1, p2 = math.radians(lat1), math.radians(lat2)
    h = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(math.radians(lon2 - lon1) / 2) ** 2
    return 2 * 6371.0 * math.asin(math.sqrt(h))


def _tramos_de_cuota(legs: list[dict]) -> tuple[float, list[list[list[float]]], bool]:
    """(km de cuota, tramos de cuota como lineas, si OSRM dio clases). Cada paso
    trae su geometria y sus intersecciones, que son vertices de esa geometria.

    Dos tramos de cuota separados por menos de `HUECO_KM` sin cuota son uno solo (con
    el hueco dentro): OSM suele cortar el `toll=yes` en la plaza misma, y partida en
    dos, una caseta contaria dos veces. Los km de cuota no cuentan el hueco."""
    km = 0.0
    tramos: list[list[list[float]]] = []
    hueco: list[list[float]] = []  # lo recorrido sin cuota desde el ultimo tramo
    hueco_km = 0.0
    hay_clases = False
    for leg in legs:
        for paso in leg.get("steps") or []:
            g = (paso.get("geometry") or {}).get("coordinates") or []
            cortes = []
            j = 0
            for it in paso.get("intersections") or []:
                if "classes" in it:
                    hay_clases = True
                lon, lat = it["location"]
                while j < len(g) - 1 and (abs(g[j][0] - lon) > 1e-6 or abs(g[j][1] - lat) > 1e-6):
                    j += 1
                cortes.append((j, "toll" in it.get("classes", ())))
            cortes.append((len(g) - 1, False))
            for (a, es_cuota), (b, _) in zip(cortes, cortes[1:]):
                if b <= a:
                    continue
                linea = g[a : b + 1]
                largo = sum(_km(p, q) for p, q in zip(linea, linea[1:]))
                if not es_cuota:
                    if tramos:
                        hueco.extend(linea if not hueco else linea[1:])
                        hueco_km += largo
                    continue
                km += largo
                if tramos and hueco_km < HUECO_KM:
                    tramos[-1].extend(hueco[1:] + linea[1:] if hueco else linea[1:])
                else:
                    tramos.append(list(linea))
                hueco, hueco_km = [], 0.0
    return km, tramos, hay_clases
