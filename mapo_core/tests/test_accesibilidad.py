"""Accesibilidad a servicios: la curva por minuto, el tramo al camino que suma el
cliente de OSRM, y la carga y consulta de un estado contra la base de test con
un OSRM falso."""

import json

import httpx
import numpy as np
import pytest
from fastapi.testclient import TestClient

from mapo_core import accesibilidad as acc
from mapo_core import accesibilidad_destinos as ad
from mapo_core.db import get_pool
from mapo_core.osrm_client import OSRMClient
from mapo_core.server import app
from mapo_core.zonas import minutos_por_calle

PRIMARIA = "Escuelas de educación primaria del sector público"


def test_curva_cuenta_reservados_aparte_y_redondea_hacia_arriba():
    c = acc.curva([(100, 4.2), (50, 5.0), (None, 1.0), (30, None), (20, 500.0)])
    assert c["total"] == 200
    assert c["reservados"] == 1
    assert c["sin_ruta"] == 30
    assert c["dentro"][4] == 0  # 4.2 min cuenta en el minuto 5, no en el 4
    assert c["dentro"][5] == 150
    # Lo que pasa del máximo nunca queda "dentro": total - dentro[120] lo incluye.
    assert c["dentro"][acc.MAX_MINUTOS] == 150
    assert len(c["dentro"]) == acc.MAX_MINUTOS + 1


def test_modo_solo_de_la_lista():
    assert acc.modo_valido("pie") == "pie"
    for m in ("bici", None, "auto; DROP"):
        with pytest.raises(acc.ConsultaInvalida):
            acc.modo_valido(m)


def test_servicios_de_denue_existen_en_el_catalogo():
    from mapo_core import rubros

    clases = rubros.clases()
    for s in acc.SERVICIOS.values():
        if s.fuente == "denue":
            nombres = s.filtro.get("clases") or ad._clases(s.filtro["rubros"])
            assert nombres and all(n in clases for n in nombres), s.clave
    assert PRIMARIA in ad._clases(("primaria",))
    assert "Escuelas de educación primaria del sector privado" not in ad._clases(("primaria",))


def test_cualquier_parada_se_mide_tambien_a_las_frecuentes():
    # Doce paradas junto al lugar (todas del otro lado de una barranca) y la frecuente, más lejos.
    juntas = [{"id": f"p{i}", "lat": 20.0, "lon": -103.0 + i * 1e-4} for i in range(12)]
    frecuente = {"id": "f", "lat": 20.05, "lon": -103.0}
    dest = [*juntas, frecuente]
    lugar = [{"lat": 20.0, "lon": -103.0}]
    _, vecinos = acc.vecinos_en_linea(lugar, dest)
    assert 12 not in vecinos[0]
    # Una frecuente que no está entre las paradas no estorba.
    con = acc.sumar_frecuentes(lugar, dest, [frecuente, {"id": "otra", "lat": 20.0, "lon": -103.0}], vecinos)
    assert con.shape == (1, acc.VECINOS + 1) and 12 in con[0]
    assert acc.sumar_frecuentes(lugar, dest, [], vecinos) is vecinos


@pytest.mark.asyncio
async def test_acercamiento_suma_el_tramo_al_camino_a_paso_de_peaton():
    def handler(request):
        return httpx.Response(200, json={
            "code": "Ok", "durations": [[600.0, None]],
            "sources": [{"distance": 500.0}],
            "destinations": [{"distance": 0.0}, {"distance": 250.0}],
        })

    cliente = OSRMClient(base_url="http://osrm.test", transport=httpx.MockTransport(handler))
    sin = await cliente.duraciones_matriz([(1, 1)], [(2, 2), (3, 3)])
    con = await cliente.duraciones_matriz([(1, 1)], [(2, 2), (3, 3)], acercamiento_kmh=5.0)
    await cliente.aclose()
    assert sin == [[10.0, None]]
    assert con == [[16.0, None]]  # 500 m a 5 km/h son 6 min


