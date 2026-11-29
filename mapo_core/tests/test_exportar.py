import csv
import io
import json
import sqlite3
import struct
import zipfile

import pytest
import shapely
from fastapi.testclient import TestClient

from mapo_core import exportar as ex
from mapo_core.server import app

CUERPO = {
    "titulo": "Guadalajara, Jalisco",
    "zona": "Guadalajara, Jalisco",
    "fecha": "29 de noviembre de 2026",
    "enlace": "https://mapo.remlam.dev/mapa?zona=mun:14039",
    "tablas": [
        {"nombre": "Censo por AGEB", "titulo": "Población total por AGEB",
         "fuentes": ["INEGI (2021). Censo de Población y Vivienda 2020."],
         "objetos": [
             {"type": "Feature", "properties": {"cvegeo": "1403900010010", "valor": 1200, "nombre": "=HYPERLINK(\"x\")",
                                                "m": {"pie": 5.5, "auto": None}, "_i": 3, "id": 7},
              "geometry": {"type": "Polygon", "coordinates": [[[-103.4, 20.6], [-103.3, 20.6], [-103.3, 20.7], [-103.4, 20.6]]]}},
             {"type": "Feature", "properties": {"cvegeo": "1403900010025", "valor": None, "nombre": "Centro"},
              "geometry": {"type": "MultiPolygon", "coordinates": [[[[-103.5, 20.6], [-103.45, 20.6], [-103.45, 20.65], [-103.5, 20.6]]]]}},
         ]},
        {"nombre": "Transporte público", "titulo": "Rutas", "fuentes": ["SETRAN (s. f.). GTFS."],
         "objetos": [
             {"type": "Feature", "properties": {"ruta": "C-01", "cada_min": 8, "geometria": "x"},
              "geometry": {"type": "LineString", "coordinates": [[-103.35, 20.67], [-103.30, 20.70]]}},
             {"type": "Feature", "properties": {"ruta": "Parada", "cada_min": 8.5},
              "geometry": {"type": "Point", "coordinates": [-103.35, 20.67]}},
         ]},
    ],
}


def _zip(datos):
    return zipfile.ZipFile(io.BytesIO(datos))


def test_csv_con_wkt_leeme_y_sin_formulas():
    datos, ext = ex.exportar(CUERPO, "csv")
    assert ext == "zip"
    z = _zip(datos)
    assert set(z.namelist()) == {"LEEME.txt", "censo_por_ageb.csv", "transporte_publico.csv"}
    leeme = z.read("LEEME.txt").decode()
    assert "INEGI (2021)" in leeme and "OpenStreetMap" in leeme and "censo_por_ageb" in leeme
    filas = list(csv.DictReader(io.StringIO(z.read("censo_por_ageb.csv").decode("utf-8-sig"))))
    assert filas[0]["m_pie"] == "5.5" and filas[0]["valor"] == "1200"
    assert filas[0]["id"] == "7" and "_i" not in filas[0]  # lo interno de Mapo no sale
    assert filas[0]["nombre"].startswith("'=")  # Excel no lo corre como fórmula
    assert filas[1]["valor"] == ""  # sin dato: vacío, no cero
    assert shapely.from_wkt(filas[1]["geometria_wkt"]).geom_type == "MultiPolygon"
    rutas = list(csv.DictReader(io.StringIO(z.read("transporte_publico.csv").decode("utf-8-sig"))))
    assert rutas[0]["geometria_dato"] == "x"  # no se pisa con la geometría


def test_tsv_usa_tabulador():
    z = _zip(ex.exportar(CUERPO, "tsv")[0])
    assert "\t" in z.read("censo_por_ageb.tsv").decode("utf-8-sig").splitlines()[0]


def test_xlsx_hoja_por_acetato_y_fuentes():
    from openpyxl import load_workbook

    libro = load_workbook(io.BytesIO(ex.exportar(CUERPO, "xlsx")[0]))
    assert libro.sheetnames == ["fuentes", "censo_por_ageb", "transporte_publico"]
    h = libro["censo_por_ageb"]
    cabecera = [c.value for c in h[1]]
    assert cabecera[-1] == "geometria_wkt"
    assert h.cell(2, cabecera.index("nombre") + 1).value.startswith("'=")
    assert any("INEGI" in str(c.value) for c in libro["fuentes"]["A"])


def test_geojson():
    z = _zip(ex.exportar(CUERPO, "geojson")[0])
    fc = json.loads(z.read("transporte_publico.geojson"))
    assert fc["features"][1]["geometry"]["type"] == "Point"
    assert fc["features"][0]["properties"]["cada_min"] == 8


