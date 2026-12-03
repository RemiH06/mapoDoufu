import datetime as dt

from mapo_core import riesgo_geologico as rg


def test_anio_de_formatos_distintos():
    assert rg.anio("09/02/2008") == 2008
    assert rg.anio("2017-09-19") == 2017
    assert rg.anio(dt.date(1985, 9, 19)) == 1985
    assert rg.anio("N/D") is None and rg.anio(None) is None


def test_sin_dato_no_es_texto():
    assert rg._texto("N/D") is None and rg._texto("N") is None and rg._texto("Deslizamiento") == "Deslizamiento"


def test_sismos_de_usgs_solo_terremotos(tmp_path):
    carpeta = tmp_path / rg.USGS
    carpeta.mkdir(parents=True)
    (carpeta / "usgs_2017.csv").write_text(
        "time,latitude,longitude,depth,mag,magType,nst,gap,dmin,rms,net,id,updated,place,type,status\n"
        '2017-09-08T04:49:19.180Z,15.0222,-93.8993,47.39,8.2,mww,,22,0.944,1.22,us,us2000ahv0,x,'
        '"2017 Tehuantepec, Mexico Earthquake",earthquake,reviewed\n'
        "2017-09-09T00:00:00.000Z,19.1,-99.1,1,3.0,ml,,,,,us,x2,x,cantera,quarry blast,reviewed\n",
        encoding="utf-8")
    (chiapas,) = list(rg.leer_usgs(tmp_path))
    assert chiapas[:5] == ["sismo_usgs", "mww", "reviewed", 8.2, 2017]