class OSRMFalso:
    """Minutos por (lat del origen redondeada, lat del destino); sin entrada, 50."""

    def __init__(self, tabla=None, fallas=0):
        self.tabla = tabla or {}
        self.fallas = fallas
        self.opciones = []

    async def duraciones_matriz(self, origenes, destinos, **opciones):
        self.opciones.append(opciones)
        if self.fallas:
            self.fallas -= 1
            return None
        return [[self.tabla.get((round(o[0], 1), d[0]), 50.0) for d in destinos] for o in origenes]


@pytest.mark.asyncio
async def test_minutos_por_calle_dice_cual_destino_y_reintenta():
    destinos = np.array([(5.0, 0.0), (6.0, 0.0)])
    vecinos = np.array([[0, 1]])
    osrm = OSRMFalso({(1.0, 5.0): 9.0, (1.0, 6.0): 3.0}, fallas=1)
    assert await minutos_por_calle(osrm, [(1.0, 0.0)], destinos, vecinos) is None
    osrm.fallas = 1
    assert await minutos_por_calle(osrm, [(1.0, 0.0)], destinos, vecinos, reintentos=1) == [(3.0, 1)]


def _cuadro(lat, lado=0.01, lon=0.0):
    return json.dumps({"type": "Polygon", "coordinates": [[
        [lon, lat], [lon + lado, lat], [lon + lado, lat + lado], [lon, lat + lado], [lon, lat]]]})


def _franja():
    # Angosta: un municipio de 10° por 10° pasaría el tope de área de una consulta.
    return json.dumps({"type": "Polygon", "coordinates": [[[0, 0], [0.02, 0], [0.02, 10], [0, 10], [0, 0]]]})


async def _estado(conn):
    await conn.execute(
        "INSERT INTO entidades (cve_ent, nombre, geom) VALUES ('14', 'Jalisco',"
        " ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326)))", (_cuadro(0, 10),))
    await conn.execute(
        "INSERT INTO municipios (cvegeo, cve_ent, cve_mun, nombre, geom) VALUES ('14120', '14', '120', 'Zapopan',"
        " ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326)))", (_franja(),))
    for sufijo, lat, ninos in (("0001", 1.0, "300"), ("0002", 2.0, "*")):
        cvegeo = f"14120{sufijo}"
        await conn.execute(
            "INSERT INTO agebs (cvegeo, cve_ent, cve_mun, cve_ageb, ambito, geom) VALUES (%s, '14', '120', %s,"
            " 'URBANA', ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326)))", (cvegeo, sufijo, _cuadro(lat)))
        await conn.execute(
            "INSERT INTO fuente_censo_poblacion (cvegeo, nivel, cve_ent, cve_mun, pobtot, datos_json)"
            " VALUES (%s, 'ageb', '14', '120', 1000, %s)",
            (cvegeo, json.dumps({"POBTOT": "1000", "P_6A11": ninos})))
    # Una ranchería sin AGEB.
    await conn.execute(
        "INSERT INTO localidades (cvegeo, cve_ent, cve_mun, cve_loc, nombre, pobtot, datos, geom)"
        " VALUES ('141200099', '14', '120', '0099', 'Rancho', 40, %s, ST_SetSRID(ST_MakePoint(0.005, 7), 4326))",
        (json.dumps({"POBTOT": 40, "P_6A11": 8}),))
    await conn.execute(
        "INSERT INTO fuente_sep_escuelas (cct, nombre, cve_ent, sostenimiento, tipo, nivel, turnos, geom)"
        " VALUES ('14DPR0001X', 'Primaria Uno', '14', 'público', 'escuela', 'primaria', 1,"
        "         ST_SetSRID(ST_MakePoint(0.005, 5.0), 4326)),"
        "        ('14DPR0002X', 'Primaria Fuera', '14', 'público', 'escuela', 'primaria', 1,"
        "         ST_SetSRID(ST_MakePoint(0.005, 50.0), 4326)),"
        "        ('14PPR0003X', 'Primaria Privada', '14', 'privado', 'escuela', 'primaria', 1,"
        "         ST_SetSRID(ST_MakePoint(0.005, 5.0), 4326))")


