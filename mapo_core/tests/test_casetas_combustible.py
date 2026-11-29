"""Fuentes de la logística (sesión 29i): tarifas de CAPUFE, casetas de OSM y precios de
la CRE. Los nombres de los casos salen de los datos reales (docs/fuentes/casetas.md)."""

import json

import pytest

from mapo_core import casetas, combustible

PLAZAS = {
    "5": "PALMILLAS", "42": "PUENTE LA PIEDAD", "99": "ACCESO A LA REFINERÍA LÁZARO CÁRDENAS",
    "101": "ALPUYECA", "184": "ING. FRANCISCO VELASCO DURÁN", "27": "ESPERANZA", "150": "ESPERANZA",
    "7": "SAN MARCOS", "188": "SAN MARCOS BIS", "135": "SAN MATEO NOPALA", "140": "OJO CALIENTE",
    "n:PALMILLASBIS": "PALMILLAS BIS", "n:ACATLAN": "ACATLÁN",
}


def _tsv(filas: list[list[str]]) -> str:
    encabezado = ["PLAZA (CLAVE)", "TRAMO QUE PAGA", "[Peatones] ", "[Automóvil] "]
    return "\n".join("\t".join(f) for f in [encabezado, *filas]) + "\n"


TSV = [["ACAYUCAN (119)", "ACAYUCAN - COSOLEACAQUE", "NA", "78.00"],
       ["PALMILLAS (5)", "TEPEJI - PALMILLAS ", "NA", "89.00"]]
# Lo que deja scripts/casetas/tarifas_pdf.py del PDF de tarifas vigentes 2026.
PDF = [
    {"plaza": "ACAYUCAN (SAYULA)", "sentido": "I1", "tramo": "ISLA-ACAYUCAN", "red": "RED FONADIN",
     "vigente_desde": "2026-04-13", "tarifas": {"automovil": 175.0, "camion_2_ejes": 246.0}},
    {"plaza": "PALMILLAS", "sentido": None, "tramo": "TEPEJI-PALMILLAS", "red": "RED FONADIN",
     "vigente_desde": "2026-04-13", "tarifas": {"automovil": 113.0, "camion_2_ejes": 240.0}},
    {"plaza": "PALMILLAS BIS", "sentido": None, "tramo": "TEPEJI-PALMILLAS", "red": "RED FONADIN",
     "vigente_desde": "2026-04-13", "tarifas": {"automovil": 113.0, "camion_2_ejes": 240.0}},
]


def test_leer_claves_solo_toma_plaza_y_clave_del_tsv(tmp_path):
    ruta = tmp_path / "t.tsv"
    ruta.write_text(_tsv(TSV + [[f"P{i} ({i + 200})", "T", "NA", "1"] for i in range(60)]), encoding="utf-8")

    claves = casetas.leer_claves(ruta)

    assert claves["119"] == "ACAYUCAN" and claves["5"] == "PALMILLAS"


def test_leer_claves_rechaza_un_tsv_corto(tmp_path):
    ruta = tmp_path / "t.tsv"
    ruta.write_text(_tsv(TSV), encoding="utf-8")

    with pytest.raises(casetas.ArchivoInvalido):
        casetas.leer_claves(ruta)


def test_leer_tarifas_del_pdf_les_pone_la_clave_del_catalogo(tmp_path):
    ruta = tmp_path / "t.json"
    ruta.write_text(json.dumps(PDF), encoding="utf-8")

    filas = casetas.leer_tarifas(ruta, {"119": "ACAYUCAN", "5": "PALMILLAS"})

    assert [f["plaza_clave"] for f in filas] == ["119", "5", "n:PALMILLASBIS"]
    assert filas[0]["sentido"] == "I1" and filas[0]["vigente_desde"] == "2026-04-13"
    assert filas[1]["tarifas"]["automovil"] == 113.0


def test_leer_tarifas_rechaza_lo_que_no_es_el_json_del_pdf(tmp_path):
    ruta = tmp_path / "t.json"
    ruta.write_text("[]", encoding="utf-8")

    with pytest.raises(casetas.ArchivoInvalido):
        casetas.leer_tarifas(ruta, {})


