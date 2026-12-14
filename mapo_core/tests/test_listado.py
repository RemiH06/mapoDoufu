"""Ordenar y comparar lugares por un dato (sesión 60), contra la base."""

import json

import pytest

from mapo_core import buscador, listado, listado_datos
from mapo_core.buscador_resolver import resolver

# Cuatro municipios en fila, de 0.1 grados por lado, y dos colonias dentro del primero.
MUNICIPIOS = [
    ("001", "Uno", 200_000, {"robo_mil": 4.0, "homicidio_100mil": 10.0, "escolaridad": 9.5}),
    ("002", "Dos", 50_000, {"robo_mil": 8.0, "homicidio_100mil": 2.0, "escolaridad": 8.0}),
    ("003", "Tres", 900, {"robo_mil": 20.0, "escolaridad": 6.1}),
    ("004", "Cuatro", 30_000, {"escolaridad": 7.0}),
]
COLONIAS = [("14001_0001", "Centro", "001", 900, 0.00), ("14001_0002", "Sola", "001", 40, 0.05)]
FARMACIA = "Farmacias sin minisúper"


def _cuadro(x, lado=0.1):
    return json.dumps({"type": "MultiPolygon", "coordinates": [[[
        [x, 0], [x + lado, 0], [x + lado, lado], [x, lado], [x, 0]]]]})


@pytest.fixture
async def base(conn):
    for i, (mun, nombre, gente, valores) in enumerate(MUNICIPIOS):
        await conn.execute(
            "INSERT INTO municipios (cvegeo, cve_ent, cve_mun, nombre, geom)"
            " VALUES (%s, '14', %s, %s, ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326))",
            ("14" + mun, mun, nombre, _cuadro(i * 0.1)))
        await conn.execute(
            "INSERT INTO similares_zonas (nivel, clave, nombre, cve_ent, mun, pobtot, valores)"
            " VALUES ('municipio', %s, %s, '14', %s, %s, %s)",
            ("mun:14" + mun, nombre, "14" + mun, gente, json.dumps(valores)))
    for cve, nombre, mun, gente, x in COLONIAS:
        await conn.execute(
            "INSERT INTO colonias (cve_col, nombre, nombre_norm, cve_ent, cve_mun, nom_mun, pobtot, geom)"
            " VALUES (%s, %s, %s, '14', %s, 'Uno', %s, ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326))",
            (cve, nombre, nombre.lower(), mun, gente, _cuadro(x, 0.04)))
        await conn.execute(
            "INSERT INTO similares_zonas (nivel, clave, nombre, detalle, cve_ent, mun, pobtot, valores)"
            " VALUES ('colonia', %s, %s, 'Uno', '14', %s, %s, %s)",
            ("col:" + cve, nombre, "14" + mun, gente, json.dumps({"internet": 50.0})))
    # Dos farmacias en Centro, una en el municipio pero en ninguna colonia.
    for i, lon in enumerate((0.01, 0.02, 0.045)):
        await conn.execute(
            "INSERT INTO fuente_denue_negocios (id, nombre, clase_actividad, lat, lon, cve_ent, cve_mun)"
            " VALUES (%s, 'x', %s, 0.02, %s, '14', '001')", (f"f{i}", FARMACIA, lon))
    return conn


def _nombres(r):
    return [f["nombre"] for f in r["cifras"]["filas"]]


async def test_ordena_y_el_que_no_tiene_dato_no_va_como_cero(base, pool_de_una_conexion):
    r = await listado.consultar(pool_de_una_conexion, "14", [], nivel="municipio", dato="robo_mil")
    assert _nombres(r) == ["Tres", "Dos", "Uno"]
    assert any("1 municipio sin ese dato" in a for a in r["avisos"])
    # 20 por mil de 900 habitantes son 18 casos: se dice, y que la tasa baila.
    assert r["cifras"]["filas"][0]["casos"] == 18
    assert any("menos de 10,000 habitantes" in a for a in r["avisos"])
    alreves = await listado.consultar(pool_de_una_conexion, "14", [], nivel="municipio", dato="robo_mil", orden="menos")
    assert _nombres(alreves) == ["Uno", "Dos", "Tres"]


async def test_cada_condicion_dice_a_cuantos_deja_fuera(base, pool_de_una_conexion):
    r = await listado.consultar(
        pool_de_una_conexion, "14", [], nivel="municipio", dato="escolaridad",
        filtros=[{"dato": "poblacion", "op": ">=", "valor": 10_000}, {"dato": "homicidio_100mil", "op": "<=", "valor": 5}])
    assert _nombres(r) == ["Dos"]
    gente, homicidios = r["cifras"]["fuera"]
    assert (gente["fuera"], gente["sin_dato"]) == (1, 0)
    # Los que no tienen el dato no se cuentan como que no cumplen.
    assert (homicidios["fuera"], homicidios["sin_dato"]) == (1, 2)
    assert r["cifras"]["filas"][0]["extras"] == {"homicidio_100mil": 2.0}


