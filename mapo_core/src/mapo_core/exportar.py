"""Descarga de datos de /mapa (docs/producto/descargas.md).

Recibe lo que está puesto en el plano, una tabla por acetato con sus objetos
GeoJSON tal como se dibujaron, y lo escribe en el formato pedido. Las fuentes de
cada tabla viajan siempre con los datos: en `LEEME.txt` dentro del zip, en la
hoja "fuentes" del XLSX o en la tabla `fuentes` del GeoPackage.

Sin pandas ni GDAL: la geometría pasa por shapely, el XLSX por openpyxl, el
Shapefile por pyshp, el Parquet por pyarrow y el GeoPackage se escribe con
sqlite3 siguiendo la especificación de la OGC (cabecera GP + WKB).
"""

from __future__ import annotations

import csv
import io
import json
import math
import re
import sqlite3
import struct
import tempfile
import unicodedata
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

import shapely
from shapely.geometry import mapping, shape

FORMATOS = {
    "csv": ("zip", "Tablas en CSV (UTF-8, coma), la geometría como WKT"),
    "tsv": ("zip", "Tablas en TSV (UTF-8, tabulador), la geometría como WKT"),
    "xlsx": ("xlsx", "Libro de Excel: una hoja por acetato y una de fuentes"),
    "geojson": ("zip", "Un GeoJSON por acetato (EPSG:4326)"),
    "gpkg": ("gpkg", "GeoPackage: una capa por acetato y la tabla de fuentes"),
    "shp": ("zip", "Shapefile, uno por acetato y tipo de geometría, en un zip"),
    "parquet": ("zip", "GeoParquet 1.1, uno por acetato (geometría WKB)"),
    "sql": ("zip", "SQL para PostGIS: CREATE TABLE e INSERT (EPSG:4326)"),
}

MAX_OBJETOS = 200_000
RESERVADAS = {"geometria", "geometria_wkt", "geom", "geometry", "fid", "mapo_fila"}
MAX_TABLAS = 30
XLSX_CELDA = 32_767


class DescargaInvalida(ValueError):
    pass


@dataclass
class Tabla:
    nombre: str
    titulo: str
    columnas: list[str]
    filas: list[list]
    geometrias: list  # shapely o None
    fuentes: list[str] = field(default_factory=list)


# ------------------------------------------------------------------ entrada

def _nombre(texto: str) -> str:
    """Nombre de tabla o columna sin acentos ni espacios: lo aceptan SQL, Excel y
    los SIG sin comillas."""
    sin = unicodedata.normalize("NFD", str(texto))
    sin = "".join(c for c in sin if unicodedata.category(c) != "Mn").lower()
    sin = re.sub(r"[^a-z0-9_]+", "_", sin).strip("_")
    if not sin or sin[0].isdigit():
        sin = f"t_{sin}"
    return sin[:60]


def _aplanar(props: dict, prefijo: str = "") -> dict:
    """Un nivel de anidado se vuelve `a_b`; listas y lo más hondo, JSON."""
    salida = {}
    for k, v in (props or {}).items():
        if str(k).startswith("_"):
            continue
        clave = f"{prefijo}{_nombre(k)}"
        if isinstance(v, dict) and not prefijo:
            salida.update(_aplanar(v, f"{clave}_"))
        elif isinstance(v, (dict, list)):
            salida[clave] = json.dumps(v, ensure_ascii=False)
        elif isinstance(v, float) and not math.isfinite(v):
            salida[clave] = None
        else:
            salida[clave] = v
    return salida


