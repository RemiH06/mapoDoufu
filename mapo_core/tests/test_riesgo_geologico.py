import datetime as dt

from mapo_core import riesgo_geologico as rg


def test_anio_de_formatos_distintos():
    assert rg.anio("09/02/2008") == 2008
    assert rg.anio("2017-09-19") == 2017
    assert rg.anio(dt.date(1985, 9, 19)) == 1985
    assert rg.anio("N/D") is None and rg.anio(None) is None


def test_sin_dato_no_es_texto():
    assert rg._texto("N/D") is None and rg._texto("N") is None and rg._texto("Deslizamiento") == "Deslizamiento"
