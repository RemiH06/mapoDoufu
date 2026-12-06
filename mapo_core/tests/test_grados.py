"""Grado de rezago social y de marginación por AGEB para /mapa (mapo_core/grados.py)."""

import pytest
from fastapi.testclient import TestClient

from mapo_core import grados
from mapo_core import zona as zona_comun
from mapo_core.db import get_pool
from mapo_core.server import app
from test_perfil import _zona


@pytest.mark.asyncio
async def test_cada_ageb_con_su_grado_y_sin_dato_donde_no_se_publica(conn, pool_de_una_conexion):
    await _zona(conn)
    await conn.execute("INSERT INTO fuente_rezago_social_ageb (cvegeo, cve_ent, cve_mun, pobtot, grado, indicadores)"
                       " VALUES ('1403900010010', '14', '039', 998.0, 'Alto', '{}')")
    r = await grados.agebs(pool_de_una_conexion, "rezago", zona_comun.validar("mun:14039"))
    props = {f["properties"]["cvegeo"]: f["properties"] for f in r}
    assert props["1403900010010"] == {"cvegeo": "1403900010010", "nomgeo": "1403900010010",
                                          "grado": "Alto", "valor_choropleth": 4, "pobtot": 998}
    # La otra AGEB no está en CONEVAL: sin dato, nunca "muy bajo".
    assert props["1403900010020"]["grado"] is None and props["1403900010020"]["valor_choropleth"] is None
    assert all(f["geometry"]["type"] in ("Polygon", "MultiPolygon") for f in r)
    # La marginación es otra tabla: aquí no hay nada cargado.
    otra = await grados.agebs(pool_de_una_conexion, "marginacion", zona_comun.validar("mun:14039"))
    assert [f["properties"]["valor_choropleth"] for f in otra] == [None, None]


@pytest.mark.asyncio
async def test_la_ruta_pide_una_fuente_conocida(pool_de_una_conexion):
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        cliente = TestClient(app)
        assert cliente.get("/grados/ageb", params={"fuente": "pobreza", "zona": "mun:14039"}).status_code == 422
        r = cliente.get("/grados/ageb", params={"fuente": "rezago", "zona": "mun:14039"})
        assert r.status_code == 200 and r.json() == {"type": "FeatureCollection", "features": []}
    finally:
        app.dependency_overrides.clear()
