"""Aviso de tamaño (30a): ningún .py pasa de 500 líneas salvo los de
`tamano_excepciones.txt`, y esos no pueden crecer. La lista solo se achica.
Criterio en docs/desarrollo.md, "Avisos de tamaño y complejidad"."""

from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
UMBRAL = 500


def _lineas(ruta: Path) -> int:
    return len(ruta.read_text(encoding="utf-8").splitlines())


def _excepciones() -> dict[str, int]:
    lista = {}
    for linea in (RAIZ / "tests" / "tamano_excepciones.txt").read_text(encoding="utf-8").splitlines():
        if linea.strip() and not linea.startswith("#"):
            n, ruta = linea.split()
            lista[ruta] = int(n)
    return lista


def test_ningun_archivo_pasa_del_umbral_ni_crece():
    lista = _excepciones()
    archivos = [p for carpeta in ("src", "tests") for p in (RAIZ / carpeta).rglob("*.py")]
    errores = [
        f"{p.relative_to(RAIZ).as_posix()}: {n} líneas (tope {tope})"
        for p in archivos
        if (n := _lineas(p)) > (tope := lista.get(p.relative_to(RAIZ).as_posix(), UMBRAL))
    ]
    sobran = [
        f"{ruta} ya no pasa del umbral: bórralo de tamano_excepciones.txt"
        for ruta in lista
        if not (RAIZ / ruta).exists() or _lineas(RAIZ / ruta) <= UMBRAL
    ]
    assert errores + sobran == []
