import csv

from mapo_core import sep_escuelas

COLUMNAS = ["cv_cct", "c_nombre", "c_tipo", "inmueble_c_nom_mun", "inmueble_c_nom_loc", "inmueble_c_nom_ambito",
            "inmueble_latitud", "inmueble_longitud", "sostenimiento_c_control", "c_turno_01", "c_turno_02",
            "c_turno_03", "tiponivelsub_c_servicion1", "tiponivelsub_c_servicion2", "tiponivelsub_c_servicion3"]


def _catalogo(tmp_path, filas):
    ruta = tmp_path / sep_escuelas.ARCHIVO
    ruta.parent.mkdir(parents=True)
    with open(ruta, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, COLUMNAS)
        w.writeheader()
        w.writerows(filas)


def _fila(**cambios):
    base = {"cv_cct": "14DPR0001X", "c_nombre": "Benito Juárez", "c_tipo": "escuela", "inmueble_c_nom_mun": "Mezquitic",
            "inmueble_c_nom_loc": "Nueva Colonia", "inmueble_c_nom_ambito": "rural", "inmueble_latitud": "22.38",
            "inmueble_longitud": "-103.72", "sostenimiento_c_control": "público", "c_turno_01": "matutino",
            "c_turno_02": "vespertino", "c_turno_03": "sin dato", "tiponivelsub_c_servicion1": "básica",
            "tiponivelsub_c_servicion2": "primaria", "tiponivelsub_c_servicion3": "indígena"}
    return {**base, **cambios}


def test_nivel_turnos_y_punto(tmp_path):
    _catalogo(tmp_path, [
        _fila(),
        _fila(cv_cct="14EBH0001A", tiponivelsub_c_servicion1="media superior", tiponivelsub_c_servicion2="media superior",
              c_turno_02="sin dato", inmueble_latitud="0", inmueble_longitud="0"),
    ])
    primaria, bachillerato = list(sep_escuelas.leer(tmp_path))
    assert primaria[2] == "14" and primaria[8] == "primaria" and primaria[10] == 2 and primaria[11] is not None
    assert bachillerato[8] == "media superior" and bachillerato[10] == 1
    assert bachillerato[11] is None  # coordenada 0,0: fuera de México, sin punto


def test_sin_nivel_queda_nulo(tmp_path):
    _catalogo(tmp_path, [_fila(c_tipo="supervision de zona de educacion", tiponivelsub_c_servicion1="sin dato",
                               tiponivelsub_c_servicion2="sin dato")])
    (fila,) = list(sep_escuelas.leer(tmp_path))
    assert fila[8] is None
