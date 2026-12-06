"""Caminabilidad por manzana y AGEB (entorno_urbano.py y caminabilidad.py,
docs/producto/caminabilidad.md), contra la base de test."""

import zipfile

import pytest
from fastapi.testclient import TestClient

from mapo_core import caminabilidad, crudos, entorno_urbano
from mapo_core import zona as zona_comun
from mapo_core.db import get_pool
from mapo_core.server import app
from test_perfil import _zona

ENCABEZADO = ("ID_FTE,ID_MZA,ENT,MUN,LOC,AGEB,MZA,CVEFT,ESVIALIDAD,RECUCALLE,"
              + ",".join(entorno_urbano.ELEMENTOS.values()))


def _frente(mza: str, esvialidad: str, recub: str, valores: dict[str, str]) -> str:
    elems = [valores.get(col, "3") for col in entorno_urbano.ELEMENTOS.values()]
    return ",".join(["1", "1", "14", "039", "0001", "0010", mza, "1", esvialidad, recub, *elems])


def _zip(tmp_path, renglones: list[str]):
    ruta = tmp_path / "Censo2020_CEU_jal_csv.zip"
    with zipfile.ZipFile(ruta, "w") as z:
        z.writestr("TR_VIALIDAD_EU_14.csv", "\n".join([ENCABEZADO, *renglones]).encode("latin-1"))
    return ruta


def test_resume_por_manzana_solo_los_frentes_que_son_calle_y_traen_dato(tmp_path):
    ruta = _zip(tmp_path, [
        _frente("001", "1", "1", {"BANQUETA": "1", "RAMPAS": "1"}),
        _frente("001", "1", "3", {"BANQUETA": "3"}),
        # No especificado en todo: cuenta como frente, no como "no".
        _frente("001", "1", "9", dict.fromkeys(entorno_urbano.ELEMENTOS.values(), "9")),
        # Un rasgo (barda, baldío): no es calle y no entra.
        _frente("001", "2", "8", dict.fromkeys(entorno_urbano.ELEMENTOS.values(), "8")),
        _frente("002", "1", "2", {"ARBOLES": "1"}),
    ])
    filas = {f[0]: dict(zip(entorno_urbano.COLUMNAS, f, strict=True)) for f in entorno_urbano.leer(ruta)}
    a = filas["1403900010010001"]
    assert (a["ageb"], a["frentes"], a["frentes_sin_dato"]) == ("1403900010010", 3, 1)
    assert (a["banqueta"], a["rampa"], a["arboles"], a["recubrimiento"]) == (50, 50, 0, 50)
    assert filas["1403900010010002"]["arboles"] == 100 and filas["1403900010010002"]["recubrimiento"] == 100


def test_sin_tabla_de_vialidades_o_sin_los_32_zips_no_carga(tmp_path):
    ruta = tmp_path / "Censo2020_CEU_jal_csv.zip"
    with zipfile.ZipFile(ruta, "w") as z:
        z.writestr("TI_MANZANA_EU_14.csv", "x")
    with pytest.raises(crudos.CrudoFaltante):
        list(entorno_urbano.leer(ruta))
    with pytest.raises(crudos.CrudoFaltante):
        list(entorno_urbano._con_tope(iter([[1], [2]])))


async def test_cargar_pide_los_32_zips(tmp_path):
    (tmp_path / "entorno").mkdir()
    with pytest.raises(crudos.CrudoFaltante, match="32"):
        await entorno_urbano.cargar(tmp_path)


def test_lee_el_ambiente_con_vacios_como_sin_dato(tmp_path):
    ruta = tmp_path / "a.csv"
    ruta.write_text("cvegeo,metropoli,lst_c,px_lst,dosel_franja_pct,dosel_manzana_pct\n"
                    "1403900010010001,14.1.01,41.5,5,3.2,1.0\n1403900010010002,14.1.01,,0,,\n", encoding="utf-8")
    assert caminabilidad.leer_ambiente(ruta) == [["1403900010010001", "14.1.01", 41.5, 5, 3.2, 1.0],
                                                 ["1403900010010002", "14.1.01", None, 0, None, None]]
    ruta.write_text("cvegeo,metropoli,lst_c,px_lst,dosel_franja_pct,dosel_manzana_pct\n140390001,x,1,1,1,1\n",
                    encoding="utf-8")
    with pytest.raises(crudos.CrudoFaltante):
        caminabilidad.leer_ambiente(ruta)


async def _manzanas(conn):
    """Tres manzanas en la AGEB izquierda de `_zona`: dos con entorno urbano, una sin él."""
    await _zona(conn)
    for i, (x, pob) in enumerate(((-103.399, 100), (-103.397, 50), (-103.395, None)), start=1):
        await conn.execute("INSERT INTO manzanas (cvegeo, cve_ent, cve_mun, ageb, pobtot, geom) VALUES"
                           " (%s, '14', '039', '1403900010010', %s,"
                           " ST_Multi(ST_MakeEnvelope(%s, 20.601, %s, 20.602, 4326)))",
                           (f"1403900010010{i:03d}", pob, x, x + 0.001))
    for clave, banqueta in (("1403900010010001", 100), ("1403900010010002", 0)):
        await conn.execute("INSERT INTO fuente_entorno_manzana (cvegeo, cve_ent, cve_mun, ageb, frentes,"
                           " frentes_sin_dato, banqueta, rampa, arboles) VALUES (%s, '14', '039', '1403900010010',"
                           " 4, 0, %s, 50, 25)", (clave, banqueta))
    await conn.execute("INSERT INTO fuente_ambiente_manzana (cvegeo, metropoli, lst_c, px_lst, dosel_franja_pct)"
                       " VALUES ('1403900010010001', '14.1.01', 40.04, 3, 2.5)")


