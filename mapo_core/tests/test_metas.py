"""Metas guiadas (sesión 29m): cada criterio por separado, con sí, no o sin dato."""

import math

import pytest
from fastapi.testclient import TestClient

from mapo_core import accesibilidad as acc
from mapo_core import metas
from mapo_core.db import get_pool
from mapo_core.server import app, get_osrm_client

from test_accesibilidad import OSRMFalso, _estado


def _lugar(clave, d, lat=20.0, lon=-103.0, km2=None, tipo="ageb"):
    return {"clave": clave, "tipo": tipo, "cve_ent": "14", "cve_mun": "120", "d": d, "lat": lat, "lon": lon,
            "km2": km2}


@pytest.mark.parametrize("criterio", [
    {"id": "a", "tipo": "puntaje"},
    {"id": "A", "tipo": "densidad"},
    {"id": "a", "tipo": "censo", "proporcion": "ingreso"},
    {"id": "a", "tipo": "censo", "proporcion": "p_18a24", "valor": 120},
    {"id": "a", "tipo": "censo", "proporcion": "p_18a24", "op": "=="},
    {"id": "a", "tipo": "servicio", "servicio": "transporte_masivo", "modo": "auto", "valor": 10},
    {"id": "a", "tipo": "servicio", "servicio": "primaria_publica", "modo": "pie", "valor": 500},
    {"id": "a", "tipo": "alcance", "modo": "auto", "lat": 40.0, "lon": -103.0, "valor": 10},
    {"id": "a", "tipo": "alcance", "modo": "bici", "lat": 20.0, "lon": -103.0, "valor": 10},
    {"id": "a", "tipo": "riesgo", "peligros": ["acuifero"], "cerca_m": 1000},
    {"id": "a", "tipo": "riesgo", "peligros": ["retc"], "cerca_m": 999},
    {"id": "a", "tipo": "competencia", "giro": "", "radio_m": 1000, "valor": 2},
    {"id": "a", "tipo": "competencia", "giro": "café", "radio_m": 300, "valor": 2},
    {"id": "a", "tipo": "gente", "indicador": "ingreso"},
    {"id": "a", "tipo": "giro", "rubro": "nada"},
    {"id": "a", "tipo": "giro"},
    {"id": "a", "tipo": "giro", "rubro": "floreria", "sector": "salud"},
    {"id": "a", "tipo": "calle", "indicador": "seguridad"},
    {"id": "a", "tipo": "calle", "indicador": "dosel", "valor": 101},
])
def test_validar_rechaza_lo_que_no_esta_en_catalogo(criterio):
    with pytest.raises(metas.ConsultaInvalida):
        metas.validar([criterio])


def test_validar_ids_repetidos_y_tope():
    d = {"id": "a", "tipo": "densidad"}
    with pytest.raises(metas.ConsultaInvalida):
        metas.validar([d, d])
    with pytest.raises(metas.ConsultaInvalida):
        metas.validar([])
    with pytest.raises(metas.ConsultaInvalida):
        metas.validar([{"id": c, "tipo": "densidad"} for c in "abcdefghijklm"])
    assert metas.validar([{"id": "a", "tipo": "alcance", "lat": 20.6, "lon": -103.4, "valor": 30,
                           "punto": "del <b>restaurante</b>"}])[0]["punto"] == "del brestauranteb"


def test_censo_reservado_es_sin_dato_y_el_umbral_de_zona_suma_lugares():
    lugares = [
        _lugar("1", {"P_18A24": "30", "POBTOT": "100"}),
        _lugar("2", {"P_18A24": "10", "POBTOT": "300"}),
        _lugar("3", {"P_18A24": "*", "POBTOT": "50"}),
        _lugar("4", {"POBTOT": "0"}, tipo="localidad"),
    ]
    r = metas.criterio_censo(lugares, {"proporcion": "p_18a24", "op": ">=", "valor": None})
    # 40 de 400: 10 %, no el promedio de 30 % y 3.3 %.
    assert r.umbral == 10.0
    assert r.cumple == [True, False, None, None]
    assert "10.0 % o más" in r.texto and "zona entera" in r.texto
    fijo = metas.criterio_censo(lugares, {"proporcion": "p_18a24", "op": "<", "valor": 5})
    assert fijo.cumple == [False, True, None, None]


