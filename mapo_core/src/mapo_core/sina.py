"""Tablas del SINA de Conagua bajadas a mano (Incapsula bloquea a los programas): agua
renovable por estado, grado de presión, unidades de riego y precipitación por región
hidrológica, disponibilidad por cuenca, distritos de temporal tecnificado, cloración por
municipio y emergencias hidroecológicas. Ver docs/fuentes/sina.md.

Todo en una tabla larga (`fuente_sina`): tema, nivel (nacional, estado, rha, cuenca,
distrito, municipio), clave, nombre, año, variable y valor; lo que no es número va en
`atributos`. Los municipios de cloración y emergencias vienen por nombre y se empatan
con el catálogo del CNGMD (`declaratorias.empatar`); lo que no empata queda sin clave.
La disponibilidad por acuífero no se carga: es la publicación del DOF del 2023-11-09
que ya está en `fuente_acuiferos`.

Se carga con `cli ambiental --fuente sina` y la carpeta de crudos completa (`--crudos /crudos`).
"""

from __future__ import annotations

import re
import unicodedata
from pathlib import Path

from mapo_core import crudos as c
from mapo_core import declaratorias

CARPETA = "ambiental/agua/sina"
# (patrón, tema, nivel, columna de clave, columna de nombre, de dónde sale el año)
TABLAS = (
    ("Agua_Renovable_EntidadFederativa_*.xlsx", "agua_renovable", "estado",
     "Clave Entidad Federativa", "Entidad Federativa", "Año"),
    ("Grado_de_Presion_*.xlsx", "grado_presion", "rha", "Región Hidrológico-Administrativa",
     "Región Hidrológico-Administrativa", "archivo"),
    ("Unidades_de_Riego_*.xlsx", "unidades_riego", "rha", "RHA", "RHA", "archivo"),
    ("DistritosTT_*.xlsx", "temporal_tecnificado", "distrito", "DTT", "DTT", "archivo"),
    ("disponibilidad_cuencas.xlsx", "disponibilidad_cuenca", "cuenca", "Clave Cuenca", "Nombre de la Cuenca", None),
    ("precipitacion_rha_*.xlsx", "precipitacion", "rha", "Clave RHA", "RHA", "Periodo"),
    ("precipitacion_normal_rha_1991-2020.xlsx", "precipitacion_normal", "rha", "Clave RHA", "RHA", None),
    ("precipitacion_normal_estado_1991-2020.xlsx", "precipitacion_normal", "estado", "Estado", "Estado", None),
)


def variable(encabezado: str) -> str:
    """'Agua Renovable (hm³/año)' -> 'agua_renovable_hm3_ano'."""
    t = unicodedata.normalize("NFKD", str(encabezado)).encode("ascii", "ignore").decode().lower()
    return "_".join(re.findall(r"[a-z0-9]+", t))


def _filas(ruta: Path) -> list[dict]:
    """Los renglones como dict por encabezado (el primer renglón que trae 'N.P.' o años)."""
    filas = [r for r in c.xlsx_filas(ruta) if r and any(x is not None for x in r)]
    encabezado = [str(x).strip() if x is not None else "" for x in filas[0]]
    return [dict(zip(encabezado, r)) for r in filas[1:]]


def _anio(origen: str | None, fila: dict, ruta: Path) -> int | None:
    if origen == "archivo":
        anios = re.findall(r"(20\d{2})", ruta.stem)
        return int(anios[-1]) if anios else None  # ciclo 2018-2019: el año en que termina
    if origen and re.fullmatch(r"\d{4}", str(fila.get(origen) or "").strip()):
        return int(str(fila[origen]).strip())
    return None


def leer_tablas(crudos: Path):
    for patron, tema, nivel, col_clave, col_nombre, origen_anio in TABLAS:
        archivos = sorted((crudos / CARPETA).glob(patron))
        if not archivos:
            raise c.CrudoFaltante(f"falta {patron} en {CARPETA}")
        for ruta in archivos:
            for fila in _filas(ruta):
                clave, nombre = c.texto(fila.get(col_clave)), c.texto(fila.get(col_nombre))
                # El renglón nacional de precipitación trae "Nacional" en la clave.
                nivel_fila = "nacional" if "Nacional" in (clave, nombre) else nivel
                anio = _anio(origen_anio, fila, ruta)
                extras = {k: v for k, v in fila.items()
                          if k not in ("N.P.", col_clave, col_nombre, origen_anio) and c.numero(v) is None and c.texto(v)}
                for k, v in fila.items():
                    if k in ("N.P.", col_clave, col_nombre, origen_anio, "") or c.numero(v) is None:
                        continue
                    yield [tema, nivel_fila, clave, nombre, anio, variable(k), c.numero(v), c.jsonb(extras)]


def leer_municipales(crudos: Path):
    """Cloración (eficiencia de 2010 y 2023 por municipio) y emergencias hidroecológicas."""
    estados, municipios = declaratorias.catalogo(crudos)
    for ruta in sorted((crudos / CARPETA / "cloracion").glob("Eficiencias_por_Municipio_*.xlsx")):
        estado = re.sub(r"^Eficiencias_por_Municipio_|_\d{4}$", "", ruta.stem)
        cve_ent = declaratorias.clave_estado(estado, estados)
        for fila in _filas(ruta):
            nombre = c.texto(fila.get("Municipio"))
            if not nombre or cve_ent is None:
                continue
            cve_mun = declaratorias.empatar(nombre, municipios.get(cve_ent, {}))[0][0]
            for anio in ("2010", "2023"):
                if c.numero(fila.get(anio)) is not None:
                    yield ["cloracion", "municipio", cve_ent + cve_mun if cve_mun else None, nombre, int(anio),
                           "eficiencia_cloracion_pct", c.numero(fila[anio]), c.jsonb({"estado": estado})]
    for fila in _filas(c.ruta(crudos, CARPETA + "/EmergenciasHidroecologicas.xlsx")):
        cve_ent = declaratorias.clave_estado(c.texto(fila.get("Estado")) or "", estados)
        nombre = c.texto(fila.get("Municipio")) or ""
        cve_mun = declaratorias.empatar(nombre, municipios.get(cve_ent, {}))[0][0] if cve_ent else None
        extras = {k: v for k, v in fila.items() if k != "N.P." and v is not None}
        # El SINA pone municipios mexiquenses (Toluca, Ecatepec...) bajo "Ciudad de México".
        if cve_ent == "09" and cve_mun is None:
            cve_mun = declaratorias.empatar(nombre, municipios.get("15", {}))[0][0]
            if cve_mun:
                cve_ent, extras["estado_corregido"] = "15", "México (el SINA dice Ciudad de México)"
        fecha = str(fila.get("Fecha de Inicio") or "")
        yield ["emergencia_hidroecologica", "municipio", cve_ent + cve_mun if cve_ent and cve_mun else None,
               nombre, int(fecha[:4]) if fecha[:4].isdigit() else None, "evento", None, c.jsonb(extras)]


async def cargar(crudos: Path) -> dict:
    filas = [*leer_tablas(crudos), *leer_municipales(crudos)]
    n = await c.reemplazar("fuente_sina", ["tema", "nivel", "clave", "nombre", "anio", "variable", "valor",
                                           "atributos"], filas)
    por: dict[str, int] = {}
    for f in filas:
        por[f[0]] = por.get(f[0], 0) + 1
    sin_clave = sorted({f[3] for f in filas if f[1] == "municipio" and f[2] is None})
    return {"renglones": n, "por_tema": por, "municipios_sin_empatar": sin_clave}