@pytest.mark.parametrize("nombre, esperado", [
    ("Caseta de Cobro Nro 5 PALMILLAS", ("5", "número y nombre")),
    ("Caseta de Cobro Nro 42 LAPIEDAD", ("42", "número y nombre")),  # pegado en OSM
    ("Palmillas", ("5", "nombre")),  # no PALMILLAS BIS: el nombre entero va primero
    ('Caseta de Cobro "Ahuacatlan"', (None, None)),  # ACATLAN no es una palabra suya
    ("Nopala", (None, None)),  # muy corto contra SAN MATEO NOPALA
    ("Caseta de acceso", (None, None)),  # no es ACCESO A LA REFINERÍA
    ("Plaza de Cobro No. 184 ALPUYECA KM 118 + 700", (None, None)),  # el número dice otra plaza
    ("Caseta de Cobro Nro 140 LA CARBONERA", (None, None)),
    ("Caseta de Cobro ESPERANZA 1 Km 122 + 800", (None, None)),  # dos plazas ESPERANZA
    ("Plaza de Cobro No. 27 Esperanza", ("27", "número y nombre")),
    ("Caseta San Marcos Bis", ("188", "nombre")),  # gana el nombre más largo
    ("Caseta de Cobro TEPATITLAN", (None, None)),  # concesionada, sin tarifa en CAPUFE
    (None, (None, None)),
])
def test_emparejar(nombre, esperado):
    assert casetas.emparejar(nombre, PLAZAS) == esperado


def test_depurar_quita_el_empate_por_nombre_lejos_de_las_de_numero():
    base = {"nombre": None}
    grupo = [
        {**base, "plaza_clave": "5", "empate": "número y nombre", "lon": -99.98, "lat": 20.25},
        {**base, "plaza_clave": "5", "empate": "nombre", "lon": -99.981, "lat": 20.251},  # a 150 m
        {**base, "plaza_clave": "5", "empate": "nombre", "lon": -99.5, "lat": 20.25},  # a 50 km
        # Dos "Aeropuerto" a 1,000 km sin ancla: ninguno.
        {**base, "plaza_clave": "106", "empate": "nombre", "lon": -100.1, "lat": 25.8},
        {**base, "plaza_clave": "106", "empate": "nombre", "lon": -109.7, "lat": 23.1},
    ]

    casetas.depurar(grupo)

    assert [c["plaza_clave"] for c in grupo] == ["5", "5", None, None, None]


def test_leer_osm_quita_lo_que_no_cobra(tmp_path):
    datos = [
        {"osm": "n1", "lat": 20.0, "lon": -103.0, "tags": {"barrier": "toll_booth", "name": "Caseta LA JOYA"}},
        {"osm": "n2", "lat": 20.0, "lon": -103.0, "tags": {"barrier": "toll_booth", "fee": "no"}},
        {"osm": "n3", "lat": 20.0, "lon": -103.0, "tags": {"barrier": "toll_booth", "name": "Estación de Inspección"}},
        {"osm": "n4", "lat": 20.0, "lon": -103.0, "tags": {"highway": "toll_gantry"}},
    ]
    ruta = tmp_path / "c.json"
    ruta.write_text(json.dumps(datos), encoding="utf-8")

    salida = casetas.leer_osm(ruta)

    assert [(c["osm_id"], c["tipo"]) for c in salida] == [("n1", "caseta"), ("n4", "arco")]


def test_leer_precios_descarta_capturas_imposibles():
    xml = b"""<places>
      <place place_id="1"><gas_price type="regular">23.99</gas_price><gas_price type="diesel">0</gas_price></place>
      <place place_id="2"><gas_price type="premium">245</gas_price></place>
      <place place_id="3"><gas_price type="regular">24.5</gas_price></place>
    </places>"""

    assert combustible.leer_precios(xml) == {"1": {"regular": 23.99}, "3": {"regular": 24.5}}


def test_leer_estaciones_salta_las_que_no_tienen_punto():
    xml = b"""<places>
      <place place_id="1"><name>A</name><location><x>-103.3</x><y>20.6</y></location></place>
      <place place_id="2"><name>B</name><location><x></x><y></y></location></place>
    </places>"""

    assert combustible.leer_estaciones(xml) == {"1": (-103.3, 20.6)}


@pytest.mark.asyncio
async def test_precio_usa_el_estado_y_si_no_el_nacional(conn):
    await conn.execute("INSERT INTO entidades (cve_ent, nombre, geom) VALUES ('14', 'Jalisco',"
                       " ST_Multi(ST_MakeEnvelope(-104, 20, -103, 21, 4326))) ON CONFLICT DO NOTHING")
    await conn.execute("DELETE FROM fuente_combustible_precios")
    await conn.execute("""INSERT INTO fuente_combustible_precios VALUES
        ('14', 'regular', 23.99, 23.99, 23.99, 863, '2026-11-26'),
        ('00', 'regular', 23.9, 23.5, 24.5, 13000, '2026-11-26'),
        ('00', 'diesel', 27.0, 26.5, 27.5, 12000, '2026-11-26')""")

    jalisco = await combustible.precio(conn, -103.35, 20.67, "regular")
    nacional = await combustible.precio(conn, -103.35, 20.67, "diesel")

    assert (jalisco["lugar"], jalisco["mediana"]) == ("Jalisco", 23.99)
    assert (nacional["lugar"], nacional["mediana"]) == ("México", 27.0)
