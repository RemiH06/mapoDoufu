"""Inventario de /datos (sesión 39): cobertura por fuente, estado y municipio."""

import pytest
from fastapi.testclient import TestClient

from mapo_core import actualizacion, inventario, predial
from mapo_core.db import get_pool
from mapo_core.server import app


@pytest.fixture
def cliente(pool_de_una_conexion):
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    yield TestClient(app)
    app.dependency_overrides.clear()


async def _marco(conn):
    """Estado 99 con tres municipios; el 001 con cuatro AGEB, el 002 con dos."""
    await conn.execute("INSERT INTO entidades (cve_ent, nombre) VALUES ('99', 'Prueba')")
    for mun, nombre in [("001", "Uno"), ("002", "Dos"), ("003", "Tres")]:
        await conn.execute("INSERT INTO municipios (cvegeo, cve_ent, cve_mun, nombre) VALUES (%s, '99', %s, %s)",
                           ("99" + mun, mun, nombre))
    for mun, ageb in [("001", "0010"), ("001", "0020"), ("001", "0030"), ("001", "0040"), ("002", "0010"),
                      ("002", "0020")]:
        await conn.execute("INSERT INTO agebs (cvegeo, cve_ent, cve_mun, cve_ageb) VALUES (%s, '99', %s, %s)",
                           (f"99{mun}0001{ageb}", mun, ageb))


async def _fuentes(conn):
    # Censo: tres de cuatro AGEB en Uno, una de dos en Dos, y una clave que no está en el marco.
    for cvegeo in ["9900100010010", "9900100010020", "9900100010030", "9900200010010", "9900900010010"]:
        await conn.execute(
            """INSERT INTO fuente_censo_poblacion (cvegeo, nivel, cve_ent, cve_mun, datos_json, actualizado)
               VALUES (%s, 'ageb', '99', %s, '{}', '2026-12-04 12:00+00')""", (cvegeo, cvegeo[2:5]))
    await conn.execute(
        """INSERT INTO fuente_enoe_tasa_desocupacion (cve_ent, anio, trimestre, pea_ponderada, ocupada_ponderada,
             desocupada_ponderada, tasa_desocupacion) VALUES ('99', 2026, '2', 1, 1, 0, 0)""")
    # CLUES: dos en Uno y una con municipio que no existe (cuenta para el estado, no para un municipio).
    for clues, mun in [("A", "001"), ("B", "001"), ("C", "999")]:
        await conn.execute(
            """INSERT INTO fuente_clues (clues, cve_institucion, institucion, cve_ent, cve_mun, cve_loc, tipo,
                 tipologia, subtipologia, nombre, estatus, nivel, estrato, unidad_movil, publica, corte)
               VALUES (%s, 'X', 'X', '99', %s, '0001', 't', 't', 't', 'n', 'EN OPERACION', '1', 'U', '', true,
                       '2026-10')""", (clues, mun))
    await conn.execute("INSERT INTO fuente_anp (id, nombre) VALUES ('anp-prueba', 'Prueba')")
    # Los CP solo traen el estado.
    await conn.execute("""INSERT INTO codigos_postales (cp, cve_ent, geom)
                          VALUES ('99999', '99', ST_Multi(ST_MakeEnvelope(0, 0, 1, 1, 4326)))""")


@pytest.mark.asyncio
async def test_recalcula_cada_nivel(conn, pool_de_una_conexion, monkeypatch):
    await _marco(conn)
    await _fuentes(conn)
    monkeypatch.setattr(predial, "tablas", lambda: {"99002": {}})
    filas = await inventario.recalcular(pool_de_una_conexion)
    # Corre la consulta de todo el catálogo, no solo las que tienen datos aquí.
    assert set(filas) == set(inventario.POR_CLAVE)

    cursor = await conn.execute(
        """SELECT fuente, cve_mun, con_dato, total, cargada::text FROM datos_cobertura
           WHERE cve_ent = '99' ORDER BY fuente, cve_mun""")
    tabla = {(f, m): (c, t, d) for f, m, c, t, d in await cursor.fetchall()}
    assert tabla[("censo_ageb", "001")] == (3, 4, "2026-12-04")
    assert tabla[("censo_ageb", "002")] == (1, 2, "2026-12-04")
    assert ("censo_ageb", "003") not in tabla
    # El estado: 4 de las 6 AGEB del marco (la clave suelta no cuenta).
    assert tabla[("censo_ageb", "")] == (4, 6, "2026-12-04")
    assert tabla[("enoe", "")][:2] == (1, 1)
    assert ("enoe", "001") not in tabla
    assert tabla[("clues", "001")][:2] == (2, None)
    assert tabla[("clues", "")][:2] == (3, None)
    assert tabla[("predial", "002")][:2] == (1, 1)
    assert tabla[("predial", "")][:2] == (1, 3)

    cursor = await conn.execute("SELECT con_dato FROM datos_cobertura WHERE fuente = 'anp' AND cve_ent = ''")
    assert (await cursor.fetchone()) == (1,)


