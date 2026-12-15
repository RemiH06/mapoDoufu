"""El huso de cada municipio y el de una zona (husos.py)."""

from datetime import datetime
from zoneinfo import ZoneInfo

import pytest

from mapo_core import husos


@pytest.mark.parametrize("municipio, junio, diciembre", [
    ("14039", -6, -6), ("28032", -5, -6), ("28038", -6, -6), ("08037", -6, -7), ("08052", -5, -6), ("08019", -6, -6),
    ("02004", -7, -8), ("26055", -7, -7), ("18017", -7, -7), ("18020", -6, -6), ("23005", -5, -5)])
def test_horas_de_utc(municipio, junio, diciembre):
    zona = ZoneInfo(husos.de_municipio(municipio))
    horas = [datetime(2025, mes, 21, 12, tzinfo=zona).utcoffset().total_seconds() / 3600 for mes in (6, 12)]
    assert horas == [junio, diciembre]


def test_la_frontera_no_manda_en_el_estado():
    assert husos.de_zona(["28"], ["28032", "28038", "28009"]) == husos.CENTRO
    assert husos.de_zona(["28"], ["28032", "28033"]) == "America/Matamoros"
    assert husos.de_zona(["03"], []) == "America/Mazatlan"
    assert husos.de_zona([], []) == husos.CENTRO
