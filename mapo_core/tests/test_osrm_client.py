import httpx
import pytest

from mapo_core.osrm_client import OSRMClient

CDMX = (19.4326, -99.1332)
PUEBLA = (19.0414, -98.2063)


def _cliente_con_respuesta(capturar: dict, cuerpo, status_code: int = 200) -> OSRMClient:
    def handler(request: httpx.Request) -> httpx.Response:
        capturar["path"] = request.url.path
        capturar["query"] = str(request.url.params)
        return httpx.Response(status_code, json=cuerpo)

    transport = httpx.MockTransport(handler)
    return OSRMClient(base_url="http://osrm.test", transport=transport)


@pytest.mark.asyncio
async def test_matriz_carretera_manda_coordenadas_en_orden_lon_lat():
    capturado = {}
    cuerpo = {"code": "Ok", "distances": [[0, 130000], [130000, 0]], "durations": [[0, 5400], [5400, 0]]}
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    await cliente.matriz_carretera([CDMX, PUEBLA])

    assert capturado["path"] == "/table/v1/driving/-99.1332,19.4326;-98.2063,19.0414"
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_convierte_metros_a_km_y_segundos_a_minutos():
    capturado = {}
    cuerpo = {"code": "Ok", "distances": [[0, 130000], [130000, 0]], "durations": [[0, 5400], [5400, 0]]}
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    resultado = await cliente.matriz_carretera([CDMX, PUEBLA])

    assert resultado["distancias_km"] == [[0, 130.0], [130.0, 0]]
    assert resultado["duraciones_min"] == [[0, 90.0], [90.0, 0]]
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_con_un_solo_punto_no_pega_a_la_red():
    llamadas = []

    def handler(request: httpx.Request) -> httpx.Response:
        llamadas.append(request)
        return httpx.Response(200, json={})

    cliente = OSRMClient(base_url="http://osrm.test", transport=httpx.MockTransport(handler))

    resultado = await cliente.matriz_carretera([CDMX])

    assert resultado == {"distancias_km": [[0.0]], "duraciones_min": [[0.0]]}
    assert llamadas == []
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_regresa_none_si_osrm_no_dice_ok():
    capturado = {}
    cliente = _cliente_con_respuesta(capturado, {"code": "NoRoute"})

    resultado = await cliente.matriz_carretera([CDMX, PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_regresa_none_si_algun_tramo_no_es_alcanzable():
    capturado = {}
    # Un tramo no alcanzable (isla, sin via mapeada): OSRM regresa null ahi.
    cuerpo = {
        "code": "Ok",
        "distances": [[0, None], [None, 0]],
        "durations": [[0, 100], [100, 0]],
    }
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    resultado = await cliente.matriz_carretera([CDMX, PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_regresa_none_si_el_servicio_no_responde():
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("no conecta", request=request)

    cliente = OSRMClient(base_url="http://osrm.test", transport=httpx.MockTransport(handler))

    resultado = await cliente.matriz_carretera([CDMX, PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_regresa_none_si_osrm_responde_con_error_http():
    capturado = {}
    cliente = _cliente_con_respuesta(capturado, {"detail": "error"}, status_code=500)

    resultado = await cliente.matriz_carretera([CDMX, PUEBLA])

    assert resultado is None
    await cliente.aclose()


def _paso(coords, intersecciones):
    """Un paso de OSRM: su geometría y, por cada intersección, (índice del vértice,
    clases del camino que sale de ella)."""
    return {
        "geometry": {"type": "LineString", "coordinates": coords},
        "intersections": [{"location": coords[i], "classes": c} if c is not None else {"location": coords[i]}
                          for i, c in intersecciones],
    }


def _ruta(pasos, distancia=10_000, duracion=600):
    return {"code": "Ok", "routes": [{
        "geometry": {"type": "LineString", "coordinates": [p for paso in pasos for p in paso["geometry"]["coordinates"]]},
        "distance": distancia, "duration": duracion, "legs": [{"steps": pasos}],
    }]}


@pytest.mark.asyncio
async def test_ruta_mide_los_km_de_cuota_entre_intersecciones():
    # 0.01° de latitud son 1.11 km: el paso tiene 3 tramos y solo el de en medio es de cuota.
    coords = [[-103.0, 20.00], [-103.0, 20.01], [-103.0, 20.02], [-103.0, 20.03]]
    capturado = {}
    cliente = _cliente_con_respuesta(capturado, _ruta([_paso(coords, [(0, []), (1, ["toll", "motorway"]), (2, [])])]))

    resultado = await cliente.ruta([CDMX, PUEBLA])

    assert capturado["path"] == "/route/v1/driving/-99.1332,19.4326;-98.2063,19.0414"
    assert "steps=true" in capturado["query"]
    assert resultado["km"] == 10.0 and resultado["minutos"] == 10.0
    assert resultado["km_cuota"] == pytest.approx(1.112, abs=0.01)
    assert resultado["cuota"]["coordinates"] == [[[-103.0, 20.01], [-103.0, 20.02]]]
    await cliente.aclose()


@pytest.mark.asyncio
async def test_ruta_junta_los_tramos_de_cuota_separados_por_un_hueco_corto():
    # OSM corta el toll=yes en la plaza: 100 m sin cuota no parten la caseta en dos.
    coords = [[-103.0, 20.000], [-103.0, 20.010], [-103.0, 20.011], [-103.0, 20.021], [-103.0, 20.2], [-103.0, 20.21]]
    pasos = [_paso(coords, [(0, ["toll"]), (1, []), (2, ["toll"]), (3, []), (4, ["toll"])])]
    cliente = _cliente_con_respuesta({}, _ruta(pasos))

    resultado = await cliente.ruta([CDMX, PUEBLA])

    tramos = resultado["cuota"]["coordinates"]
    assert len(tramos) == 2  # los dos primeros juntos; el tercero, 20 km después, aparte
    assert tramos[0] == coords[:4]
    # El hueco no cuenta como cuota: 3 tramos de ~1.1 km.
    assert resultado["km_cuota"] == pytest.approx(3.34, abs=0.02)
    await cliente.aclose()


@pytest.mark.asyncio
async def test_ruta_sin_clases_da_km_cuota_none_no_cero():
    # El demo público de OSRM no manda clases: no se sabe, no es cero.
    coords = [[-103.0, 20.0], [-103.0, 20.01]]
    cliente = _cliente_con_respuesta({}, _ruta([_paso(coords, [(0, None)])]))

    resultado = await cliente.ruta([CDMX, PUEBLA])

    assert resultado["km_cuota"] is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_ruta_sin_cuotas_manda_exclude_toll():
    capturado = {}
    coords = [[-103.0, 20.0], [-103.0, 20.01]]
    cliente = _cliente_con_respuesta(capturado, _ruta([_paso(coords, [(0, [])])]))

    await cliente.ruta([CDMX, PUEBLA], excluir_cuotas=True)

    assert "exclude=toll" in capturado["query"]
    await cliente.aclose()


@pytest.mark.asyncio
async def test_ruta_regresa_none_con_un_solo_punto():
    cliente = OSRMClient(base_url="http://osrm.test")

    resultado = await cliente.ruta([CDMX])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_ruta_regresa_none_si_no_hay_rutas():
    capturado = {}
    cliente = _cliente_con_respuesta(capturado, {"code": "Ok", "routes": []})

    resultado = await cliente.ruta([CDMX, PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_matriz_carretera_con_muchos_puntos_pide_por_bloques_de_filas():
    # 150 puntos: 66 filas por llamada (10,000 celdas), así que 3 llamadas.
    llamadas = []

    def handler(request: httpx.Request) -> httpx.Response:
        fuentes = request.url.params["sources"].split(";")
        llamadas.append(fuentes)
        return httpx.Response(200, json={"code": "Ok", "distances": [[1000.0] * 150 for _ in fuentes],
                                         "durations": [[60.0] * 150 for _ in fuentes]})

    cliente = OSRMClient(base_url="http://osrm.test", transport=httpx.MockTransport(handler))
    puntos = [(19.0 + i / 1000, -99.0) for i in range(150)]

    resultado = await cliente.matriz_carretera(puntos)

    assert [len(f) for f in llamadas] == [66, 66, 18]
    assert llamadas[1][0] == "66"
    assert len(resultado["distancias_km"]) == 150 and resultado["duraciones_min"][149][0] == 1.0
    await cliente.aclose()


@pytest.mark.asyncio
async def test_duraciones_desde_manda_sources_0_y_regresa_solo_los_destinos():
    capturado = {}
    # 1 fila (source=0), 3 columnas: origen (siempre 0) + 2 destinos
    cuerpo = {"code": "Ok", "durations": [[0, 600, 1200]]}
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    resultado = await cliente.duraciones_desde(CDMX, [PUEBLA, PUEBLA])

    assert "sources=0" in capturado["query"]
    assert resultado == [10.0, 20.0]
    await cliente.aclose()


@pytest.mark.asyncio
async def test_duraciones_desde_regresa_none_si_algun_destino_no_es_alcanzable():
    capturado = {}
    cuerpo = {"code": "Ok", "durations": [[0, None]]}
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    resultado = await cliente.duraciones_desde(CDMX, [PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_duraciones_desde_regresa_none_si_el_servicio_no_responde():
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("no conecta", request=request)

    cliente = OSRMClient(base_url="http://osrm.test", transport=httpx.MockTransport(handler))

    resultado = await cliente.duraciones_desde(CDMX, [PUEBLA])

    assert resultado is None
    await cliente.aclose()


@pytest.mark.asyncio
async def test_duraciones_matriz_separa_origenes_de_destinos_y_conserva_los_tramos_sin_ruta():
    capturado = {}
    cuerpo = {"code": "Ok", "durations": [[60, None], [120, 180]]}
    cliente = _cliente_con_respuesta(capturado, cuerpo)

    resultado = await cliente.duraciones_matriz([CDMX, PUEBLA], [PUEBLA, CDMX])

    assert "sources=0%3B1" in capturado["query"] or "sources=0;1" in capturado["query"]
    assert "destinations=2%3B3" in capturado["query"] or "destinations=2;3" in capturado["query"]
    assert resultado == [[1.0, None], [2.0, 3.0]]
    await cliente.aclose()