@pytest.mark.asyncio
async def test_carga_y_consulta_de_un_municipio(conn, pool_de_una_conexion):
    await _estado(conn)
    osrm = OSRMFalso({(1.0, 5.0): 4.0, (2.0, 5.0): 25.0, (7.0, 5.0): None})
    avisos = []
    resumen = await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": osrm}, servicios=["primaria_publica"],
                                      avisar=avisos.append)

    # Primaria del catálogo de la SEP: también desde la ranchería (sin ruta aquí), solo
    # públicas y sin la que cae fuera del estado.
    uno = "s5.0000,0.0050"
    assert [(r["servicio"], r["modo"], r["origenes"], r["destinos"], r["sin_ruta"]) for r in resumen] == [
        ("primaria_publica", "pie", 3, 1, 1)]
    assert resumen[0]["avisos"] == ["1 con la coordenada fuera de su lugar, descartados: s50.0000,0.0050"]
    assert all(o == {"acercamiento_kmh": acc.ACERCAMIENTO_KMH} for o in osrm.opciones)
    cur = await conn.execute("SELECT clave, minutos, destino FROM accesibilidad_minutos ORDER BY clave")
    assert await cur.fetchall() == [("141200001", 4.0, uno), ("141200002", 25.0, uno), ("141200099", None, None)]
    # Un servicio de todos los lugares sí sale de la ranchería, y sin ruta se queda en null.
    await conn.execute(
        "INSERT INTO fuente_denue_negocios (id, nombre, clase_actividad, lat, lon, cve_ent, cve_mun)"
        " VALUES ('s1', 'Súper', 'Comercio al por menor en supermercados', 5.0, 0.005, '14', '120')")
    await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": osrm}, servicios=["supermercado"],
                            avisar=avisos.append)
    cur = await conn.execute("SELECT clave, minutos FROM accesibilidad_minutos WHERE servicio = 'supermercado'"
                             " ORDER BY clave")
    assert await cur.fetchall() == [("141200001", 4.0), ("141200002", 25.0), ("141200099", None)]

    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        r = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "120", "modo": "pie"})
        malo = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "120", "modo": "bici"})
        nada = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "999"})
    finally:
        app.dependency_overrides.clear()
    assert malo.status_code == 422
    assert nada.status_code == 404
    datos = r.json()
    primaria = next(s for s in datos["servicios"] if s["clave"] == "primaria_publica")
    # 300 niños a 4 min; el AGEB con '*' no cuenta como cero; los 8 de la ranchería, sin ruta.
    assert (primaria["total"], primaria["reservados"], primaria["sin_ruta"]) == (308, 1, 8)
    assert (primaria["sin_calcular"], primaria["sin_calcular_lugares"]) == (0, 0)
    super_ = next(s for s in datos["servicios"] if s["clave"] == "supermercado")
    assert (super_["total"], super_["sin_ruta"], super_["sin_calcular"]) == (2040, 40, 0)
    assert primaria["dentro"][3] == 0 and primaria["dentro"][4] == 300
    assert primaria["destinos_zona"] == 1
    assert "SEP" in primaria["fuente"] and "foot.lua" in primaria["red"]
    # Lo que no se calculó lo dice, no sale en cero.
    assert next(s for s in datos["servicios"] if s["clave"] == "centro_salud")["calculado"] is False
    # En auto no hay estación de transporte masivo.
    assert "transporte_masivo" in [s["clave"] for s in datos["servicios"]]
    props = {f["properties"]["c"]: f["properties"] for f in datos["plano"]["features"]}
    assert props["141200001"]["m"] == {"primaria_publica": 4.0, "supermercado": 4.0}
    assert props["141200099"]["t"] == "localidad"
    assert sorted(f["properties"]["n"] for f in datos["destinos"]["features"]) == [
        "Primaria Uno (14DPR0001X)", "Súper"]