def leer(cuerpo: dict) -> tuple[list[Tabla], dict]:
    """Valida lo que manda Mapo y lo deja en tablas."""
    tablas_in = cuerpo.get("tablas")
    if not isinstance(tablas_in, list) or not tablas_in:
        raise DescargaInvalida("no hay acetatos con datos")
    if len(tablas_in) > MAX_TABLAS:
        raise DescargaInvalida(f"más de {MAX_TABLAS} tablas")
    total = 0
    tablas: list[Tabla] = []
    usados: set[str] = set()
    for t in tablas_in:
        objetos = t.get("objetos")
        if not isinstance(objetos, list):
            raise DescargaInvalida("una tabla sin objetos")
        total += len(objetos)
        if total > MAX_OBJETOS:
            raise DescargaInvalida(f"más de {MAX_OBJETOS:,} objetos: elige una zona más chica")
        nombre = base = _nombre(t.get("nombre") or "tabla")
        i = 2
        while nombre in usados:
            nombre, i = f"{base}_{i}", i + 1
        usados.add(nombre)
        planas, geoms = [], []
        for o in objetos:
            if not isinstance(o, dict):
                raise DescargaInvalida("un objeto que no es GeoJSON")
            planas.append(_aplanar(o.get("properties") or {}))
            g = o.get("geometry")
            try:
                geoms.append(shape(g) if g else None)
            except Exception as exc:  # GeoJSON roto: se dice cuál
                raise DescargaInvalida(f"geometría inválida en {nombre}: {exc}") from None
        # Lo que los formatos ya usan (la geometría, el id de fila) se renombra.
        for p in planas:
            for r in RESERVADAS & p.keys():
                p[f"{r}_dato"] = p.pop(r)
        columnas = list(dict.fromkeys(k for p in planas for k in p))
        tablas.append(Tabla(
            nombre=nombre, titulo=str(t.get("titulo") or nombre)[:200], columnas=columnas,
            filas=[[p.get(c) for c in columnas] for p in planas], geometrias=geoms,
            fuentes=[str(f)[:1000] for f in (t.get("fuentes") or [])][:20],
        ))
    meta = {k: str(cuerpo.get(k) or "")[:500] for k in ("titulo", "zona", "fecha", "enlace")}
    return tablas, meta


# ------------------------------------------------------------------ comunes

def leeme(tablas: list[Tabla], meta: dict) -> str:
    renglones = [
        meta.get("titulo") or "Datos de Mapo",
        "",
        f"Zona: {meta.get('zona') or 'sin nombre'}",
        f"Descargado el {meta.get('fecha') or ''} de {meta.get('enlace') or 'Mapo'}",
        "",
        "Coordenadas en grados (EPSG:4326, WGS 84). Lo que está en el plano al",
        "descargar, tal como se dibujó: los valores son los de cada fuente, sin",
        "combinar en un puntaje. Un valor vacío es un dato que la fuente no tiene.",
        "",
    ]
    for t in tablas:
        renglones.append(f"{t.nombre}: {t.titulo} ({len(t.filas):,} renglones)")
        renglones += [f"  - {f}" for f in t.fuentes] or ["  - sin fuente declarada"]
    renglones += ["", "Mapa base y nombres de lugares: © colaboradores de OpenStreetMap (ODbL 1.0)."]
    return "\n".join(renglones) + "\n"


def _wkt(g) -> str | None:
    return None if g is None else shapely.to_wkt(g, rounding_precision=7)


def _zip(archivos: dict[str, bytes]) -> bytes:
    salida = io.BytesIO()
    with zipfile.ZipFile(salida, "w", zipfile.ZIP_DEFLATED) as z:
        for nombre, datos in archivos.items():
            z.writestr(nombre, datos)
    return salida.getvalue()