async def test_un_giro_por_colonia_se_pinta_por_km2_y_dice_lo_que_no_cayo(base, pool_de_una_conexion):
    r = await listado.consultar(pool_de_una_conexion, "14", ["001"], nivel="colonia", dato="giro", clases=[FARMACIA],
                                giro="Farmacia")
    assert [(f["nombre"], f["valor"]) for f in r["cifras"]["filas"]] == [("Centro", 2), ("Sola", 0)]
    assert any("1 de 3 no caen en ninguna colonia" in a for a in r["avisos"])
    centro = next(f for f in r["capas"]["coropleta"]["geojson"]["features"] if f["properties"]["nomgeo"] == "Centro")
    assert centro["properties"]["valor_choropleth"] == pytest.approx(2 / centro["properties"]["area_km2"], abs=0.02)
    assert len(r["capas"]["puntos"]) == 3


async def test_una_colonia_casi_sin_gente_no_da_porcentaje(base, pool_de_una_conexion):
    r = await listado.consultar(pool_de_una_conexion, "14", [], nivel="colonia", dato="internet")
    assert _nombres(r) == ["Centro"]
    assert any("menos de 100 habitantes" in a for a in r["avisos"])


async def test_comparar_va_en_el_orden_pedido_y_sin_ganador(base, pool_de_una_conexion):
    r = await listado.comparar(pool_de_una_conexion, "14", ["002", "001"])
    assert [m["nombre"] for m in r["cifras"]["municipios"]] == ["Dos", "Uno"]
    filas = {f["clave"]: f["valores"] for t in r["cifras"]["temas"] for f in t["filas"]}
    assert filas["robo_mil"] == [8.0, 4.0]
    assert "ganador" not in json.dumps(r)
    # Un dato que no tiene ninguno no sale como renglón vacío.
    assert "salario" not in filas


@pytest.mark.parametrize(("kw", "mensaje"), [
    ({"nivel": "colonia", "dato": "robo_mil"}, "solo existe por municipio"),
    ({"nivel": "municipio", "dato": "inventado"}, "desconocido"),
    ({"nivel": "municipio", "dato": "giro"}, "Falta el giro"),
    ({"nivel": "municipio", "dato": "robo_mil", "filtros": [{"dato": "poblacion", "op": "=", "valor": 1}]}, "condición"),
    ({"nivel": "municipio", "dato": "robo_mil", "filtros": [{"dato": "poblacion", "op": ">=", "valor": 1}] * 5}, "Caben"),
])
async def test_lo_invalido_se_dice(base, pool_de_una_conexion, kw, mensaje):
    with pytest.raises(listado.ConsultaInvalida, match=mensaje):
        await listado.consultar(pool_de_una_conexion, "14", [], **kw)


async def test_comparar_pide_de_dos_a_seis(base, pool_de_una_conexion):
    with pytest.raises(listado.ConsultaInvalida):
        await listado.comparar(pool_de_una_conexion, "14", ["001"])


async def test_contar_dentro_de_una_colonia(base, pool_de_una_conexion):
    p = buscador.Plantilla(intencion="cuantos", rubro="farmacia", colonia="14001_0001")
    assert buscador.faltantes(p) == []
    r = await resolver(pool_de_una_conexion, None, "14", p)
    assert r["cifras"]["total_negocios"] == 2
    assert r["cifras"]["colonia"]["nombre"] == "Centro"


async def test_una_colonia_se_reconoce_por_su_nombre(base, pool_de_una_conexion):
    r = await buscador.entender(pool_de_una_conexion, "¿cuántas farmacias hay en la colonia Centro?", "14")
    assert (r["plantilla"]["intencion"], r["plantilla"]["colonia"]) == ("cuantos", "14001_0001")
    r = await buscador.entender(pool_de_una_conexion, "¿cómo es la colonia Inventada?", "14")
    assert r["plantilla"]["intencion"] is None
    assert any("No encontré la colonia «inventada»" in a for a in r["avisos"])


async def test_varias_colonias_con_el_mismo_nombre_se_ofrecen(base, pool_de_una_conexion):
    await base.execute(
        "INSERT INTO colonias (cve_col, nombre, nombre_norm, cve_ent, cve_mun, nom_mun, pobtot, geom)"
        " SELECT '14002_0001', nombre, nombre_norm, cve_ent, '002', 'Dos', 5000, geom FROM colonias"
        " WHERE cve_col = '14001_0001'")
    r = await buscador.entender(pool_de_una_conexion, "cómo es la colonia Centro", "14")
    assert r["plantilla"]["colonia"] is None
    assert [c["municipio"] for c in r["colonias"]] == ["Dos", "Uno"]
    # Con el municipio ya no hay duda.
    r = await buscador.entender(pool_de_una_conexion, "cómo es la colonia Centro de Uno", "14")
    assert r["plantilla"]["colonia"] == "14001_0001"


def test_cada_dato_tiene_lo_que_la_pantalla_necesita():
    for d in listado_datos.DATOS:
        assert d.tema in listado_datos.TEMAS, d.clave
        assert d.niveles, d.clave
        # Un delito por habitante sin decir cuántos casos son engaña en un municipio chico.
        assert d.por or d.tema != "seguridad", d.clave
    assert len(listado_datos.POR_CLAVE) == len(listado_datos.DATOS)