async def test_la_capa_por_manzana_trae_el_valor_y_null_sin_dato(conn, pool_de_una_conexion):
    await _manzanas(conn)
    zona = zona_comun.validar("mun:14039")
    r = {f["properties"]["cvegeo"]: f["properties"] for f in await caminabilidad.capa(pool_de_una_conexion, "banqueta", zona)}
    assert [r[k]["valor_choropleth"] for k in sorted(r)] == [100, 0, None]
    assert r["1403900010010001"]["nivel"] == "manzana" and r["1403900010010003"]["pobtot"] is None
    t = await caminabilidad.capa(pool_de_una_conexion, "temperatura", zona)
    assert [f["properties"]["valor_choropleth"] for f in t] == [40.0, None, None]


async def test_por_manzana_hay_tope(conn, pool_de_una_conexion, monkeypatch):
    await _manzanas(conn)
    monkeypatch.setattr(caminabilidad, "MAX_MANZANAS", 2)
    with pytest.raises(caminabilidad.ConsultaInvalida, match="3 manzanas"):
        await caminabilidad.capa(pool_de_una_conexion, "banqueta", zona_comun.validar("mun:14039"))


async def test_red_y_mezcla_por_ageb(conn, pool_de_una_conexion):
    """La SQL de la carga: los cruces a 12 m o menos cuentan como uno, la mezcla sale de los
    sectores de los negocios y una AGEB con pocos negocios queda sin mezcla."""
    await _manzanas(conn)
    await conn.execute("CREATE TEMP TABLE nodos_red (id bigint, lon float8, lat float8, grado int)")
    # Dos nodos a ~5 m (un cruce de avenida de dos cuerpos), otro cruce lejos y una punta.
    await conn.execute("INSERT INTO nodos_red VALUES (1, -103.3950, 20.6050, 3), (2, -103.39495, 20.6050, 3),"
                       " (1, -103.3950, 20.6050, 2), (3, -103.3920, 20.6030, 4), (4, -103.3970, 20.6080, 1)")
    await conn.execute("CREATE TEMP TABLE clase_sector (clase text PRIMARY KEY, sector text)")
    await conn.execute("INSERT INTO clase_sector VALUES ('Tacos', 'alimentos_preparados')")
    await conn.execute(caminabilidad._SQL_RED, {"juntar": caminabilidad.JUNTAR_M, "k": 21, "minimo": 1})
    k = {f[0]: f[1:] for f in await (await conn.execute(
        "SELECT cvegeo, cruces, puntas, negocios, sectores, mezcla, round(km2::numeric, 1)::float"
        " FROM fuente_caminabilidad_ageb"
    )).fetchall()}
    # Un solo sector: mezcla 0. La otra AGEB no tiene nodos ni negocios: sin mezcla.
    assert k["1403900010010"] == (2, 1, 1, 1, 0, 1.2)
    assert k["1403900010020"][:5] == (0, 0, 0, 0, None)
    r = await caminabilidad.capa(pool_de_una_conexion, "cruces", zona_comun.validar("mun:14039"))
    assert [f["properties"]["valor_choropleth"] for f in r] == [2.0, 0.0]


async def test_resumen_para_la_cedula(conn):
    await _manzanas(conn)
    r = await caminabilidad.resumen(conn, zona_comun.validar("mun:14039"))
    assert (r["manzanas"], r["con_entorno"], r["personas"], r["personas_entorno"]) == (3, 2, 150, 150)
    banqueta = next(e for e in r["entorno"] if e["clave"] == "banqueta")
    assert (banqueta["todos"], banqueta["algunos"], banqueta["ninguno"]) == (100, 0, 50)
    assert r["ambiente"]["manzanas"] == 1 and r["ambiente"]["temperatura_c"] == 40.0
    assert r["red"] is None  # sin carga de la red, no se inventa


async def test_la_ruta_valida_el_indicador_y_dice_el_tope(conn, pool_de_una_conexion, monkeypatch):
    await _manzanas(conn)
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    try:
        cliente = TestClient(app)
        assert cliente.get("/caminabilidad", params={"indicador": "puntaje", "zona": "mun:14039"}).status_code == 422
        r = cliente.get("/caminabilidad", params={"indicador": "rampa", "zona": "mun:14039"})
        assert r.status_code == 200 and len(r.json()["features"]) == 3
        monkeypatch.setattr(caminabilidad, "MAX_MANZANAS", 1)
        r = cliente.get("/caminabilidad", params={"indicador": "rampa", "zona": "mun:14039"})
        assert r.status_code == 422 and "manzanas" in r.json()["detail"]
    finally:
        app.dependency_overrides.clear()