def _celda(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    return "" if v is None else v


# ------------------------------------------------------------------ formatos

def _delimitado(tablas, meta, separador, ext) -> bytes:
    archivos = {"LEEME.txt": leeme(tablas, meta).encode()}
    for t in tablas:
        s = io.StringIO()
        w = csv.writer(s, delimiter=separador, lineterminator="\n")
        w.writerow([*t.columnas, "geometria_wkt"])
        for fila, g in zip(t.filas, t.geometrias, strict=True):
            w.writerow([*map(_celda, fila), _wkt(g) or ""])
        # Con BOM: Excel abre el UTF-8 sin romper los acentos.
        archivos[f"{t.nombre}.{ext}"] = ("﻿" + s.getvalue()).encode()
    return _zip(archivos)


def _xlsx(tablas, meta) -> bytes:
    from openpyxl import Workbook
    from openpyxl.styles import Font

    libro = Workbook()
    hoja = libro.active
    hoja.title = "fuentes"
    for r in leeme(tablas, meta).splitlines():
        hoja.append([r])
    hoja["A1"].font = Font(bold=True)
    for t in tablas:
        h = libro.create_sheet(t.nombre[:31])
        h.append([*t.columnas, "geometria_wkt"])
        for c in h[1]:
            c.font = Font(bold=True)
        for fila, g in zip(t.filas, t.geometrias, strict=True):
            wkt = _wkt(g)
            # Excel no guarda más de 32,767 caracteres en una celda.
            wkt = wkt if wkt is None or len(wkt) <= XLSX_CELDA else "(geometría demasiado grande para Excel: usa GeoPackage)"
            h.append([*fila, wkt])
        h.freeze_panes = "A2"
    salida = io.BytesIO()
    libro.save(salida)
    return salida.getvalue()


def texto_seguro(v):
    """Una celda que empieza con = + - @ la toma Excel como fórmula: se le
    antepone un apóstrofo (inyección de fórmulas en CSV y XLSX)."""
    if isinstance(v, str) and v[:1] in ("=", "+", "-", "@") and not _numero(v):
        return "'" + v
    return v


def _numero(v: str) -> bool:
    try:
        float(v)
        return True
    except ValueError:
        return False


def _geojson(tablas, meta) -> bytes:
    archivos = {"LEEME.txt": leeme(tablas, meta).encode()}
    for t in tablas:
        fc = {"type": "FeatureCollection", "name": t.nombre, "features": [
            {"type": "Feature", "properties": dict(zip(t.columnas, fila, strict=True)),
             "geometry": mapping(g) if g is not None else None}
            for fila, g in zip(t.filas, t.geometrias, strict=True)]}
        archivos[f"{t.nombre}.geojson"] = json.dumps(fc, ensure_ascii=False).encode()
    return _zip(archivos)


def _tipo_sql(valores) -> str:
    vistos = {type(v) for v in valores if v is not None}
    if vistos <= {bool} and vistos:
        return "boolean"
    if vistos <= {int} and vistos:
        return "bigint"
    if vistos <= {int, float} and vistos:
        return "double precision"
    return "text"


def _literal(v) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float)):
        return repr(v)
    return "'" + str(v).replace("'", "''") + "'"


def _sql(tablas, meta) -> bytes:
    partes = ["-- " + r for r in leeme(tablas, meta).splitlines()]
    partes += ["", "BEGIN;"]
    for t in tablas:
        tipos = [_tipo_sql([f[i] for f in t.filas]) for i in range(len(t.columnas))]
        cols = ",\n  ".join(f'"{c}" {tp}' for c, tp in zip(t.columnas, tipos, strict=True))
        partes += [f'CREATE TABLE "{t.nombre}" (\n  mapo_fila serial PRIMARY KEY,\n  {cols + "," if cols else ""}\n  geom geometry(Geometry, 4326)\n);',
                   f"COMMENT ON TABLE \"{t.nombre}\" IS {_literal(t.titulo + '. ' + ' '.join(t.fuentes))};"]
        nombres = ", ".join([*(f'"{c}"' for c in t.columnas), "geom"])
        for fila, g in zip(t.filas, t.geometrias, strict=True):
            geom = "NULL" if g is None else f"'{shapely.to_wkb(shapely.set_srid(g, 4326), hex=True, include_srid=True)}'::geometry"
            valores = ", ".join([*map(_literal, (_sql_valor(v, tp) for v, tp in zip(fila, tipos, strict=True))), geom])
            partes.append(f'INSERT INTO "{t.nombre}" ({nombres}) VALUES ({valores});')
        partes.append(f'CREATE INDEX ON "{t.nombre}" USING gist (geom);')
    partes.append("COMMIT;")
    return _zip({"LEEME.txt": leeme(tablas, meta).encode(), "mapo.sql": ("\n".join(partes) + "\n").encode()})


