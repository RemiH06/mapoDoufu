"""El analizador de las preguntas de la sesión 60: ordenar, comparar, otro estado, metas."""

import pytest

from mapo_core import buscador, buscador_listado, buscador_lugares

MUNICIPIOS = [("039", "Guadalajara"), ("120", "Zapopan"), ("098", "San Pedro Tlaquepaque"), ("101", "Tonalá"),
              ("051", "Juanacatlán"), ("070", "El Salto"), ("097", "Tlajomulco de Zúñiga"), ("053", "Lagos de Moreno")]


def _entender(texto):
    return buscador.interpretar(texto, "14", MUNICIPIOS)


def _p(texto):
    return _entender(texto)["plantilla"]


@pytest.mark.parametrize(("texto", "dato", "nivel", "orden"), [
    ("¿En qué municipios hay mayor delincuencia per cápita?", "delitos_mil", "municipio", "mas"),
    ("¿en qué colonias de la ZMG hay más descargas de agua?", "descargas", "colonia", "mas"),
    ("dónde llueve más en Jalisco", "lluvia", "municipio", "mas"),
    ("los municipios más fríos", "temperatura", "municipio", "menos"),
    ("municipios con menos homicidios", "homicidio_100mil", "municipio", "menos"),
    ("dónde hay más focos de calor", "fuego", "municipio", "mas"),
    ("dónde hay más descargas en Zapopan", "descargas", "colonia", "mas"),
])
def test_que_dato_de_que_lugares_y_en_que_orden(texto, dato, nivel, orden):
    p = _p(texto)
    assert (p["intencion"], p["dato"], p["nivel"], p["orden"]) == ("listado", dato, nivel, orden)


def test_condiciones_con_numero():
    p = _p("municipios con más de 50 mil habitantes y menos robos")
    assert p["filtros"] == [{"dato": "poblacion", "op": ">=", "valor": 50_000}]
    assert (p["dato"], p["orden"]) == ("robo_mil", "menos")
    p = _p("municipios con menos de 1,500 habitantes")
    assert p["filtros"] == [{"dato": "poblacion", "op": "<=", "valor": 1500}]
    # Solo con la condición, la lista va por ese mismo dato.
    assert p["dato"] == "poblacion"


def test_un_rubro_no_se_come_al_dato_ni_al_reves():
    p = _p("en qué colonias de Zapopan hay más farmacias")
    assert (p["dato"], p["rubro"], p["nivel"], p["municipios"]) == ("giro", "farmacia", "colonia", ["120"])
    assert _p("en qué colonias hay más descargas de agua")["rubro"] is None
    # Estas ya tenían su respuesta.
    assert _p("qué zonas de Guadalajara necesitan más guarderías")["intencion"] == "donde_poner"
    assert _p("cuántos habitantes tiene Zapopan")["intencion"] == "perfil"
    assert _p("en qué municipio pongo una farmacia")["intencion"] == "donde_poner"


def test_lo_que_solo_existe_por_municipio_se_dice_y_va_el_estado_entero():
    r = _entender("en qué colonias de Zapopan hay más robos")
    assert (r["plantilla"]["nivel"], r["plantilla"]["municipios"]) == ("municipio", [])
    assert r["zona"] == "ent:14"
    assert any("solo existe por municipio" in a for a in r["avisos"])


def test_seguro_y_contaminacion_no_son_un_dato():
    for texto, palabra in (("cuál es el municipio más seguro", "homicidios"), ("dónde hay más contaminación", "descargas")):
        r = _entender(texto)
        assert r["plantilla"]["intencion"] == "listado", texto
        assert r["faltan"] == ["dato"]
        assert any(palabra in a for a in r["avisos"])


def test_dos_datos_no_se_juntan():
    r = _entender("municipios con más robos y más lluvia")
    assert r["plantilla"]["dato"] == "robo_mil"
    assert any("No se juntan" in a for a in r["avisos"])


def test_comparar():
    p = _p("compara Zapopan con Guadalajara")
    assert (p["intencion"], p["municipios"]) == ("comparar", ["120", "039"])
    assert _entender("compara Zapopan")["faltan"] == ["varios"]
    # Con un dato, es la lista de esos dos.
    assert _p("quién tiene más robos, Zapopan o Guadalajara")["dato"] == "robo_mil"


def test_otro_estado_se_avisa_para_volver_a_preguntar_ahi():
    r = _entender("en qué municipios de Oaxaca hay más homicidios")
    assert (r["zona"], r["plantilla"]["intencion"]) == ("ent:20", None)
    # Con un municipio de aquí, el nombre del estado no cambia nada.
    assert _entender("cuántas farmacias hay en Zapopan, Jalisco")["zona"] is None
    assert buscador_lugares.estado("municipios de baja california sur")[2] == "03"


