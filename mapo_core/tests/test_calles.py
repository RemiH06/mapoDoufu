"""Calles en metros (calles.py, docs/producto/caminabilidad.md)."""

import pytest

from mapo_core import caminabilidad, calles, crudos
from mapo_core import zona as zona_comun
from test_caminabilidad import _manzanas


def _csv(ruta, columnas, filas):
    ruta.parent.mkdir(parents=True, exist_ok=True)
    ruta.write_text("\n".join([",".join(columnas), *(",".join(map(str, f)) for f in filas)]), encoding="utf-8")


def test_lee_los_csv_de_calles_py(tmp_path):
    ruta = tmp_path / "frentes.csv"
    _csv(ruta, calles.COLUMNAS_FRENTES, [["1403900010010001", 300, *range(14)]])
    (fila,) = calles.leer(ruta)
    assert fila[:4] == ["1403900010010001", 300, 0, 1] and fila[-1] == 13
    _csv(ruta, calles.COLUMNAS_FRENTES, [["14039", 300, *range(14)]])
    with pytest.raises(crudos.CrudoFaltante, match="16"):
        calles.leer(ruta)


async def test_sin_csv_o_con_pocas_manzanas_no_carga(tmp_path):
    with pytest.raises(crudos.CrudoFaltante, match="--paso frentes"):
        await calles.cargar_frentes(tmp_path)
    _csv(tmp_path / calles.ARCHIVO_FRENTES, calles.COLUMNAS_FRENTES, [["1403900010010001", 300, *range(14)]])
    with pytest.raises(crudos.CrudoFaltante, match="1,000,000"):
        await calles.cargar_frentes(tmp_path)


async def test_alumbrado_de_la_calle_en_la_capa(conn, pool_de_una_conexion):
    await _manzanas(conn)
    await conn.execute("INSERT INTO fuente_frentes_manzana (cvegeo, m_calle, m_alumbrado, m_alumbrado_dato,"
                       " m_alumbrado_calle, m_alumbrado_calle_dato) VALUES ('1403900010010001', 300, 100, 300, 240,"
                       " 300), ('1403900010010002', 120, 0, 0, 0, 0)")
    zona = zona_comun.validar("mun:14039")
    a = await caminabilidad.capa(pool_de_una_conexion, "alumbrado_calle", zona)
    # Sin metros con dato, sin dato: nunca cero.
    assert [f["properties"]["valor_choropleth"] for f in a] == [80.0, None, None]


async def test_lo_demas_en_metros_de_su_lado(conn, pool_de_una_conexion):
    await _manzanas(conn)
    await conn.execute("INSERT INTO fuente_frentes_manzana (cvegeo, m_calle, m_banqueta, m_banqueta_dato,"
                       " m_restriccion_peatones, m_restriccion_peatones_dato) VALUES"
                       " ('1403900010010001', 300, 225, 300, 0, 300), ('1403900010010002', 120, 0, 0, 0, 0)")
    zona = zona_comun.validar("mun:14039")
    banqueta = await caminabilidad.capa(pool_de_una_conexion, "banqueta_metros", zona)
    assert [f["properties"]["valor_choropleth"] for f in banqueta] == [75.0, None, None]
    # Cero metros con paso restringido es un cero de verdad, no falta de dato.
    restriccion = await caminabilidad.capa(pool_de_una_conexion, "restriccion_peatones_metros", zona)
    assert [f["properties"]["valor_choropleth"] for f in restriccion] == [0.0, None, None]