def _sql_valor(v, tipo):
    # Una columna de texto con algún número se guarda como texto: el número va entre comillas.
    return str(v) if tipo == "text" and v is not None and not isinstance(v, str) else v


def _parquet(tablas, meta) -> bytes:
    import pyarrow as pa
    import pyarrow.parquet as pq

    archivos = {"LEEME.txt": leeme(tablas, meta).encode()}
    for t in tablas:
        columnas = {}
        for i, c in enumerate(t.columnas):
            valores = [f[i] for f in t.filas]
            tipo = _tipo_sql(valores)
            if tipo == "text":
                valores = [None if v is None else str(v) for v in valores]
            columnas[c] = pa.array(valores, type={"boolean": pa.bool_(), "bigint": pa.int64(),
                                                   "double precision": pa.float64(), "text": pa.string()}[tipo])
        columnas["geometry"] = pa.array([None if g is None else shapely.to_wkb(g) for g in t.geometrias], type=pa.binary())
        presentes = [g for g in t.geometrias if g is not None]
        tipos = sorted({g.geom_type for g in presentes})
        geo = {"version": "1.1.0", "primary_column": "geometry", "columns": {"geometry": {
            # Sin "crs" es OGC:CRS84 (WGS 84, longitud primero); "crs": null sería "desconocido".
            "encoding": "WKB", "geometry_types": tipos,
            **({"bbox": list(shapely.total_bounds(presentes))} if presentes else {})}}}
        tabla = pa.table(columnas).replace_schema_metadata({
            "geo": json.dumps(geo), "mapo_fuentes": json.dumps(t.fuentes, ensure_ascii=False)})
        salida = io.BytesIO()
        pq.write_table(tabla, salida, compression="zstd")
        archivos[f"{t.nombre}.parquet"] = salida.getvalue()
    return _zip(archivos)


# Shapefile: un archivo por tipo de geometría (el formato no los mezcla) y
# nombres de campo de 10 caracteres como mucho; la equivalencia va en un CSV.
_SHP_TIPOS = {"Point": "POINT", "MultiPoint": "MULTIPOINT", "LineString": "POLYLINE",
              "MultiLineString": "POLYLINE", "Polygon": "POLYGON", "MultiPolygon": "POLYGON"}
_PRJ = ('GEOGCS["GCS_WGS_1984",DATUM["D_WGS_1984",SPHEROID["WGS_1984",6378137.0,298.257223563]],'
        'PRIMEM["Greenwich",0.0],UNIT["Degree",0.0174532925199433]]')


def _campos_shp(columnas: list[str]) -> list[str]:
    salida, usados = [], set()
    for c in columnas:
        base = c[:10]
        n, i = base, 1
        while n in usados:
            sufijo = str(i)
            n, i = base[: 10 - len(sufijo)] + sufijo, i + 1
        usados.add(n)
        salida.append(n)
    return salida


def _forma_shp(w, g) -> None:
    """pyshp por sus métodos: el anillo de fuera en sentido horario, los huecos al revés."""
    from shapely.geometry.polygon import orient

    t = g.geom_type
    if t == "Point":
        w.point(g.x, g.y)
    elif t == "MultiPoint":
        w.multipoint([(p.x, p.y) for p in g.geoms])
    elif t in ("LineString", "MultiLineString"):
        w.line([list(l.coords) for l in (g.geoms if t == "MultiLineString" else [g])])
    else:
        anillos = []
        for pol in (g.geoms if t == "MultiPolygon" else [g]):
            pol = orient(pol, sign=-1.0)
            anillos += [list(pol.exterior.coords), *(list(r.coords) for r in pol.interiors)]
        w.poly(anillos)


