"""Revisión diaria de fuentes (sesión 31): misma huella no recarga, huella nueva sí,
un error o una fuente corta queda como fallo sin tocar nada, y las rutas internas."""

import pytest
from fastapi.testclient import TestClient

from mapo_core import actualizacion as act
from mapo_core.db import get_pool
from mapo_core.server import app


def _fuente(huellas: list[str], cargas: list, error: Exception | None = None):
    async def obtener(_carpeta):
        if error:
            raise error
        return act.Obtenido(huellas.pop(0), {"filas": 3})

    async def cargar(_pool, datos):
        cargas.append(datos)
        return {"filas": datos["filas"]}

    return act.Fuente("prueba", "Fuente de prueba", act.DIARIO, obtener, cargar)


async def _revisiones(conn):
    cur = await conn.execute("SELECT resultado, huella FROM fuentes_revisiones WHERE fuente = 'prueba' ORDER BY id")
    return await cur.fetchall()


@pytest.mark.asyncio
async def test_solo_recarga_cuando_cambia_la_huella(conn, pool_de_una_conexion):
    cargas = []
    fuente = _fuente(["a", "a", "b"], cargas)
    assert (await act.revisar(pool_de_una_conexion, fuente))["resultado"] == "recargada"
    assert (await act.revisar(pool_de_una_conexion, fuente))["resultado"] == "igual"
    resultado = await act.revisar(pool_de_una_conexion, fuente)
    assert (resultado["resultado"], resultado["detalle"]) == ("recargada", {"filas": 3})
    assert len(cargas) == 2
    assert await _revisiones(conn) == [("recargada", "a"), ("igual", "a"), ("recargada", "b")]


def test_huella_zip_no_cambia_al_reempaquetar(tmp_path):
    import time
    import zipfile

    def empaquetar(ruta, fecha, texto="a,b\n1,2\n"):
        with zipfile.ZipFile(ruta, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr(zipfile.ZipInfo("routes.txt", fecha), texto)
        return ruta

    uno = empaquetar(tmp_path / "1.zip", (2026, 12, 1, 0, 0, 0))
    otro = empaquetar(tmp_path / "2.zip", time.localtime()[:6])
    assert uno.read_bytes() != otro.read_bytes()
    assert act.huella_zip(uno) == act.huella_zip(otro)
    distinto = empaquetar(tmp_path / "3.zip", (2026, 12, 1, 0, 0, 0), "a,b\n1,3\n")
    assert act.huella_zip(distinto) != act.huella_zip(uno)


@pytest.mark.asyncio
async def test_un_error_queda_como_fallo_con_su_traza(conn, pool_de_una_conexion):
    cargas = []
    resultado = await act.revisar(pool_de_una_conexion, _fuente([], cargas, error=OSError("sin red")))
    assert resultado["resultado"] == "fallo"
    assert resultado["detalle"]["error"] == "OSError: sin red"
    assert "traza" in resultado["detalle"]
    assert cargas == [] and await _revisiones(conn) == [("fallo", None)]


@pytest.mark.asyncio
async def test_una_fuente_corta_no_se_carga(conn, pool_de_una_conexion):
    async def obtener(_carpeta):
        return act.Obtenido("nueva", 70)

    async def cargar(_pool, nuevas):
        act.revisar_minimo(nuevas, 100, "Prueba")
        raise AssertionError("no debió llegar aquí")

    resultado = await act.revisar(pool_de_una_conexion, act.Fuente("prueba", "x", act.DIARIO, obtener, cargar))
    assert resultado["resultado"] == "fallo"
    assert resultado["detalle"] == {"error": "MuyPocas: Prueba: 70 filas contra 100 de la carga anterior (menos del 80 %)"}
    # Un fallo no cuenta como huella: mañana se vuelve a intentar.
    assert await act._huella_previa(pool_de_una_conexion, act.Fuente("prueba", "x", (), obtener, cargar)) is None


def test_minimo():
    act.revisar_minimo(80, 100, "x")
    act.revisar_minimo(5, 0, "x")  # fuente nueva: nada con qué comparar
    with pytest.raises(act.MuyPocas):
        act.revisar_minimo(79, 100, "x")


def test_avisos_de_denue():
    assert act._avisos_de_detalle("denue:14", {"borrados": None, "clases_sin_rubro": ["999999 Nueva"]}) == [
        "más del 10 % de los negocios no vino: no se borró ninguno, revisar",
        "clases sin rubro, agregar a rubros/clases.csv: 999999 Nueva",
    ]
    assert act._avisos_de_detalle("denue:14", {"borrados": 3, "clases_sin_rubro": []}) == []


@pytest.mark.asyncio
async def test_rutas_internas(conn, pool_de_una_conexion):
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        cliente = TestClient(app)
        fuentes = {f["clave"]: f for f in cliente.get("/interno/fuentes").json()["fuentes"]}
        assert {"combustible", "shf", "sniiv", "gtfs:jal-setran"} <= fuentes.keys()
        assert fuentes["combustible"]["dias"] == [] and fuentes["combustible"]["ultima"] is None
        assert cliente.post("/interno/fuentes/inventada").status_code == 404
    finally:
        app.dependency_overrides.clear()


def test_una_recarga_vacia_la_memoria_del_buscador():
    from mapo_core import patrones, zonas
    from mapo_core.rutas import interno

    patrones._guardados["x"] = {}
    zonas._guardados["x"] = ([], {})
    interno._olvidar_resultados()
    assert not patrones._guardados and not zonas._guardados


@pytest.mark.asyncio
async def test_sin_tabla_de_revisiones_no_truena(conn, pool_de_una_conexion):
    # Recién desplegado, el servidor responde antes de que exista la tabla.
    await conn.execute("DROP TABLE fuentes_revisiones")
    assert await act.ultimas(pool_de_una_conexion) == {}
