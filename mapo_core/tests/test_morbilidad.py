import pytest

from mapo_core import crudos, morbilidad

ENCABEZADO = "anio,clave,enfermedad,cve_ent,grupo_edad,incidencia,nota\n"


def _csv(tmp_path, renglones):
    ruta = tmp_path / morbilidad.ARCHIVO
    ruta.parent.mkdir(parents=True)
    ruta.write_text(ENCABEZADO + "".join(renglones), encoding="utf-8")


def test_sin_notificacion_queda_nulo_con_nota(tmp_path):
    renglones = [f"2012,009,Intoxicación alimentaria bacteriana (A05),{e:02d},total,12.5,\n" for e in range(0, 33)]
    renglones[23] = "2012,009,Intoxicación alimentaria bacteriana (A05),23,total,,sin notificación\n"
    _csv(tmp_path, renglones)
    qroo = next(f for f in morbilidad.leer(tmp_path) if f[3] == "23")
    assert qroo[5] is None and qroo[6] == "sin notificación"


def test_faltan_estados_no_carga(tmp_path):
    _csv(tmp_path, [f"2024,008,Infecciones,{e:02d},total,1.0,\n" for e in range(0, 20)])
    with pytest.raises(crudos.CrudoFaltante, match="20 claves"):
        morbilidad.leer(tmp_path)