@pytest.mark.asyncio
async def test_si_osrm_no_responde_no_se_guarda_nada_a_medias(conn, pool_de_una_conexion, monkeypatch):
    await _estado(conn)
    monkeypatch.setattr("asyncio.sleep", _sin_espera)
    with pytest.raises(acc.ErrorDeRed):
        await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": OSRMFalso(fallas=10)},
                                servicios=["primaria_publica"], avisar=lambda _: None)
    cur = await conn.execute("SELECT count(*) FROM accesibilidad_minutos")
    assert (await cur.fetchone())[0] == 0


async def _sin_espera(_segundos):
    return None


@pytest.mark.asyncio
async def test_clues_descarta_coordenadas_fuera_de_su_municipio_salvo_por_nombre(conn, pool_de_una_conexion):
    await _estado(conn)
    await conn.execute(
        "INSERT INTO municipios (cvegeo, cve_ent, cve_mun, nombre, geom) VALUES ('14110', '14', '110', 'Unión de Tula',"
        " ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326)))", (_cuadro(0, 1, lon=20),))
    filas = [
        ("JCSSA1", "SSA", "120", "CENTRO DE SALUD UNO", 3.0, 0.01, ""),
        # Clave de Zapopan, coordenada en Unión de Tula y lo dice su nombre: se queda.
        ("JCIMS82", "IMS", "120", "UMF 82 UNION DE TULA", 0.5, 20.5, ""),
        ("JCSSA2", "SSA", "110", "CENTRO DE SALUD LEJOS", 3.0, 0.01, ""),  # dice Unión de Tula, cae en Zapopan
        ("JCSSA3", "SSA", "120", "CARAVANA", 3.0, 0.01, "CARAVANA"),  # unidad móvil
        ("JCSMP1", "SMP", "120", "CONSULTORIO PRIVADO", 3.0, 0.01, ""),
    ]
    for clues, inst, mun, nombre, lat, lon, movil in filas:
        await conn.execute(
            "INSERT INTO fuente_clues (clues, cve_institucion, institucion, cve_ent, cve_mun, cve_loc, tipo, tipologia,"
            " subtipologia, nombre, estatus, nivel, estrato, unidad_movil, publica, lat, lon, geom, corte)"
            " VALUES (%s, %s, '', '14', %s, '0001', 'DE CONSULTA EXTERNA', '', '', %s, 'EN OPERACION', '', '', %s,"
            " true, %s, %s, ST_SetSRID(ST_MakePoint(%s, %s), 4326), '2026-10')",
            (clues, inst, mun, nombre, movil, lat, lon, lon, lat))

    centro, fuente, avisos = await ad.destinos(pool_de_una_conexion, "14", acc.SERVICIOS["centro_salud"])
    imss, _, _ = await ad.destinos(pool_de_una_conexion, "14", acc.SERVICIOS["umf_imss"])

    assert [d["id"] for d in centro] == ["JCSSA1"]
    assert avisos == ["1 con la coordenada fuera de su lugar, descartados: JCSSA2"]
    assert "corte 2026-10" in fuente
    assert [d["id"] for d in imss] == ["JCIMS82"]


@pytest.mark.asyncio
async def test_estaciones_del_pais_solo_las_del_estado_sin_aviso(conn, pool_de_una_conexion, tmp_path):
    await _estado(conn)
    archivo = tmp_path / "transporte_masivo_mx.csv"
    archivo.write_text(
        "red,nombre,lon,lat,origen\n"
        "Mi Tren,Juárez,1.0,1.0,estacion\n"
        "Mi Tren,Juárez,1.0001,1.0,anden\n"  # el mismo nombre: una sola
        "Tuzobús,,2.0,2.0,anden\n"
        "Tuzobús,,2.5,2.0,anden\n"  # sin nombre: cada una la suya
        "STC Metro,Zócalo,-99.13,19.43,gtfs\n",  # de otro estado: ni destino ni aviso
        encoding="utf-8")
    dest, fuente, avisos = await ad.destinos(pool_de_una_conexion, "14", acc.SERVICIOS["transporte_masivo"], archivo)
    assert sorted(d["id"] for d in dest) == ["Mi Tren|Juárez", "Tuzobús|2.0,2.0", "Tuzobús|2.0,2.5"]
    assert avisos == []
    assert fuente.startswith("OpenStreetMap (transporte_masivo_mx.csv,") and fuente.endswith("): Mi Tren, Tuzobús")


