import csv
import io
import zipfile

import pytest

from mapo_core import cngmd

MUNICIPIOS = [(f"{e:02d}", f"{m:03d}") for e in range(1, 33) for m in range(1, 77)]  # 2,432


def _zips(carpeta, celda=lambda ent, mun, columna: "10", sin=()):
    """Un zip por tema de `cngmd.GOBIERNO`, con todas sus tablas y columnas."""
    por_tema: dict[str, dict[str, list[str]]] = {}
    for tema, tabla, columna, _v, _c in cngmd.GOBIERNO:
        por_tema.setdefault(tema, {}).setdefault(tabla, []).append(columna)
    for tema, tablas in por_tema.items():
        if tema in sin:
            continue
        with zipfile.ZipFile(carpeta / f"conjunto_de_datos_{tema}_cngmd2025_csv.zip", "w") as z:
            for tabla, columnas in tablas.items():
                texto = io.StringIO()
                w = csv.writer(texto)
                w.writerow(["cvegeo", "cve_ent", "cve_mun", *columnas])
                for ent, mun in MUNICIPIOS:
                    w.writerow([ent + mun, ent, mun, *(celda(ent, mun, c) for c in columnas)])
                z.writestr(f"conjunto_de_datos/{tabla}_cngmd2025.csv", texto.getvalue())


def _celda(ent, mun, columna):
    if (ent, mun) == ("14", "039"):
        return {"totalca1": "485584", "totalpo1": "NSS", "autorimp_a": "2", "rensnn1": "9"}.get(columna, "7")
    return "1" if columna in ("autorimp_a", "rensnn1") else "10"


def test_cifra_en_valor_y_estatus_o_catalogo_en_respuesta(tmp_path):
    _zips(tmp_path, _celda)
    filas = cngmd.leer_gobierno(tmp_path)
    gdl = {f["variable"]: (f["valor"], f["respuesta"]) for f in filas if (f["cve_ent"], f["cve_mun"]) == ("14", "039")}
    assert gdl["predios_padron"] == (485584.0, None)
    # NSS es "sin elementos para responder", no cero.
    assert gdl["valor_catastral_pct"] == (None, "sin elementos para responder")
    assert gdl["predial_cobra"] == (None, "el estado")
    assert gdl["actualizacion_masiva"] == (None, "no se sabe")
    assert len(filas) == len(MUNICIPIOS) * len(cngmd.GOBIERNO)


def test_sin_un_zip_no_carga(tmp_path):
    _zips(tmp_path, sin=("recu_huma",))
    with pytest.raises(cngmd.ArchivoInvalido, match="recu_huma"):
        cngmd.leer_gobierno(tmp_path)


def test_cifra_ilegible_no_carga(tmp_path):
    _zips(tmp_path, lambda e, m, c: "mucho" if c == "sexostt" else "1")
    with pytest.raises(cngmd.ArchivoInvalido, match="mucho"):
        cngmd.leer_gobierno(tmp_path)


def test_predial_que_no_cuadra_con_su_porcentaje():
    def d(p, r, pct):
        return {"predial_programado": {"valor": p}, "predial_recaudado": {"valor": r},
                "predial_recaudacion_pct": {"valor": pct}}
    assert cngmd.predial_no_cuadra(d(11_083_761_721, 106_189_409, 96))  # Nicolás Romero
    assert not cngmd.predial_no_cuadra(d(2_028_656_610, 1_874_164_290, 92))  # Zapopan
    assert not cngmd.predial_no_cuadra(d(None, 5, 90))
