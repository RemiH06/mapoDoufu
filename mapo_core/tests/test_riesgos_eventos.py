"""Lo que ha pasado cerca de una zona (riesgos_eventos.py y riesgos_geologia.py), contra
la base de test con registros puestos a mano alrededor de un círculo en (-105, 20)."""

import json

import pytest

from mapo_core import riesgos_eventos as ev
from mapo_core import riesgos_geologia as geo
from mapo_core.riesgos_base import ZonaInvalida, alrededor_valido, preparar

CENTRO = (-105.0, 20.0)
SIN_GENTE = {"todas": [], "municipios": []}


async def _zona(conn, cerca_m=1000):
    return await preparar(conn, {"tipo": "circulo", "lon": CENTRO[0], "lat": CENTRO[1], "radio_m": 1000}, cerca_m)


async def _punto_ciclon(conn, ciclon, hora, lon, lat, estado="HU", categoria=None, registro=None):
    await conn.execute(
        "INSERT INTO fuente_ciclones_puntos (ciclon, nombre, cuenca, fecha_hora, registro, estado, viento_kt, categoria,"
        " geom) VALUES (%s, %s, 'pacifico', %s, %s, %s, 90, %s, ST_SetSRID(ST_MakePoint(%s, %s), 4326))",
        (ciclon, ciclon[:4].upper(), f"2020-10-01 {hora:02d}:00+00", registro, estado, categoria, lon, lat))


async def _fenomeno(conn, capa, lon, lat, magnitud=None, anio=None, tipo=None, clase=None, atributos=None, wkt=None):
    await conn.execute(
        "INSERT INTO fuente_fenomenos_geologicos (capa, tipo, clase, magnitud, anio, atributos, geom)"
        " VALUES (%s, %s, %s, %s, %s, %s, coalesce(ST_GeomFromText(%s, 4326), ST_SetSRID(ST_MakePoint(%s, %s), 4326)))",
        (capa, tipo, clase, magnitud, anio, json.dumps(atributos or {}), wkt, lon, lat))


def test_alrededor_solo_de_la_lista():
    assert alrededor_valido("100") == 100
    for v in ("75", "x", None):
        with pytest.raises(ZonaInvalida):
            alrededor_valido(v)


def test_fechas_de_inegi_y_fuerza_del_ciclon():
    assert geo.fecha_inegi("29/05/1998") == "1998-05-29"
    assert geo.fecha_inegi("9/1944") == "1944-09"
    assert ev.fuerza(4, ["HU"]) == "huracán categoría 4"
    assert ev.fuerza(0, ["TD", "TS", None]) == "tormenta tropical"


async def test_un_ciclon_cuenta_por_su_tramo_aunque_sus_puntos_queden_lejos(conn):
    # Dos puntos a ~108 km del centro; la recta entre ellos pasa a ~29 km del borde.
    await _punto_ciclon(conn, "EP991020", 0, -106.0, 20.27, categoria=3)
    await _punto_ciclon(conn, "EP991020", 6, -104.0, 20.27, categoria=2)
    # Otro toca tierra a 21 km: es un solo punto.
    await _punto_ciclon(conn, "EP981020", 0, -105.0, 20.2, estado="TS", registro="L")
    zona = await _zona(conn)
    filas = {f["ciclon"]: f for f in await ev.filas_ciclones(conn, zona, 50)}
    assert set(filas) == {"EP991020", "EP981020"}
    assert filas["EP991020"]["fuerza"] == "huracán categoría 3" and 25 < filas["EP991020"]["km"] < 33
    assert filas["EP981020"]["toque"] == "2020-10-01" and filas["EP981020"]["fuerza"] == "tormenta tropical"
    assert [f["ciclon"] for f in await ev.filas_ciclones(conn, zona, 25)] == ["EP981020"]
    bloque = await ev.ciclones(conn, zona, 50)
    assert bloque["hechos"][0].startswith("2 ciclones tropicales pasaron a menos de 50 km")
    assert "1 como huracán (1 de categoría 3 o más)" in bloque["hechos"][0]
    assert {f["properties"]["tipo"] for f in bloque["capa"]["features"]} == {"trayectoria", "toque"}


