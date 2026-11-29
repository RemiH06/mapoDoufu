import json

import pytest
from fastapi.testclient import TestClient

from mapo_core import logistica
from mapo_core.db import get_pool
from mapo_core.server import app, get_osrm_client

DEPOSITO = {"lat": 19.4326, "lon": -99.1332}
PUEBLA = {"lat": 19.0414, "lon": -98.2063, "demanda": 5}
TOLUCA = {"lat": 19.2926, "lon": -99.6568, "demanda": 5}
CAMIONETA = {"capacidad": 100, "tipo": "van"}
MATRIZ = {
    "distancias_km": [[0, 130, 65], [130, 0, 195], [65, 195, 0]],
    "duraciones_min": [[0, 90, 50], [90, 0, 140], [50, 140, 0]],
}
LINEA = {"type": "LineString", "coordinates": [[-99.1332, 19.4326], [-98.2063, 19.0414]]}


class _OSRMFalso:
    """Sustituye a OSRMClient en los tests: nunca pega a la red. `ruta` da la misma
    respuesta con o sin cuotas, salvo `libre`; las llamadas quedan en `pedidas`."""

    def __init__(self, resultado=None, ruta=None, libre=None):
        self._resultado = resultado
        self._ruta = ruta
        self._libre = libre
        self.pedidas = []

    async def matriz_carretera(self, coords, excluir_cuotas=False):
        self.pedidas.append(("matriz", excluir_cuotas))
        return self._resultado

    async def ruta(self, coords_en_orden, excluir_cuotas=False):
        self.pedidas.append(("ruta", excluir_cuotas))
        return self._libre if excluir_cuotas and self._libre else self._ruta


def _ruta(km_cuota=0.0, cuota=None, km=260.0):
    return {"geometria": LINEA, "km": km, "minutos": 140.0, "km_cuota": km_cuota,
            "cuota": cuota or {"type": "MultiLineString", "coordinates": []}}


@pytest.fixture
def cliente(pool_de_una_conexion):
    def _con(osrm):
        app.dependency_overrides[get_osrm_client] = lambda: osrm
        app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
        return TestClient(app)

    yield _con
    app.dependency_overrides.clear()