async def _paradas(conn):
    """Un GTFS con dos paradas en Zapopan, en el mismo punto (como los feeds que dan
    una por ruta), una frecuente y otra no, y una de un feed de frecuencia de relleno."""
    for feed, util in (("jal-setran", True), ("relleno", False)):
        await conn.execute(
            "INSERT INTO transporte_feeds (feed, titulo, productor, pagina, url, via, sha256, bytes, fecha_ref,"
            " viajes_dia, rutas, paradas, frecuencia_util) VALUES (%s, 't', 'p', 'x', 'x', 'x', 'x', 1, '2026-11-25',"
            " 1, 1, 1, %s)", (feed, util))
    await conn.execute(
        "INSERT INTO transporte_paradas (feed, stop_id, nombre, lat, lon, cve_ent, cve_mun, pasadas_ruta_max,"
        " pasadas, rutas) VALUES"
        " ('jal-setran', 'a', 'Parada', 5.0, 0.005, '14', '120', 12, 12, 1),"
        " ('jal-setran', 'b', 'Parada', 5.00001, 0.00501, '14', '120', 2, 2, 1),"
        " ('jal-setran', 'c', 'Lenta', 6.0, 0.005, '14', '120', 2, 2, 1),"
        " ('relleno', 'd', 'Relleno', 3.0, 0.005, '14', '120', 24, 24, 1)")


@pytest.mark.asyncio
async def test_paradas_del_gtfs_juntan_el_mismo_punto_y_solo_frecuentes_utiles(conn, pool_de_una_conexion):
    await _estado(conn)
    await _paradas(conn)
    todas, fuente, _ = await ad.destinos(pool_de_una_conexion, "14", acc.SERVICIOS["parada_transporte"])
    frecuentes, _, _ = await ad.destinos(pool_de_una_conexion, "14", acc.SERVICIOS["parada_frecuente"])
    # a y b son el mismo punto a ~10 m; la de relleno cuenta como parada, no como frecuente.
    assert sorted(d["nombre"] for d in todas) == ["Lenta", "Parada", "Relleno"]
    assert [d["nombre"] for d in frecuentes] == ["Parada"]
    assert "jal-setran (frecuencias del 2026-11-25)" in fuente
    assert await ad.cobertura(pool_de_una_conexion, "14") == {"120"}


@pytest.mark.asyncio
async def test_sin_gtfs_en_el_municipio_no_se_calcula_y_se_dice(conn, pool_de_una_conexion):
    await _estado(conn)
    avisos = []
    resumen = await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": OSRMFalso({})},
                                      servicios=["parada_transporte"], avisar=avisos.append)
    assert resumen == [] and "ningún municipio del estado tiene paradas" in avisos[0]
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        datos = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "120"}).json()
    finally:
        app.dependency_overrides.clear()
    parada = next(s for s in datos["servicios"] if s["clave"] == "parada_transporte")
    assert (parada["calculado"], parada["sin_cobertura"]) == (False, True)


