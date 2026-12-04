"""Marginación urbana de CONAPO por AGEB (marginacion_urbana.py) y su conteo por grado en el
perfil (perfil.por_grado), contra la base de test."""

import pytest

from mapo_core import crudos, marginacion_urbana, perfil


def test_lee_el_csv_y_no_acepta_grados_desconocidos(tmp_path):
    ruta = tmp_path / "imu.csv"
    ruta.write_text(
        "cvegeo,cve_ent,cve_mun,pobtot,indice,indice_normalizado,grado,indicadores\n"
        '140390001000A,14,039,1200,120.5,0.9,Medio,"{""ovhac"": 20.0}"\n', encoding="utf-8")
    assert marginacion_urbana.leer(ruta) == [["140390001000A", "14", "039", 1200.0, 120.5, "Medio", '{"ovhac": 20.0}']]
    ruta.write_text(ruta.read_text(encoding="utf-8").replace("Medio", "Regular"), encoding="utf-8")
    with pytest.raises(crudos.CrudoFaltante):
        marginacion_urbana.leer(ruta)


async def test_por_grado_con_y_sin_pesos(conn):
    await conn.execute(
        "INSERT INTO fuente_marginacion_ageb (cvegeo, cve_ent, cve_mun, pobtot, indice, grado, indicadores) VALUES"
        " ('9900100010001', '99', '001', 1000, 120, 'Bajo', '{}'),"
        " ('9900100010002', '99', '001', 500, 110, 'Alto', '{}'),"
        " ('9900100010003', '99', '001', NULL, 100, 'Alto', '{}')")
    entera = await perfil.por_grado(conn, "fuente_marginacion_ageb", marginacion_urbana.GRADOS, None, ["99001"])
    assert entera == {"anio": 2020, "grados": [{"grado": "Bajo", "agebs": 1, "personas": 1000},
                                               {"grado": "Alto", "agebs": 2, "personas": 500}]}
    lugares = [{"tipo": "ageb", "clave": "9900100010002", "peso": 0.5}]
    parte = await perfil.por_grado(conn, "fuente_marginacion_ageb", marginacion_urbana.GRADOS, lugares, ["99001"])
    assert parte["grados"] == [{"grado": "Alto", "agebs": 1, "personas": 250}]