def test_censo_complemento_y_zona_sin_dato():
    lugares = [_lugar("1", {"VPH_AUTOM": "20", "TVIVPARHAB": "80"})]
    r = metas.criterio_censo(lugares, {"proporcion": "sin_auto", "op": ">=", "valor": 70})
    assert r.valores == [75.0] and r.cumple == [True]
    vacio = metas.criterio_censo(lugares, {"proporcion": "p_60ymas", "op": ">=", "valor": None})
    assert vacio.cumple == [None] and vacio.aviso


def test_densidad_sin_area_es_sin_dato():
    lugares = [_lugar("1", {"POBTOT": "1000"}, km2=0.5), _lugar("2", {"POBTOT": "1000"}, km2=2.0),
               _lugar("3", {"POBTOT": "40"}, tipo="localidad")]
    r = metas.criterio_densidad(lugares, {"op": ">=", "valor": None})
    assert r.umbral == 800  # 2,000 personas en 2.5 km²
    assert r.cumple == [True, False, None]


def test_contar_cerca_por_radio():
    lugares = [{"lat": 20.0, "lon": -103.0}, {"lat": 20.1, "lon": -103.0}]
    puntos = [{"lat": 20.005, "lon": -103.0}, {"lat": 20.0, "lon": -103.001}]
    # 0.005° de latitud son unos 553 m; 0.001° de longitud, unos 105 m.
    assert metas.contar_cerca(lugares, puntos, 500) == [1, 0]
    assert metas.contar_cerca(lugares, puntos, 1000) == [2, 0]
    assert metas.contar_cerca(lugares, [], 1000) == [0, 0]


class OSRMFijo:
    def __init__(self, minutos):
        self.minutos, self.pedidos = minutos, 0

    async def duraciones_matriz(self, origenes, destinos, **_):
        self.pedidos += len(destinos)
        return None if self.minutos is None else [[self.minutos for _ in destinos]]


def test_gente_vacio_es_la_mediana_de_los_agebs():
    lugares = [_lugar("1", {"POBTOT": "100"}), _lugar("2", {"POBTOT": "300"}), _lugar("3", {"POBTOT": "*"}),
               _lugar("4", {"POBTOT": "5000"}, tipo="localidad")]
    r = metas.criterio_gente(lugares, {"indicador": "pobtot", "op": ">=", "valor": None})
    assert r.umbral == 200 and "la mediana" in r.texto
    assert r.cumple == [False, True, None, True]


@pytest.mark.asyncio
async def test_giro_usa_los_minutos_de_las_zonas_candidatas(monkeypatch):
    async def minutos(pool, osrm, ent, muns, clases):
        assert (ent, muns) == ("14", ["120"]) and clases
        return [], {"1": (3.2, 20, -103), "2": (9.0, 20, -103), "3": (None, 20, -103)}, "carretera_real"

    monkeypatch.setattr(metas.zonas, "minutos_de_agebs", minutos)
    lugares = [_lugar("1", {}), _lugar("2", {}), _lugar("3", {}), _lugar("4", {}, tipo="localidad")]
    [c] = metas.validar([{"id": "a", "tipo": "giro", "rubro": "floreria", "op": ">=", "valor": 5}])
    r = await metas.criterio_giro(None, None, lugares, c)
    assert r.cumple == [False, True, None, None] and "5 o más minutos en auto" in r.texto
    cerca = await metas.criterio_giro(None, None, lugares, c | {"op": "<=", "valor": None})
    assert cerca.umbral == 7 and cerca.cumple[:2] == [True, False]