async def test_sismos_de_los_dos_catalogos_sin_sumarse(conn):
    await _fenomeno(conn, "sismo_usgs", -105.0, 20.09, 6.5, 2020, atributos={"time": "2020-01-01T03:00:00Z"})
    await _fenomeno(conn, "sismo", -105.0, 20.09, 6.4, 2020, atributos={"REGISTRO": "01/01/2020"})
    await _fenomeno(conn, "sismo", -105.0, 20.1, None, 2017)
    await _fenomeno(conn, "sismo_usgs", -105.0, 20.8, 7.2, 1932, atributos={"time": "1932-06-03T10:00:00Z"})
    bloque = await geo.sismos(conn, await _zona(conn), 50)
    texto = " ".join(bloque["hechos"])
    assert "USGS (catálogo, magnitud 2.5 o más): 1 sismo a menos de 50 km" in texto
    assert "magnitud 6.5 el 2020-01-01" in texto and "magnitud 6.4 el 2020-01-01" in texto
    assert "sin magnitud, 1" in texto and "no se suman" in texto
    assert "7.2" not in texto
    assert bloque["medida"] is None and bloque["alrededor_km"] == 50
    assert [f["properties"]["catalogo"] for f in bloque["capa"]["features"]] == ["USGS"]


async def test_volcan_activo_mas_cercano_aunque_quede_fuera_del_alrededor(conn):
    await _fenomeno(conn, "volcan", -105.0, 20.15, tipo="Cono de ceniza", clase="Inactivo")
    await _fenomeno(conn, "volcan", -105.0, 22.8, tipo="Estratovolcán", clase="Activo", atributos={"NOMBRE": "Lejano"})
    bloque = await geo.volcanes(conn, await _zona(conn), 50)
    assert bloque["hechos"][0].startswith("El activo o durmiente más cercano: Lejano (estratovolcán, activo), a 3")
    assert "1 aparato volcánico (cono de ceniza 1)" in bloque["hechos"][1]
    assert bloque["capa"]["total"] == 2


async def test_la_gente_cerca_de_una_grieta_se_mide_contra_la_linea(conn):
    # Grieta de ~4 km a 1.3 km al norte del centro (300 m del borde del círculo). Una
    # AGEB a 300 m de su mitad y a 2 km de sus puntas sí queda cerca.
    await _fenomeno(conn, "subsidencia_linea", 0, 0, tipo="Extracción de fluidos", clase="Alto",
                    wkt="LINESTRING(-105.019 20.0117, -104.981 20.0117)")
    gente = {"todas": [{"mun": "14039", "tipo": "ageb", "d": {"POBTOT": 100}, "lon": -105.0, "lat": 20.0144}],
             "municipios": []}
    bloque = await geo.subsidencia(conn, await _zona(conn, 500), 500, gente)
    assert bloque["poblacion_cerca"]["grupos"]["POBTOT"]["valor"] == 100
    assert "1 grieta dentro de la zona" not in bloque["hechos"][0]
    assert "extracción de fluidos 1" in bloque["hechos"][0]
    assert bloque["capa"]["features"][0]["geometry"]["type"] == "LineString"


async def test_declaratorias_con_su_empate_y_lo_que_no_empato(conn):
    await conn.execute(
        "INSERT INTO fuente_declaratorias (id, tipo, cve_ent, anio, fenomeno, evento, dof) VALUES"
        " ('emergencia-990', 'emergencia', '14', 2019, 'Hidrometeorológico', 'Huracán Narda', 'https://dof.gob.mx/x'),"
        " ('desastre-990', 'desastre', '14', 2021, 'incendio Forestal', 'Incendio', NULL)")
    await conn.execute(
        "INSERT INTO fuente_declaratorias_municipios (id, cve_ent, cve_mun, nombre, empate) VALUES"
        " ('emergencia-990', '14', '067', 'Puerta Vallarta', 'aproximado'),"
        " ('emergencia-990', '14', '020', 'Cabo Corrientes', 'exacto'),"
        " ('desastre-990', '14', '020', 'Cabo Corrientes', 'exacto'),"
        " ('desastre-990', '14', NULL, 'Ilegible', NULL)")
    nombres = {("14", "067"): "Puerto Vallarta", ("14", "020"): "Cabo Corrientes"}
    bloque = await ev.declaratorias(conn, [("14", "020"), ("14", "067")], nombres)
    medida = bloque["medida"]
    assert medida["tipo"] == "conteo" and medida["zona"]["cuenta"] == 2
    assert medida["municipios"]["14067"]["detalle"] == "1 emergencia y 0 desastres"
    assert medida["municipios"]["14020"]["cuenta"] == 2
    texto = " ".join(bloque["hechos"])
    assert "incendio forestal 1" in texto and "«Ilegible» (2021)" in texto
    narda = next(r for r in bloque["lista"] if "Narda" in r["texto"])
    assert "Empate aproximado de «Puerta Vallarta»" in narda["texto"] and narda["url"] == "https://dof.gob.mx/x"
