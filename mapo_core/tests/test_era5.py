import datetime as dt

import numpy as np
import pytest

from mapo_core import era5


def test_lluvia_es_promedio_diario_por_dias_del_mes():
    # 0.002 m al día en febrero de 2024 (bisiesto) son 58 mm en el mes.
    assert era5.convertir(np.array([0.002]), "lluvia", dt.date(2024, 2, 1))[0] == pytest.approx(58.0)
    assert era5.convertir(np.array([0.002]), "lluvia", dt.date(2023, 2, 1))[0] == pytest.approx(56.0)


def test_kelvin_a_celsius_y_viento_tal_cual():
    assert era5.convertir(np.array([293.15]), "kelvin", dt.date(2020, 1, 1))[0] == pytest.approx(20.0)
    assert era5.convertir(np.array([-3.5]), None, dt.date(2020, 1, 1))[0] == -3.5


def test_promedio_sin_mar_y_sin_dato_si_todo_es_mar():
    matriz = np.array([[1.0, np.nan], [3.0, np.nan]])
    assert era5.promedio(matriz, np.array([0, 1, 2])) == 2.0
    assert era5.promedio(matriz, np.array([1, 3])) is None