@pytest.mark.asyncio
async def test_destinos_del_estado_vecino_cerca_de_la_orilla(conn, pool_de_una_conexion):
    """Jalisco es el cuadro de 0 a 10; Nayarit, el de 10 a 20 al oriente. La primaria de
    Nayarit a 0.05° de la orilla entra y es la más cercana; la de 1° adentro, no."""
    await _estado(conn)
    await conn.execute(
        "INSERT INTO entidades (cve_ent, nombre, geom) VALUES ('18', 'Nayarit',"
        " ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326)))", (_cuadro(0, 10, lon=10),))
    await conn.execute(
        "INSERT INTO fuente_sep_escuelas (cct, nombre, cve_ent, sostenimiento, tipo, nivel, turnos, geom)"
        " VALUES ('18DPR0001X', 'Primaria Orilla', '18', 'público', 'escuela', 'primaria', 1,"
        "         ST_SetSRID(ST_MakePoint(10.05, 1.0), 4326)),"
        "        ('18DPR0002X', 'Primaria Adentro', '18', 'público', 'escuela', 'primaria', 1,"
        "         ST_SetSRID(ST_MakePoint(11.0, 1.0), 4326))")
    await conn.execute(
        "INSERT INTO fuente_denue_negocios (id, nombre, clase_actividad, lat, lon, cve_ent, cve_mun)"
        " VALUES ('s1', 'Súper', 'Comercio al por menor en supermercados', 1.0, 9.95, '14', '120')")

    dest, propios, fuente, avisos = await ad.con_vecinos(pool_de_una_conexion, "14",
                                                         acc.SERVICIOS["primaria_publica"])
    assert [d["nombre"] for d in dest] == ["Primaria Uno (14DPR0001X)", "Primaria Orilla (18DPR0001X)"]
    assert propios == 1 and "SEP" in fuente
    assert avisos[-1] == "1 de estados vecinos (18) en la caja del estado con 0.15° de margen"
    # Nayarit no tiene supermercado propio: el de Jalisco no basta para calcularlo.
    assert (await ad.con_vecinos(pool_de_una_conexion, "18", acc.SERVICIOS["supermercado"]))[:2] == ([], 0)

    orilla = "s1.0000,10.0500"
    osrm = OSRMFalso({(1.0, 5.0): 40.0, (1.0, 1.0): 6.0})
    resumen = await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": osrm}, servicios=["primaria_publica"],
                                      avisar=lambda _: None)
    assert (resumen[0]["destinos"], resumen[0]["vecinos"]) == (1, 1)
    cur = await conn.execute("SELECT minutos, destino FROM accesibilidad_minutos WHERE clave = '141200001'")
    assert await cur.fetchone() == (6.0, orilla)
    cur = await conn.execute("SELECT destinos FROM accesibilidad_cargas WHERE cve_ent = '14'")
    assert await cur.fetchone() == (1,)  # "en el estado" cuenta solo los propios

    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        datos = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "120"}).json()
    finally:
        app.dependency_overrides.clear()
    primaria = next(s for s in datos["servicios"] if s["clave"] == "primaria_publica")
    assert "otro estado" in primaria["metodo"]
    nombres = [f["properties"]["n"] for f in datos["destinos"]["features"] if f["properties"]["s"] == "primaria_publica"]
    assert sorted(nombres) == ["Primaria Orilla (18DPR0001X)", "Primaria Uno (14DPR0001X)"]


def test_tp_el_menor_entre_r5_y_a_pie():
    from mapo_core.accesibilidad_tp import combinar

    assert combinar((3.0, "s1"), (4.0, "s2")) == (3.0, "s1")
    # A pie llega antes: cuenta a pie (el mismo modelo de calle que el modo a pie).
    assert combinar((9.0, "s1"), (4.0, "s2")) == (4.0, "s2")
    # r5 no llegó en 120 minutos: a pie, que puede pasar de 120 o no tener ruta.
    assert combinar(None, (130.0, "s2")) == (130.0, "s2")
    assert combinar(None, (None, None)) == (None, None)
    assert combinar((50.0, "s1"), (None, None)) == (50.0, "s1")


