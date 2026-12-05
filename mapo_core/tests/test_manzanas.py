"""Manzanas con su gente y el reparto por manzana (docs/producto/perfil.md)."""

import pytest

from mapo_core import manzanas, perfil
from mapo_core import zona as zona_comun
from test_perfil import _zona


def _manzana(cvegeo, oeste, este, pob=None, geometria=True):
    props = {"cvegeo": cvegeo, "cve_mza": cvegeo[-3:]}
    if pob is not None:
        props |= {"pob_total": str(pob), "total_viviendas_habitadas": str(pob // 4)}
    geom = {"type": "MultiPolygon", "crs": {"type": "name", "properties": {"name": "EPSG:6365"}},
            "coordinates": [[[[oeste, 20.601], [este, 20.601], [este, 20.609], [oeste, 20.609], [oeste, 20.601]]]]}
    return {"type": "Feature", "properties": props, "geometry": geom if geometria else None}


def test_la_gente_reservada_queda_sin_dato_y_lo_incompleto_se_salta():
    fc = {"features": [_manzana("1403900010020001", -103.3895, -103.3885, 100),
                       _manzana("1403900010020002", -103.3895, -103.3885),
                       _manzana("14039000100", -103.3895, -103.3885, 5),
                       _manzana("1403900010020003", -103.3895, -103.3885, 5, geometria=False)]}
    r = manzanas.filas(fc)
    assert [(f[0], f[3], f[4], f[5]) for f in r] == [("1403900010020001", "1403900010020", 100, 25),
                                                     ("1403900010020002", "1403900010020", None, None)]


@pytest.mark.asyncio
async def test_con_manzanas_la_gente_de_la_ageb_va_donde_vive(conn, pool_de_una_conexion):
    """La colonia de `_zona` cubre la AGEB izquierda y un cuarto de la derecha. En la
    derecha, 100 personas viven dentro, 100 en una manzana que el borde parte a la mitad,
    900 fuera, y una manzana reservada no cuenta: 1,000 + 150/1,100 de 1,000."""
    await _zona(conn)
    a = "1403900010020"
    await manzanas._guardar(conn, "14", "039", manzanas.filas({"features": [
        _manzana(a + "001", -103.3895, -103.3885, 100), _manzana(a + "002", -103.3880, -103.3870, 100),
        _manzana(a + "003", -103.3850, -103.3810, 900), _manzana(a + "004", -103.3899, -103.3896)]}))
    # Volver a guardar el municipio lo reemplaza, no lo duplica.
    await manzanas._guardar(conn, "14", "039", manzanas.filas({"features": [
        _manzana(a + "001", -103.3895, -103.3885, 100), _manzana(a + "002", -103.3880, -103.3870, 100),
        _manzana(a + "003", -103.3850, -103.3810, 900), _manzana(a + "004", -103.3899, -103.3896)]}))
    cur = await conn.execute("SELECT count(*), count(pobtot) FROM manzanas WHERE ageb = %s", (a,))
    assert await cur.fetchone() == (4, 3)
    r = await perfil.perfil(pool_de_una_conexion, zona_comun.validar("col:14039_0001"))
    assert r["demografia"]["pobtot"] == 1136  # por área serían 1,250


@pytest.mark.asyncio
async def test_sin_manzanas_con_gente_la_ageb_se_reparte_por_area(conn, pool_de_una_conexion):
    await _zona(conn)
    await manzanas._guardar(conn, "14", "039", manzanas.filas({"features": [
        _manzana("1403900010020001", -103.3850, -103.3810)]}))
    r = await perfil.perfil(pool_de_una_conexion, zona_comun.validar("col:14039_0001"))
    assert r["demografia"]["pobtot"] == 1250