def test_gpkg_legible_con_cabecera_gp():
    con = sqlite3.connect(":memory:")
    datos = ex.exportar(CUERPO, "gpkg")[0]
    con.deserialize(datos)
    assert con.execute("PRAGMA application_id").fetchone()[0] == 0x47504B47
    capas = dict(con.execute("SELECT table_name, data_type FROM gpkg_contents").fetchall())
    assert capas == {"censo_por_ageb": "features", "transporte_publico": "features", "fuentes": "attributes"}
    assert con.execute("SELECT geometry_type_name FROM gpkg_geometry_columns WHERE table_name='transporte_publico'").fetchone()[0] == "GEOMETRY"
    blob = con.execute("SELECT geom FROM censo_por_ageb WHERE fid = 1").fetchone()[0]
    assert blob[:2] == b"GP"
    _, banderas, srs = struct.unpack("<BBi", blob[2:8])
    assert srs == 4326 and banderas == 0b11
    assert shapely.from_wkb(blob[8 + 32:]).geom_type == "Polygon"
    assert con.execute("SELECT count(*) FROM fuentes").fetchone()[0] >= 3


def test_shapefile_uno_por_tipo():
    import shapefile

    z = _zip(ex.exportar(CUERPO, "shp")[0])
    nombres = z.namelist()
    assert "censo_por_ageb.shp" in nombres and "censo_por_ageb.prj" in nombres
    # Líneas y puntos no caben en el mismo shapefile.
    assert {"transporte_publico_polyline.shp", "transporte_publico_point.shp"} <= set(nombres)
    r = shapefile.Reader(shp=io.BytesIO(z.read("censo_por_ageb.shp")), dbf=io.BytesIO(z.read("censo_por_ageb.dbf")),
                         shx=io.BytesIO(z.read("censo_por_ageb.shx")), encoding="utf-8")
    assert len(r) == 2 and r.record(0)["cvegeo"] == "1403900010010"


def test_parquet_con_metadatos_geoparquet():
    import pyarrow.parquet as pq

    z = _zip(ex.exportar(CUERPO, "parquet")[0])
    t = pq.read_table(io.BytesIO(z.read("censo_por_ageb.parquet")))
    geo = json.loads(t.schema.metadata[b"geo"])
    assert geo["primary_column"] == "geometry" and geo["columns"]["geometry"]["encoding"] == "WKB"
    assert set(geo["columns"]["geometry"]["geometry_types"]) == {"Polygon", "MultiPolygon"}
    assert "crs" not in geo["columns"]["geometry"]  # ausente = WGS 84; null sería desconocido
    assert t.column("valor").to_pylist() == [1200, None]
    assert shapely.from_wkb(t.column("geometry")[0].as_py()).geom_type == "Polygon"


def test_sql_postgis():
    sql = _zip(ex.exportar(CUERPO, "sql")[0]).read("mapo.sql").decode()
    assert 'CREATE TABLE "censo_por_ageb"' in sql and "geometry(Geometry, 4326)" in sql
    assert '"valor" bigint' in sql and '"cada_min" double precision' in sql
    assert "'=HYPERLINK(\"x\")'" in sql  # en SQL va tal cual, entre comillas
    assert "::geometry" in sql and sql.strip().endswith("COMMIT;")


def test_comillas_en_sql_no_rompen():
    cuerpo = {"tablas": [{"nombre": "x", "objetos": [{"properties": {"n": "O'Higgins'); DROP TABLE x;--"}, "geometry": None}]}]}
    sql = _zip(ex.exportar(cuerpo, "sql")[0]).read("mapo.sql").decode()
    assert "'O''Higgins''); DROP TABLE x;--'" in sql


@pytest.mark.parametrize("cuerpo, mensaje", [
    ({"tablas": []}, "no hay acetatos"),
    ({"tablas": [{"nombre": "x", "objetos": [{"properties": {}, "geometry": {"type": "Polygon", "coordinates": 3}}]}]}, "geometría inválida"),
    ({"tablas": [{"nombre": "x", "objetos": [{}] * (ex.MAX_OBJETOS + 1)}]}, "zona más chica"),
])
def test_rechaza(cuerpo, mensaje):
    with pytest.raises(ex.DescargaInvalida, match=mensaje):
        ex.exportar(cuerpo, "csv")


def test_endpoint():
    c = TestClient(app)
    r = c.post("/exportar", params={"formato": "gpkg"}, content=json.dumps(CUERPO))
    assert r.status_code == 200 and r.headers["x-extension"] == "gpkg"
    assert c.post("/exportar", params={"formato": "exe"}, content=json.dumps(CUERPO)).status_code == 422
    assert c.post("/exportar", params={"formato": "csv"}, content=b"no es json").status_code == 422