@pytest.mark.asyncio
async def test_tp_prepara_solo_donde_hay_gtfs_y_carga_lo_de_r5(conn, pool_de_una_conexion, tmp_path):
    import datetime

    from test_transporte import BASE, _gtfs

    from mapo_core import accesibilidad_tp as tp

    await _estado(conn)
    await _paradas(conn)
    await conn.execute("UPDATE transporte_paradas SET geom = ST_SetSRID(ST_MakePoint(lon, lat), 4326)")
    await conn.execute(
        "INSERT INTO fuente_denue_negocios (id, nombre, clase_actividad, lat, lon, cve_ent, cve_mun)"
        " VALUES ('s1', 'Súper', 'Comercio al por menor en supermercados', 5.0, 0.005, '14', '120')")
    osrm = OSRMFalso({(1.0, 5.0): 4.0, (2.0, 5.0): 25.0, (7.0, 5.0): None})
    await acc.cargar_estado(pool_de_una_conexion, "14", {"pie": osrm}, servicios=["supermercado"],
                            avisar=lambda _: None)

    # El GTFS de prueba de test_transporte, como si ya estuviera bajado.
    gtfs = tmp_path / "crudos"
    gtfs.mkdir()
    _gtfs(gtfs / "jal-setran.zip", BASE)
    carpeta = tmp_path / "14"
    avisos = []
    datos = await tp.preparar(pool_de_una_conexion, "14", carpeta, gtfs=gtfs, hoy=datetime.date(2026, 11, 22),
                              avisar=avisos.append)
    # Solo el feed del catálogo (no el de relleno), en el miércoles que sigue.
    assert list(datos["feeds"]) == ["jal-setran"] and datos["dia"] == "2026-11-25"
    assert (datos["lugares"], datos["destinos"]) == (3, 1)
    assert (carpeta / "gtfs" / "jal-setran.zip").exists()
    assert "sin destinos guardados" in avisos[0]  # salud y escuelas no se calcularon aquí

    # Lo que regresaría r5: el AGEB 1 a 3 minutos, la ranchería a 50; el AGEB 2 no llegó.
    (carpeta / "minutos.csv").write_text(
        "lugar,servicio,minutos,destino\n141200001,supermercado,3,supermercado|s1\n"
        "141200099,supermercado,50,supermercado|s1\n", encoding="utf-8")
    resumen = await tp.cargar(pool_de_una_conexion, "14", carpeta, avisar=lambda _: None)
    assert resumen == [{"servicio": "supermercado", "modo": "tp", "origenes": 3, "en_transporte": 2,
                        "sin_ruta": 0}]
    cur = await conn.execute("SELECT clave, minutos, destino FROM accesibilidad_minutos WHERE modo = 'tp'"
                             " ORDER BY clave")
    assert await cur.fetchall() == [("141200001", 3.0, "s1"), ("141200002", 25.0, "s1"), ("141200099", 50.0, "s1")]
    with pytest.raises(acc.ConsultaInvalida):
        await tp.cargar(pool_de_una_conexion, "09", carpeta)

    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        datos = TestClient(app).get("/accesibilidad/zona", params={"cve_ent": "14", "cve_mun": "120",
                                                                   "modo": "tp"}).json()
    finally:
        app.dependency_overrides.clear()
    super_ = next(s for s in datos["servicios"] if s["clave"] == "supermercado")
    assert super_["calculado"] and "R5" in super_["red"] and "jal-setran del 2026-11-25" in super_["red"]
    assert super_["dentro"][3] == 1000 and super_["dentro"][50] == 2040
    assert "transporte público con R5" in super_["metodo"]
    # Se cita el feed que se usó; el de frecuencia de relleno no entra.
    assert [f["feed"] for f in super_["feeds"]] == ["jal-setran"]
    # A una parada se llega a pie: ni paradas ni estaciones en transporte público.
    assert {s["clave"] for s in datos["servicios"]}.isdisjoint({"parada_transporte", "transporte_masivo"})


@pytest.mark.asyncio
async def test_tp_sin_gtfs_en_el_estado_no_se_prepara(conn, pool_de_una_conexion, tmp_path):
    from mapo_core import accesibilidad_tp as tp

    await _estado(conn)
    with pytest.raises(acc.ConsultaInvalida, match="no tiene municipios con paradas"):
        await tp.preparar(pool_de_una_conexion, "14", tmp_path)
    # Solo un feed de frecuencia de relleno: tampoco, su espera sería inventada.
    await _paradas(conn)
    await conn.execute("DELETE FROM transporte_paradas WHERE feed = 'jal-setran'")
    with pytest.raises(acc.ConsultaInvalida, match="frecuencias de verdad"):
        await tp.preparar(pool_de_una_conexion, "14", tmp_path)
