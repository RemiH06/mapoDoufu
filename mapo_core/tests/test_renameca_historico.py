from mapo_core import renameca_historico as rh


def test_resultado_numero_limite_o_texto():
    assert rh.resultado("139.7") == (139.7, None, None)
    assert rh.resultado("<0.0002") == (0.0002, "<", None)
    assert rh.resultado(">24196") == (24196.0, ">", None)
    assert rh.resultado("AUSENTE") == (None, None, "AUSENTE")
    assert rh.resultado("") == (None, None, None)
