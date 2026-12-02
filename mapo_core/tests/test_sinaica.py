import csv
import datetime as dt
import gzip
import json

import pytest

from mapo_core import crudos, sinaica


def _horas(ruta, filas):
    ruta.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(ruta, "wt", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["fecha", "hora", "valor", "bandO", "val"])
        w.writerows(filas)


def _crudos(tmp_path):
    carpeta = tmp_path / sinaica.CARPETA
    carpeta.mkdir(parents=True)
    (carpeta / "estaciones.json").write_text(json.dumps([
        {"id": 33, "nombre": "Centro", "codigo": "CEN", "redesId": 30, "estadoId": 1, "municipioId": 1,
         "lat": 21.8837, "long": -102.2958, "elevacion": 1883, "parametros": ["O3"],
         "fechas_datos": ["2015-01-15", "2026-12-02"]},
        {"id": 99, "nombre": "Fuera", "estadoId": 14, "lat": 0, "long": 0, "parametros": []},
    ]), encoding="utf-8")
    return carpeta


def test_resumen_diario_sin_horas_imposibles(tmp_path):
    carpeta = _crudos(tmp_path)
    _horas(carpeta / "33" / "O3_2024-01-01.csv.gz", [
        ["2025-05-08", 14, "0.02", "1", 1], ["2025-05-08", 15, "0.04", "1", 1],
        ["2025-05-08", 16, "0", "1", 1], ["2025-05-08", 17, "", "1", 1],
        ["2025-05-08", 18, "-0.0002", "1", 1], ["2025-05-08", 21, "2.16014000531892e+35", "1", 1],
        ["2025-05-09", 0, "0.01", "1", 1]])
    filas = list(sinaica.leer_diario(tmp_path))
    dia = next(f for f in filas if f[2] == dt.date(2025, 5, 8))
    assert dia[:5] == [33, "O3", dt.date(2025, 5, 8), "ppm", 3]  # vacía, negativa e imposible no cuentan
    assert dia[5] == pytest.approx(0.02)
    assert (dia[6], dia[7], dia[8], dia[9]) == (0.0, 0.04, 1, 2)
    assert len(filas) == 2


def test_particulas_en_985_son_saturacion():
    assert sinaica.dentro("PM2.5", 984.9) and not sinaica.dentro("PM2.5", 985.0)
    assert sinaica.dentro("O3", 0.5) and not sinaica.dentro("O3", 75.4)
    assert sinaica.dentro("CN", 3.0) and not sinaica.dentro("CN", -1.0)  # sin rango: solo sin negativos


def test_dia_solo_con_horas_imposibles_queda_sin_promedio(tmp_path):
    carpeta = _crudos(tmp_path)
    _horas(carpeta / "33" / "PM10_2024-01-01.csv.gz", [["2025-08-04", 13, "985.0", "1", 1]])
    (dia,) = list(sinaica.leer_diario(tmp_path))
    assert dia[4:] == [0, None, None, None, 0, 1]


def test_parcial_solo_si_falta_el_completo(tmp_path):
    carpeta = _crudos(tmp_path)
    _horas(carpeta / "33" / "O3_2024-01-01.csv.gz", [["2025-01-01", 1, "0.03", "", 1]])
    _horas(carpeta / "33" / "O3_2024-01-01_parcial.csv.gz", [["2025-01-01", 1, "0.03", "", 1]])
    _horas(carpeta / "33" / "O3_2026-01-01_parcial.csv.gz", [["2026-02-01", 1, "0.05", "", 1]])
    assert [f[2] for f in sinaica.leer_diario(tmp_path)] == [dt.date(2025, 1, 1), dt.date(2026, 2, 1)]


def test_dia_encimado_entre_bloques_cuenta_una_vez(tmp_path):
    carpeta = _crudos(tmp_path)
    _horas(carpeta / "33" / "O3_2015-01-01.csv.gz", [["2017-01-01", 0, "0.02", "", 1]])
    _horas(carpeta / "33" / "O3_2017-01-01.csv.gz", [["2017-01-01", 0, "0.02", "", 1], ["2017-01-01", 1, "0.04", "", 1]])
    (dia,) = list(sinaica.leer_diario(tmp_path))
    assert dia[4] == 2 and dia[5] == pytest.approx(0.03)


def test_estacion_fuera_de_mexico_sin_punto(tmp_path):
    _crudos(tmp_path)
    centro, fuera = sinaica.leer_estaciones(tmp_path)
    assert centro[:6] == [33, "Centro", "CEN", 30, "01", "001"] and centro[-1] is not None
    assert fuera[-1] is None and fuera[9] == []


def test_sin_catalogo_dice_que_correr(tmp_path):
    with pytest.raises(crudos.CrudoFaltante, match="bajar.py"):
        sinaica.leer_estaciones(tmp_path)