def test_metropolis():
    assert buscador_lugares.metropoli("en la zmg")[2]["clave"] == "14.1.01"
    assert buscador_lugares.metropoli("zona metropolitana del valle de mexico")[2]["clave"] == "09.1.01"
    assert buscador_lugares.metropoli("area metropolitana de puebla")[2]["nombre"].endswith("Puebla-Tlaxcala")
    assert buscador_lugares.metropoli("la zona metropolitana") is None
    # La de otro estado también manda a preguntar allá.
    assert _entender("dónde pongo una farmacia en la zona metropolitana de Monterrey")["zona"] == "zm:19.1.01"


def test_metas():
    casos = {
        "dónde puedo vivir sin coche": "sin_auto",
        "dónde plantar árboles en Zapopan": "arboles",
        "qué calles están oscuras": "noche",
        "dónde falta transporte público": "transporte",
        "quién vive cerca de un peligro": "proteccion_civil",
        "dónde vive gente lejos de un hospital": "brechas",
        "qué revisar antes de rentar en Zapopan": "rentar",
        "busco casa en Tonalá": "rentar",
        "dónde rentar sin coche": "sin_auto",
        "dónde hace falta cuidar a personas mayores": "mayores",
        "calles sin banqueta cerca de las escuelas": "escuela",
        "por dónde caminan a la primaria": "escuela",
        "quién vive sin agua en El Salto": "agua",
        "dónde falta drenaje": "agua",
        "dónde falta un centro comunitario": "biblioteca",
    }
    for texto, meta in casos.items():
        p = _p(texto)
        assert (p["intencion"], p["meta"], p["rubro"]) == ("meta", meta, None), texto
    p = _p("quiero abrir otra sucursal de mi farmacia")
    assert (p["meta"], p["rubro"]) == ("sucursal", "farmacia")
    # «Plantar» se parece a florería, pero en una meta el giro no pinta: ni se dice.
    r = _entender("¿dónde plantar árboles en Zapopan?")
    assert [x["tipo"] for x in r["reconocidos"]] == ["municipio"] and r["avisos"] == []
    # Las que ya se contestaban se quedan, y la meta solo se ofrece.
    r = _entender("dónde pongo una guardería en Zapopan")
    assert (r["plantilla"]["intencion"], r["meta_ofrecida"]) == ("donde_poner", "guarderia")


def test_metas_que_solo_se_ofrecen():
    for texto, rubro, meta in (
        ("dónde pongo un consultorio en Zapopan", "consultorio_medico", "consultorio"),
        ("dónde falta una biblioteca en Tonalá", "biblioteca", "biblioteca"),
        ("dónde pongo un asilo en Guadalajara", "asilo_y_cuidado", "mayores"),
        ("dónde pongo una farmacia en Zapopan", "farmacia", "sucursal"),
        ("dónde pongo un consultorio dental en Zapopan", "dentista", "sucursal"),
    ):
        r = _entender(texto)
        assert (r["plantilla"]["intencion"], r["plantilla"]["rubro"], r["meta_ofrecida"]) == (
            "donde_poner", rubro, meta), texto


def test_lo_parecido_a_una_meta_se_queda_como_estaba():
    assert _p("cuántas escuelas hay en Zapopan")["intencion"] == "cuantos"
    assert _p("dónde pongo una purificadora de agua en Zapopan")["intencion"] == "donde_poner"
    assert _p("colonias con más personas mayores")["intencion"] == "listado"
    assert _entender("cuánto cuesta rentar una casa en Zapopan")["plantilla"]["intencion"] is None


def test_las_metas_son_las_de_mapo():
    """Las mismas claves que MapoWeb.Metas.Plantillas; allá hay una prueba igual."""
    assert set(buscador_listado.METAS) == {"restaurante", "sucursal", "brechas", "proteccion_civil", "transporte",
                                           "sin_auto", "arboles", "guarderia", "noche", "consultorio", "rentar",
                                           "mayores", "biblioteca", "agua", "escuela"}


def test_lo_que_no_se_contesta_dice_por_que():
    for texto, parte in (
        ("cuál es la mejor zona para vivir en Zapopan", "no junta los datos"),
        ("cuántas farmacias cerraron en Zapopan", "Censo Económico"),
        ("qué estado tiene más homicidios", "dentro de un estado"),
    ):
        r = _entender(texto)
        assert r["plantilla"]["intencion"] is None, texto
        assert any(parte in a for a in r["avisos"]), texto
