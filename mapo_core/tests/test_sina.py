from mapo_core import sina


def test_variable_desde_el_encabezado():
    assert sina.variable("Agua Renovable (hm³/año)") == "agua_renovable_hm3_ano"
    assert sina.variable("Grado de Presión (%)") == "grado_de_presion"