@pytest.mark.asyncio
async def test_alcance_no_pregunta_lo_que_en_linea_recta_ya_es_lejos():
    lugares = [{"lat": 20.0, "lon": -103.0}, {"lat": 22.0, "lon": -103.0}]
    osrm = OSRMFijo(8.0)
    minutos = await metas.minutos_desde(osrm, 20.0, -103.0, lugares, 30)
    assert osrm.pedidos == 1 and minutos[0] == 8.0 and math.isinf(minutos[1])
    r = await metas.criterio_alcance(OSRMFijo(8.0), lugares, {"modo": "auto", "lat": 20.0, "lon": -103.0,
                                                               "valor": 30, "op": ">", "punto": "del local"})
    # El de lejos no tiene minutos, pero sí queda del lado de "más de 30".
    assert r.valores == [8.0, None] and r.cumple == [False, True]
    recta = await metas.criterio_alcance(None, lugares, {"modo": "recta", "lat": 20.0, "lon": -103.0,
                                                         "valor": 2, "op": "<=", "punto": "del local"})
    assert recta.cumple == [True, False] and "en línea recta del local" in recta.texto
    caido = await metas.criterio_alcance(OSRMFijo(None), lugares, {"modo": "auto", "lat": 20.0, "lon": -103.0,
                                                                   "valor": 30, "op": "<=", "punto": "del local"})
    assert caido.cumple == [None, None] and "OSRM" in caido.aviso


@pytest.mark.asyncio
async def test_evaluar_una_zona_de_punta_a_punta(conn, pool_de_una_conexion):
    await _estado(conn)
    await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": OSRMFalso({(1.0, 5.0): 4.0, (2.0, 5.0): 25.0})},
                            servicios=["primaria_publica"], avisar=lambda _: None)
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    app.dependency_overrides[get_osrm_client] = lambda: OSRMFijo(12.0)
    criterios = [
        {"id": "escuela", "tipo": "servicio", "servicio": "primaria_publica", "modo": "pie", "op": ">", "valor": 15},
        {"id": "densos", "tipo": "densidad", "op": ">=", "valor": 500},
        {"id": "cerca", "tipo": "alcance", "modo": "auto", "lat": 20.0, "lon": -103.0, "op": "<=", "valor": 30,
         "punto": "del local"},
    ]
    try:
        cliente = TestClient(app)
        r = cliente.post("/metas/evaluar", json={"zona": "mun:14120", "criterios": criterios})
        malo = cliente.post("/metas/evaluar", json={"zona": "mun:14120", "criterios": [{"id": "x", "tipo": "nada"}]})
        nada = cliente.post("/metas/evaluar", json={"zona": "mun:14999", "criterios": criterios})
    finally:
        app.dependency_overrides.clear()
    assert malo.status_code == 422
    assert nada.status_code == 404, nada.text
    datos = r.json()
    por_id = {c["id"]: c for c in datos["criterios"]}
    k = {f["properties"]["c"]: f["properties"]["k"] for f in datos["plano"]["features"]}
    # Primaria lejos: el AGEB a 25 min y la ranchería, que desde la sesión 32 sí se calcula
    # (catálogo de la SEP; aquí a 50 min, el valor del OSRM falso).
    assert k["141200001"]["escuela"] is False and k["141200002"]["escuela"] is True
    assert k["141200099"]["escuela"] is True
    assert por_id["escuela"]["si"] == {"lugares": 2, "personas": 1040, "reservados": 0, "grupo": 8}
    assert por_id["escuela"]["grupo_etiqueta"] == "personas de 6 a 11 años"
    assert por_id["escuela"]["cita"]["fuente"] == "sep"
    assert por_id["escuela"]["sin_dato"]["personas"] == 0
    # El AGEB de 0.01° mide unos 1.2 km²: 800 personas por km²; la ranchería no tiene área.
    assert k["141200001"]["densos"] is True and k["141200099"]["densos"] is None
    # Todo el municipio está a más de 30 min en línea recta a 110 km/h: no se le pregunta a OSRM.
    assert por_id["cerca"]["no"]["lugares"] == 3 and por_id["cerca"]["aviso"] is None
    assert datos["total"] == {"lugares": 3, "personas": 2040, "reservados": 0}
    assert "Primaria pública: más de 15 min a pie" == por_id["escuela"]["texto"]
    # Para la tabla de lugares: el encabezado corto, el sentido y cómo se llama cada lugar.
    assert [(c["corto"], c["op"]) for c in datos["criterios"]] == [
        ("Primaria pública", ">"), ("Densidad", ">="), ("Al punto", "<=")]
    assert set(datos["municipios"]) == {"14120"}
    nombres = {f["properties"]["c"]: f["properties"].get("n") for f in datos["plano"]["features"]}
    assert nombres["141200001"] is None and nombres["141200099"]