def _shp(tablas, meta) -> bytes:
    import shapefile

    archivos = {"LEEME.txt": leeme(tablas, meta).encode()}
    for t in tablas:
        campos = _campos_shp(t.columnas)
        if campos != t.columnas:
            archivos[f"{t.nombre}_campos.csv"] = ("campo,columna\n" + "".join(
                f"{a},{b}\n" for a, b in zip(campos, t.columnas, strict=True))).encode()
        tipos_sql = [_tipo_sql([f[i] for f in t.filas]) for i in range(len(t.columnas))]
        grupos: dict[str, list[int]] = {}
        for i, g in enumerate(t.geometrias):
            if g is not None and g.geom_type in _SHP_TIPOS:
                grupos.setdefault(_SHP_TIPOS[g.geom_type], []).append(i)
        for tipo, indices in grupos.items():
            nombre = t.nombre if len(grupos) == 1 else f"{t.nombre}_{tipo.lower()}"
            shp, shx, dbf = io.BytesIO(), io.BytesIO(), io.BytesIO()
            with shapefile.Writer(shp=shp, shx=shx, dbf=dbf, shapeType=getattr(shapefile, tipo), encoding="utf-8") as w:
                for campo, tp in zip(campos, tipos_sql, strict=True):
                    if tp in ("bigint",):
                        w.field(campo, "N", 18, 0)
                    elif tp == "double precision":
                        w.field(campo, "N", 24, 8)
                    elif tp == "boolean":
                        w.field(campo, "L")
                    else:
                        w.field(campo, "C", 254)
                for i in indices:
                    fila = [(_sql_valor(v, tp) if tp == "text" else v) for v, tp in zip(t.filas[i], tipos_sql, strict=True)]
                    w.record(*[(str(v)[:254] if isinstance(v, str) else v) for v in fila])
                    _forma_shp(w, t.geometrias[i])
            archivos[f"{nombre}.shp"] = shp.getvalue()
            archivos[f"{nombre}.shx"] = shx.getvalue()
            archivos[f"{nombre}.dbf"] = dbf.getvalue()
            archivos[f"{nombre}.prj"] = _PRJ.encode()
            archivos[f"{nombre}.cpg"] = b"UTF-8"
    return _zip(archivos)


# GeoPackage (OGC 12-128r18): tablas de sistema mínimas, una capa por acetato
# con su geometría como cabecera GP + WKB, y `fuentes` como tabla de atributos.
_GPKG_TIPOS = {"boolean": "BOOLEAN", "bigint": "INTEGER", "double precision": "DOUBLE", "text": "TEXT"}


def _gp(g) -> bytes | None:
    if g is None:
        return None
    if g.is_empty:
        return b"GP" + struct.pack("<BBi", 0, 0b00010001, 4326) + shapely.to_wkb(g)
    minx, miny, maxx, maxy = g.bounds
    # Bandera: little endian (1) + sobre xy (código 1 << 1).
    return b"GP" + struct.pack("<BBi4d", 0, 0b00000011, 4326, minx, maxx, miny, maxy) + shapely.to_wkb(g, byte_order=1)


