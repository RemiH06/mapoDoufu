from mapo_core import declaratorias

VERACRUZ = {"ISLA": "077", "TLACOTALPAN": "173", "TLALIXCOYAN": "180", "HIDALGOTITLAN": "070",
            "BOCA DEL RIO": "028", "LA ANTIGUA": "016", "SAN JUAN EVANGELISTA": "149",
            "COSAMALOAPAN DE CARPIO": "045", "LAS CHOAPAS": "061"}


def test_separa_por_punto_y_coma_o_coma_y_el_ultimo_con_y():
    assert declaratorias.piezas("Isla; Boca del Río, La Antigua; y Tlaco-talpan") == [
        "Isla", "Boca del Río", "La Antigua", "Tlaco-talpan"]


def test_empata_con_guion_de_corte_y_con_y_entre_dos():
    assert declaratorias.empatar("Tlalix-coyan", VERACRUZ) == [("180", "Tlalix-coyan", "exacto")]
    assert declaratorias.empatar("Isla y Tlacotalpan", VERACRUZ) == [
        ("077", "Isla", "exacto"), ("173", "Tlacotalpan", "exacto")]
    assert declaratorias.empatar("Hidalgo-titlán", VERACRUZ) == [("070", "Hidalgo-titlán", "exacto")]
    assert declaratorias.empatar("Cosamaloapan", VERACRUZ) == [("045", "Cosamaloapan", "parcial")]
    assert declaratorias.empatar("Las Chopas", VERACRUZ) == [("061", "Las Chopas", "aproximado")]
    assert declaratorias.empatar("Atlantis", VERACRUZ) == [(None, "Atlantis", None)]


def test_distrito_escrito_de_varias_formas():
    oaxaca = {declaratorias.llave("San Pedro Mixtepec -Dto. 22 -"): "318",
              declaratorias.llave("San Pedro Mixtepec -Dto. 26 -"): "319"}
    assert declaratorias.empatar("San Pedro Mixtepec Distrito 22", oaxaca)[0][0] == "318"
    assert declaratorias.empatar("San Pedro Mixtepec DTO 26", oaxaca)[0][0] == "319"


def test_estado_por_nombre_corto():
    estados = {"VERACRUZ DE IGNACIO DE LA LLAVE": "30", "MEXICO": "15", "NUEVO LEON": "19"}
    assert declaratorias.clave_estado("Veracruz", estados) == "30"
    assert declaratorias.clave_estado("Estado de México", estados) == "15"
    assert declaratorias.clave_estado("sin dato", estados) is None


def test_anio_de_la_columna_o_del_boletin_si_viene_mal():
    assert declaratorias.anio({"anio": "2019"}) == 2019
    assert declaratorias.anio({"anio_ocurrencia_evento": "Oaxaca de Juárez", "boletin_prensa": "BDE-006-2022"}) == 2022
    assert declaratorias.anio({"anio_ocurrencia_evento": "x", "boletin_prensa": "s/n",
                               "fecha_emision_boletin_prensa": "03-jun-22"}) == 2022
