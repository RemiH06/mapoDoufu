import datetime as dt

from mapo_core import ciclones

MUESTRA = """EP231997,              PAULINE,     22,
19971005, 1800,  , HU, 15.4N,  97.6W, 100,  960, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999
19971008, 1200, L, HU, 16.8N,  99.9W,  70,  985, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999
19971010, 1200,  , EX, 25.0N, 105.0W,  70, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999, -999
"""


def test_lee_hurdat2_con_categoria_solo_de_huracan(tmp_path):
    archivo = tmp_path / "hurdat2-nepac-1949-2025-092926.txt"
    archivo.write_text(MUESTRA, encoding="utf-8")
    pico, tierra, extra = list(ciclones.leer(archivo))
    assert pico[:4] == ["EP231997", "Pauline", "pacifico", dt.datetime(1997, 10, 5, 18, tzinfo=dt.UTC)]
    assert (pico[5], pico[6], pico[7], pico[8]) == ("HU", 100, 960, 3)
    assert tierra[4] == "L" and tierra[8] == 1
    assert extra[7] is None and extra[8] is None  # extratropical con 70 kt no es huracán


def test_umbrales_de_saffir_simpson():
    assert [ciclones.categoria("HU", v) for v in (64, 82, 83, 96, 113, 137, 160)] == [1, 1, 2, 3, 4, 5, 5]
    assert ciclones.categoria("TS", 60) is None