@pytest.mark.asyncio
async def test_ficha_y_plano(conn, cliente, pool_de_una_conexion):
    await _marco(conn)
    await _fuentes(conn)
    await inventario.recalcular(pool_de_una_conexion, ["censo_ageb", "enoe", "clues", "anp", "denue", "codigos_postales"])

    ficha = cliente.get("/inventario/lugar", params={"cve_ent": "99", "cve_mun": "002"}).json()
    assert ficha["lugar"] == {"cve_ent": "99", "cve_mun": "002", "nombre": "Dos", "estado": "Prueba"}
    por = {f["clave"]: f for f in ficha["fuentes"]}
    assert len(por) == len(inventario.CATALOGO)
    assert (por["censo_ageb"]["alcance"], por["censo_ageb"]["con"], por["censo_ageb"]["total"]) == ("lugar", 1, 2)
    assert por["enoe"]["alcance"] == "estado"
    assert por["anp"]["alcance"] == "pais"
    assert (por["codigos_postales"]["alcance"], por["codigos_postales"]["con"]) == ("estado", 1)
    # Cargada en el estado, sin registros aquí; y nunca cargada en el estado.
    assert (por["clues"]["alcance"], por["clues"]["en_estado"]) == (None, True)
    assert (por["denue"]["alcance"], por["denue"]["en_estado"]) == (None, False)

    pais = cliente.get("/inventario/lugar").json()
    censo = next(f for f in pais["fuentes"] if f["clave"] == "censo_ageb")
    assert censo["alcance"] == "lugar" and censo["con"] >= 1

    estados = cliente.get("/inventario/cobertura", params={"fuente": "censo_ageb"}).json()
    assert estados["lugares"]["99"] == {"con": 4, "total": 6, "cargada": "2026-12-04"}
    muns = cliente.get("/inventario/cobertura", params={"fuente": "censo_ageb", "cve_ent": "99"}).json()
    assert set(muns["lugares"]) == {"99001", "99002"}
    enoe = cliente.get("/inventario/cobertura", params={"fuente": "enoe", "cve_ent": "99"}).json()
    assert enoe["nivel"] == "estado" and set(enoe["lugares"]) == {"99"}
    cp = cliente.get("/inventario/cobertura", params={"fuente": "codigos_postales", "cve_ent": "99"}).json()
    assert cp["por_estado"] and set(cp["lugares"]) == {"99"}
    assert cliente.get("/inventario/cobertura", params={"fuente": "anp"}).json()["pais"]["con"] == 1

    assert cliente.get("/inventario/cobertura", params={"fuente": "x; DROP"}).status_code == 400
    assert cliente.get("/inventario/lugar", params={"cve_ent": "99", "cve_mun": "777"}).status_code == 404
    assert cliente.get("/inventario/lugar", params={"cve_mun": "001"}).status_code == 400
    assert cliente.get("/inventario/catalogo").json()["temas"] == inventario.TEMAS


@pytest.mark.asyncio
async def test_cobertura_de_una_zona(conn, cliente, pool_de_una_conexion):
    """Para /mapa: de los municipios de la zona, en cuántos hay dato de cada fuente."""
    await _marco(conn)
    await _fuentes(conn)
    await inventario.recalcular(pool_de_una_conexion, ["censo_ageb", "enoe", "clues", "anp", "denue", "codigos_postales"])
    r = cliente.get("/inventario/zona", params={"cvegeos": "99001,99002,99003"}).json()
    f = r["fuentes"]
    assert r["municipios"] == 3 and set(f) == set(inventario.POR_CLAVE)
    assert r["nombres"]["clues"] == inventario.POR_CLAVE["clues"].nombre
    assert (f["censo_ageb"], f["clues"], f["denue"]) == (2, 1, 0)
    # Del estado y del país, todos los municipios de la zona.
    assert (f["enoe"], f["codigos_postales"], f["anp"]) == (3, 3, 3)
    assert cliente.get("/inventario/zona", params={"cvegeos": "99001;DROP"}).status_code == 422


def test_catalogo_coherente():
    assert len(inventario.POR_CLAVE) == len(inventario.CATALOGO)
    for f in inventario.CATALOGO:
        assert f.tema in inventario.TEMAS and f.nivel in inventario.NIVELES, f.clave
        assert (f.unidad is not None) == (f.nivel == "registros"), f.clave


def test_revision_diaria_recalcula_lo_suyo():
    assert actualizacion.inventario_de("gtfs:jal-setran") == ["gtfs", "rutas"]
    assert actualizacion.inventario_de("denue:14") == ["denue"]
    assert actualizacion.inventario_de("otra") == []
    for claves in actualizacion._INVENTARIO.values():
        assert set(claves) <= set(inventario.POR_CLAVE)