def test_cada_criterio_tiene_su_encabezado():
    from mapo_core import metas_calle
    assert set(metas._CORTO_CENSO) == set(metas.PROPORCIONES)
    assert set(metas_calle.CORTO) == set(metas_calle._FRASE)


def test_censo_suma_dos_grupos_y_uno_reservado_es_sin_dato():
    lugares = [_lugar("1", {"P_0A2": "30", "P_3A5": "20", "POBTOT": "500"}),
               _lugar("2", {"P_0A2": "*", "P_3A5": "20", "POBTOT": "500"})]
    r = metas.criterio_censo(lugares, {"proporcion": "p_0a5", "op": ">=", "valor": None})
    assert r.valores == [10.0, None] and r.cumple == [True, None] and r.umbral == 10.0


async def _manzana(conn, cvegeo, calle=None, ambiente=None):
    await conn.execute(
        "INSERT INTO manzanas (cvegeo, cve_ent, cve_mun, ageb, pobtot, geom) VALUES (%s, '14', '039', %s, 10,"
        " ST_Multi(ST_MakeEnvelope(-103.3, 20.6, -103.299, 20.601, 4326)))", (cvegeo, cvegeo[:13]))
    if calle:
        await conn.execute("INSERT INTO fuente_frentes_manzana (cvegeo, m_calle, m_alumbrado_calle,"
                           " m_alumbrado_calle_dato) VALUES (%s, %s, %s, %s)", (cvegeo, *calle))
    if ambiente:
        await conn.execute("INSERT INTO fuente_ambiente_manzana (cvegeo, metropoli, lst_c, px_lst, dosel_franja_pct)"
                           " VALUES (%s, 'gdl', %s, 4, %s)", (cvegeo, *ambiente))


@pytest.mark.asyncio
async def test_calle_suma_metros_y_pide_la_mitad_medida(conn):
    a, b, c = "1403900010010", "1403900010025", "1403900010031"
    await _manzana(conn, a + "001", (100, 100, 100), (40.0, 10.0))
    await _manzana(conn, a + "002", (300, 0, 300), (42.0, 2.0))
    await _manzana(conn, b + "001", (200, 160, 200), (46.0, 0.0))
    # Solo se midió un cuarto de sus metros y no tiene calor: no se dice nada.
    await _manzana(conn, c + "001", (400, 100, 100))
    lugares = [_lugar(a, {}), _lugar(b, {}), _lugar(c, {}), _lugar("140390099", {}, tipo="localidad")]

    async def evaluar(indicador, op, valor=None):
        [x] = metas.validar([{"id": "a", "tipo": "calle", "indicador": indicador, "op": op, "valor": valor}])
        return await metas.metas_calle.criterio(conn, lugares, x)

    luz = await evaluar("alumbrado_calle", "<=")
    # 100 de 400 m es 25 %, no el promedio de 100 y 0.
    assert luz.valores == [25.0, 80.0, None, None]
    assert luz.umbral == 51 and luz.cumple == [True, False, None, None]  # 360 de 700 m
    calor = await evaluar("temperatura", ">=", 42)
    assert calor.valores == [41.0, 46.0, None, None] and calor.cumple == [False, True, None, None]
    assert calor.texto == "42.0 °C o más en el suelo, de día"
    nada = await evaluar("banqueta_metros", "<=")
    assert nada.cumple == [None] * 4 and nada.aviso


def test_sin_internet_es_el_complemento_y_sin_drenaje_se_cuenta():
    lugares = [_lugar("1", {"VPH_INTER": "60", "VPH_NODREN": "5", "TVIVPARHAB": "80"}),
               _lugar("2", {"VPH_INTER": "*", "VPH_NODREN": "*", "TVIVPARHAB": "80"})]
    internet = metas.criterio_censo(lugares, {"proporcion": "sin_internet", "op": ">=", "valor": 20})
    assert internet.valores == [25.0, None] and internet.cumple == [True, None]
    drenaje = metas.criterio_censo(lugares, {"proporcion": "sin_drenaje", "op": ">=", "valor": None})
    assert drenaje.valores == [6.25, None]
