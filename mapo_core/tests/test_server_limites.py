"""Topes del servidor: tiempo por consulta y errores de la base que no son 500."""

import pytest
from fastapi.testclient import TestClient

from mapo_core import db
from mapo_core.server import app


def test_el_servidor_pone_tope_de_tiempo_a_cada_consulta():
    # Lo fija server.py al importarse; el CLI no lo importa y no lo lleva.
    assert db.tiempo_consulta == "150s"
    assert "statement_timeout=150s" in db._conninfo()


@pytest.fixture
def ruta_de_prueba(conn):
    """Una ruta que corre en la base el SQL que se le pase, con el tope de tiempo bajo."""

    async def correr(sql: str, valor: str = ""):
        await conn.execute("SET LOCAL statement_timeout = '50ms'")
        await conn.execute(sql, [valor] if "%s" in sql else None)
        return {}

    app.add_api_route("/__prueba", correr, methods=["GET"])
    yield TestClient(app, raise_server_exceptions=False)
    app.router.routes[:] = [r for r in app.router.routes if getattr(r, "path", "") != "/__prueba"]


@pytest.mark.asyncio
async def test_una_consulta_que_pasa_del_tope_responde_504(ruta_de_prueba):
    respuesta = ruta_de_prueba.get("/__prueba", params={"sql": "SELECT pg_sleep(1)"})
    assert respuesta.status_code == 504
    assert "tardó demasiado" in respuesta.json()["detail"]


@pytest.mark.asyncio
async def test_un_parametro_con_nul_responde_422(ruta_de_prueba):
    respuesta = ruta_de_prueba.get("/__prueba", params={"sql": "SELECT %s::text", "valor": "a\x00b"})
    assert respuesta.status_code == 422
