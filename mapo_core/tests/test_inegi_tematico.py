from mapo_core import inegi_tematico as it


def test_campo_con_el_grado_roto_en_el_nombre():
    assert it._campo({"TEMP_\ufffdC": "18", "FC": "30285"}, "TEMP_°C") == "18"
    assert it._campo({"CLAVE": "XI"}, "CLAVE") == "XI"
    assert it._campo({"CLAVE": "XI"}, None) is None