def test_vrp_calcular_cae_a_linea_recta_si_osrm_no_responde(cliente):
    respuesta = cliente(_OSRMFalso(resultado=None)).post(
        "/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA]})

    assert respuesta.status_code == 200
    cuerpo = respuesta.json()
    assert cuerpo["metodo"] == "linea_recta_aproximada"
    assert set(cuerpo["rutas"][0]["orden_paradas"]) == {0, 1, 2}
    assert cuerpo["distancia_total_km"] > 0
    # Sin carretera real no hay geometria ni cuota que pedir: null, no inventada.
    assert cuerpo["rutas"][0]["geometria"] is None
    assert cuerpo["rutas"][0]["km_cuota"] is None
    assert cuerpo["omitidas"] == []


def test_vrp_calcular_con_carretera_real_trae_geometria_y_cuota(cliente):
    osrm = _OSRMFalso(resultado=MATRIZ, ruta=_ruta(km_cuota=0.0))

    cuerpo = cliente(osrm).post(
        "/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA]}).json()

    assert cuerpo["metodo"] == "carretera_real"
    assert cuerpo["rutas"][0]["geometria"] == LINEA
    assert cuerpo["rutas"][0]["km_cuota"] == 0.0
    # Sin cuota no hay ruta libre que comparar.
    assert cuerpo["rutas"][0]["libre"] is None
    assert ("ruta", True) not in osrm.pedidas


def test_vrp_calcular_si_la_ruta_falla_da_null_no_truena(cliente):
    respuesta = cliente(_OSRMFalso(resultado=MATRIZ, ruta=None)).post(
        "/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA]})

    assert respuesta.status_code == 200
    assert respuesta.json()["rutas"][0]["geometria"] is None


def test_vrp_calcular_evitar_cuotas_pide_matriz_y_ruta_sin_cuotas(cliente):
    osrm = _OSRMFalso(resultado=MATRIZ, ruta=_ruta())

    cliente(osrm).post("/vrp/calcular", json={
        "paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA], "evitar_cuotas": True})

    assert ("matriz", True) in osrm.pedidas and ("ruta", True) in osrm.pedidas
    assert ("ruta", False) not in osrm.pedidas


def test_vrp_calcular_con_deposito_invalido_da_400(cliente):
    c = cliente(_OSRMFalso())

    assert c.post("/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA], "vehiculos": [CAMIONETA],
                                         "deposito": 5}).status_code == 400
    assert c.post("/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA],
                                         "vehiculos": [{**CAMIONETA, "deposito": 7}]}).status_code == 400


def test_vrp_calcular_lo_que_no_cabe_sale_con_su_motivo(cliente):
    paradas = [DEPOSITO, PUEBLA, {**TOLUCA, "demanda": 500}, {"lat": 19.3, "lon": -99.2, "demanda": 1, "tipos": ["moto"]}]

    cuerpo = cliente(_OSRMFalso()).post(
        "/vrp/calcular", json={"paradas": paradas, "vehiculos": [CAMIONETA]}).json()

    motivos = {o["parada"]: o["motivo"] for o in cuerpo["omitidas"]}
    assert motivos == {2: logistica.MOTIVO_CARGA, 3: logistica.MOTIVO_NADIE}
    assert 1 in cuerpo["rutas"][0]["orden_paradas"]


def test_vrp_calcular_la_jornada_dice_que_esta_fuera_de_alcance(cliente):
    cuerpo = cliente(_OSRMFalso(resultado=MATRIZ, ruta=_ruta())).post("/vrp/calcular", json={
        "paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA], "jornada_min": 120}).json()

    # Puebla: 90 de ida y 90 de vuelta no caben en 120.
    assert cuerpo["omitidas"] == [{"parada": 1, "motivo": logistica.MOTIVO_JORNADA}]


def test_vrp_calcular_combustible_con_el_precio_dado(cliente):
    cuerpo = cliente(_OSRMFalso()).post("/vrp/calcular", json={
        "paradas": [DEPOSITO, PUEBLA], "precio_litro": {"diesel": 25.0},
        "vehiculos": [{**CAMIONETA, "combustible": "diesel", "rendimiento_km_l": 5}]}).json()

    c = cuerpo["rutas"][0]["combustible"]
    km = cuerpo["rutas"][0]["distancia_km"]
    assert c["litros"] == round(km / 5, 1)
    assert c["costo"] == round(km / 5 * 25.0, 2)
    assert cuerpo["totales"]["combustible"]["costo"] == c["costo"]


def test_vrp_calcular_sin_rendimiento_no_inventa_combustible(cliente):
    cuerpo = cliente(_OSRMFalso()).post(
        "/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA], "vehiculos": [CAMIONETA]}).json()

    assert cuerpo["rutas"][0]["combustible"] is None
    assert cuerpo["totales"]["combustible"]["rutas_sin_costo"] == 1


@pytest.mark.asyncio
async def test_vrp_calcular_combustible_con_la_cre_del_estado_del_deposito(conn, cliente):
    await conn.execute("INSERT INTO entidades (cve_ent, nombre, geom) VALUES ('09', 'Ciudad de México',"
                       " ST_Multi(ST_MakeEnvelope(-99.4, 19.0, -98.9, 19.6, 4326))) ON CONFLICT DO NOTHING")
    await conn.execute("DELETE FROM fuente_combustible_precios")
    await conn.execute("""INSERT INTO fuente_combustible_precios VALUES
        ('09', 'regular', 24.5, 24.0, 25.0, 300, '2026-11-26'), ('00', 'regular', 23.9, 23.5, 24.5, 12000, '2026-11-26')""")

    cuerpo = cliente(_OSRMFalso()).post("/vrp/calcular", json={
        "paradas": [DEPOSITO, PUEBLA], "vehiculos": [{**CAMIONETA, "rendimiento_km_l": 10}]}).json()

    c = cuerpo["rutas"][0]["combustible"]
    assert c["lugar"] == "Ciudad de México" and c["precio"] == 24.5
    assert c["costo_min"] < c["costo"] < c["costo_max"]


@pytest.mark.asyncio
async def test_vrp_calcular_cuenta_las_casetas_y_pide_la_ruta_libre(conn, cliente):
    await conn.execute("DELETE FROM fuente_casetas_osm")
    await conn.execute("DELETE FROM fuente_casetas_tarifas")
    await conn.execute("""INSERT INTO fuente_casetas_tarifas (plaza_clave, plaza_nombre, tramo, tarifas, vigente_desde)
        VALUES ('5', 'PALMILLAS', 'A - B', '{"automovil": 89.0}', '2026-04-13'),
               ('5', 'PALMILLAS', 'A - C', '{"automovil": 120.0}', '2026-04-13')""")
    # Una sobre la ruta y otra a ~80 m (la de una rampa).
    await conn.execute("""INSERT INTO fuente_casetas_osm (osm_id, nombre, tipo, plaza_clave, empate, fecha, geom) VALUES
        ('n1', 'Caseta de Cobro Nro 5 PALMILLAS', 'caseta', '5', 'número y nombre', '2026-11-20',
         ST_SetSRID(ST_MakePoint(-99.0, 19.3), 4326)),
        ('n2', 'Caseta de Cobro RAMPA', 'caseta', NULL, NULL, '2026-11-20',
         ST_SetSRID(ST_MakePoint(-98.99924, 19.35), 4326))""")
    cuota = {"type": "MultiLineString", "coordinates": [[[-99.0, 19.2], [-99.0, 19.4]]]}
    libre = {**_ruta(km=300.0), "minutos": 200.0}
    osrm = _OSRMFalso(resultado=MATRIZ, ruta=_ruta(km_cuota=22.2, cuota=cuota), libre=libre)

    cuerpo = cliente(osrm).post(
        "/vrp/calcular", json={"paradas": [DEPOSITO, PUEBLA, TOLUCA], "vehiculos": [CAMIONETA]}).json()

    cas = cuerpo["rutas"][0]["casetas"]
    assert [(c["plaza"], c["cruza"]) for c in cas["casetas"]] == [("5", True), (None, False)]
    assert (cas["min"], cas["max"], cas["sin_tarifa"], cas["cerca"]) == (89.0, 120.0, 0, 1)
    assert cuerpo["rutas"][0]["libre"] == {"km": 300.0, "minutos_manejo": 200.0, "minutos_manejo_cuota": 140.0}
    assert cuerpo["totales"]["casetas"]["cruzadas"] == 1


@pytest.mark.asyncio
async def test_vrp_zona_sortea_entregas_en_las_viviendas_y_da_rangos(conn, cliente):
    await conn.execute("INSERT INTO entidades (cve_ent, nombre, geom) VALUES ('14', 'Jalisco',"
                       " ST_Multi(ST_MakeEnvelope(-104, 20, -103, 21, 4326))) ON CONFLICT DO NOTHING")
    await conn.execute("INSERT INTO municipios (cvegeo, cve_ent, cve_mun, nombre, geom) VALUES"
                       " ('14039', '14', '039', 'Guadalajara', ST_Multi(ST_MakeEnvelope(-103.5, 20.5, -103.2, 20.8, 4326)))"
                       " ON CONFLICT DO NOTHING")
    for i, viviendas in enumerate([100, 0, 300]):
        x = -103.45 + i * 0.05
        clave = f"14039000100{i}A"
        await conn.execute("INSERT INTO agebs (cvegeo, cve_ent, cve_mun, cve_ageb, geom) VALUES"
                           " (%s, '14', '039', %s, ST_Multi(ST_MakeEnvelope(%s, 20.6, %s, 20.65, 4326)))",
                           (clave, clave[-4:], x, x + 0.04))
        await conn.execute("INSERT INTO fuente_censo_poblacion (cvegeo, nivel, cve_ent, cve_mun, tvivhab, datos_json)"
                           " VALUES (%s, 'ageb', '14', '039', %s, '{}')", (clave, viviendas))

    cuerpo = cliente(_OSRMFalso()).post("/vrp/zona", json={
        "zona": "mun:14039", "deposito_lat": 20.7, "deposito_lon": -103.4, "entregas": 12,
        "vehiculo": {"capacidad": 5, "tipo": "van"}, "max_vehiculos": 5, "jornada_min": 480, "sorteos": 2}).json()

    assert cuerpo["universo"] == 400
    assert [s["entregas"] for s in cuerpo["sorteos"]] == [12, 12]
    # 12 entregas en vehículos de 5: tres, ni uno más (se minimizan los vehículos).
    assert cuerpo["resumen"]["vehiculos"] == [3, 3]
    # Ninguna entrega cae en la AGEB sin viviendas (x de -103.40 a -103.36).
    for s in cuerpo["sorteos"]:
        assert not any(-103.40 <= lon <= -103.36 for lon, _ in s["puntos"])
    assert cuerpo["sorteos"][0]["rutas"] is not None and cuerpo["sorteos"][1]["rutas"] is None


def test_vrp_zona_con_negocios_pide_rubro(cliente):
    respuesta = cliente(_OSRMFalso()).post("/vrp/zona", json={
        "zona": "cir:-103.35,20.67,2500", "deposito_lat": 20.7, "deposito_lon": -103.4, "entregas": 10,
        "fuente": "negocios", "vehiculo": CAMIONETA})

    assert respuesta.status_code in (404, 422)


def test_vrp_casetas_y_combustible_validan_lo_que_llega(cliente):
    c = cliente(_OSRMFalso())
    base = {"paradas": [DEPOSITO, PUEBLA]}

    assert c.post("/vrp/calcular", json={**base, "vehiculos": [{**CAMIONETA, "clase": "tanque"}]}).status_code == 422
    assert c.post("/vrp/calcular", json={**base, "vehiculos": [{**CAMIONETA, "combustible": "gas"}]}).status_code == 422
    assert c.post("/vrp/calcular", json={**base, "vehiculos": []}).status_code == 422
    assert json.loads(c.post("/vrp/calcular", json={**base, "vehiculos": [CAMIONETA],
                                                     "jornada_min": 0}).text)["detail"]