def _gpkg(tablas, meta) -> bytes:
    with tempfile.TemporaryDirectory() as d:
        ruta = Path(d) / "mapo.gpkg"
        con = sqlite3.connect(ruta)
        try:
            con.execute("PRAGMA application_id = 0x47504B47")  # 'GPKG'
            con.execute("PRAGMA user_version = 10400")
            con.executescript("""
                CREATE TABLE gpkg_spatial_ref_sys (srs_name TEXT NOT NULL, srs_id INTEGER PRIMARY KEY,
                  organization TEXT NOT NULL, organization_coordsys_id INTEGER NOT NULL,
                  definition TEXT NOT NULL, description TEXT);
                CREATE TABLE gpkg_contents (table_name TEXT NOT NULL PRIMARY KEY, data_type TEXT NOT NULL,
                  identifier TEXT UNIQUE, description TEXT DEFAULT '', last_change DATETIME NOT NULL
                  DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')), min_x DOUBLE, min_y DOUBLE, max_x DOUBLE,
                  max_y DOUBLE, srs_id INTEGER);
                CREATE TABLE gpkg_geometry_columns (table_name TEXT NOT NULL, column_name TEXT NOT NULL,
                  geometry_type_name TEXT NOT NULL, srs_id INTEGER NOT NULL, z TINYINT NOT NULL,
                  m TINYINT NOT NULL, PRIMARY KEY (table_name, column_name));
            """)
            con.executemany("INSERT INTO gpkg_spatial_ref_sys VALUES (?,?,?,?,?,?)", [
                ("Undefined cartesian SRS", -1, "NONE", -1, "undefined", None),
                ("Undefined geographic SRS", 0, "NONE", 0, "undefined", None),
                ("WGS 84 geodetic", 4326, "EPSG", 4326, _PRJ.replace("GCS_WGS_1984", "WGS 84"), "longitud y latitud"),
            ])
            for t in tablas:
                tipos = [_tipo_sql([f[i] for f in t.filas]) for i in range(len(t.columnas))]
                cols = "".join(f', "{c}" {_GPKG_TIPOS[tp]}' for c, tp in zip(t.columnas, tipos, strict=True))
                con.execute(f'CREATE TABLE "{t.nombre}" (fid INTEGER PRIMARY KEY AUTOINCREMENT, geom GEOMETRY{cols})')
                marcadores = ",".join("?" * (len(t.columnas) + 1))
                nombres = "".join(', "' + c + '"' for c in t.columnas)
                con.executemany(
                    f'INSERT INTO "{t.nombre}" (geom{nombres}) VALUES ({marcadores})',
                    [[_gp(g), *(_sql_valor(v, tp) for v, tp in zip(fila, tipos, strict=True))]
                     for fila, g in zip(t.filas, t.geometrias, strict=True)])
                presentes = [g for g in t.geometrias if g is not None]
                caja = list(shapely.total_bounds(presentes)) if presentes else [None] * 4
                tipos_geo = {g.geom_type.upper() for g in presentes}
                con.execute("INSERT INTO gpkg_contents (table_name, data_type, identifier, description, min_x, min_y, max_x, max_y, srs_id)"
                            " VALUES (?, 'features', ?, ?, ?, ?, ?, ?, 4326)",
                            (t.nombre, t.titulo, " ".join(t.fuentes), *caja))
                con.execute("INSERT INTO gpkg_geometry_columns VALUES (?, 'geom', ?, 4326, 0, 0)",
                            (t.nombre, tipos_geo.pop() if len(tipos_geo) == 1 else "GEOMETRY"))
            con.execute("CREATE TABLE fuentes (tabla TEXT, fuente TEXT)")
            con.executemany("INSERT INTO fuentes VALUES (?, ?)", [(t.nombre, f) for t in tablas for f in t.fuentes])
            con.execute("INSERT INTO fuentes VALUES ('(mapa base)', 'Nombres de lugares: © colaboradores de OpenStreetMap (ODbL 1.0)')")
            con.execute("INSERT INTO gpkg_contents (table_name, data_type, identifier, description) VALUES ('fuentes', 'attributes', 'fuentes', ?)",
                        (leeme(tablas, meta),))
            con.commit()
        finally:
            con.close()
        return ruta.read_bytes()


_ESCRITORES = {
    "csv": lambda t, m: _delimitado(t, m, ",", "csv"),
    "tsv": lambda t, m: _delimitado(t, m, "\t", "tsv"),
    "xlsx": _xlsx, "geojson": _geojson, "gpkg": _gpkg, "shp": _shp, "parquet": _parquet, "sql": _sql,
}


def exportar(cuerpo: dict, formato: str) -> tuple[bytes, str]:
    """Regresa los bytes y la extensión del archivo."""
    if formato not in FORMATOS:
        raise DescargaInvalida(f"formato desconocido: {formato}")
    tablas, meta = leer(cuerpo)
    # En CSV, TSV y XLSX lo de texto también se protege contra fórmulas.
    if formato in ("csv", "tsv", "xlsx"):
        for t in tablas:
            t.filas = [[texto_seguro(v) for v in f] for f in t.filas]
    return _ESCRITORES[formato](tablas, meta), FORMATOS[formato][0]
