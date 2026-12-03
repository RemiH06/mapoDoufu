"""Declaratorias de emergencia (2018 en adelante) y de desastre (2019 en adelante) de la
Coordinación Nacional de Protección Civil, con los municipios que cubre cada una. Ver
docs/fuentes/declaratorias.md.

Los dos CSV se bajan a mano de datos.gob.mx (bloquea a los programas) a
`<crudos>/ambiental/riesgo/declaratorias/`. Los municipios vienen por nombre en una sola
celda ("Las Choapas; Acayucan; ... y Tlaco-talpan"): se separan y se empatan contra el
catálogo nacional de municipios del CNGMD 2025, que trae los 2,478 (en Mapo solo hay
polígonos de 10 estados). Lo que no empata se guarda con su nombre y clave nula.

Se carga con `cli ambiental --fuente declaratorias` y la carpeta de crudos completa
(`--crudos /crudos`): usa `ambiental/` y `municipales/`.
"""

from __future__ import annotations

import csv
import datetime as dt
import difflib
import io
import re
import zipfile
from pathlib import Path

from mapo_core import crudos as c

CARPETA = "ambiental/riesgo/declaratorias"
CATALOGO = "municipales/cngmd2025/conjunto_de_datos_aplicabilidad_m1s1_cngmd2025_csv.zip"
ARCHIVOS = {"emergencia": "declaratorias_emergencia_*.csv", "desastre": "declaratorias_desastre_*.csv"}


# Parecido mínimo para empatar un nombre mal escrito ("Puerta Vallarta", "lturbide").
PARECIDO = 0.88


# Nombres que el catálogo 2025 no tiene así, comprobados uno por uno: homónimos de
# Oaxaca que se distinguen por distrito, municipios renombrados, y Tezoatlán, cuyo
# nombre oficial lleva una coma y "y Luna" (la celda se parte en dos piezas).
EQUIVALENCIAS = {
    "20": {"SAN JUAN MIXTEPEC DTO 08": "208", "SAN JUAN MIXTEPEC DTO 26": "209",
           "SAN PEDRO MIXTEPEC DTO 22": "318", "SAN PEDRO MIXTEPEC DTO 26": "319",
           "VILLA DE TUTUTEPEC DE MELCHOR OCAMPO": "334",
           "HEROICA VILLA DE TEZOATLAN DE SEGURA": "549", "LUNA": "549"},
    "23": {"SOLIDARIDAD": "008"},  # hoy Playa del Carmen
}


def llave(nombre: str) -> str:
    """Sin acentos, mayúsculas y sin puntuación; "Distrito 22" y "-Dto. 22-" igual."""
    n = re.sub(r"\bDISTRITO\b", "DTO", c.normalizar(nombre))
    return " ".join(re.sub(r"[^A-Z0-9 ]", " ", n).split())


def catalogo(crudos: Path) -> tuple[dict[str, str], dict[str, dict[str, str]]]:
    """(estado normalizado -> cve_ent, cve_ent -> {municipio normalizado -> cve_mun})."""
    with zipfile.ZipFile(c.ruta(crudos, CATALOGO)) as z:
        nombre = next(n for n in z.namelist() if n.endswith("catalogos/cve_mun_cngmd2025.csv"))
        filas = list(csv.DictReader(io.StringIO(z.read(nombre).decode("utf-8-sig"))))
    estados = {c.normalizar(f["nom_ent"]): f["cve_ent"] for f in filas}
    municipios: dict[str, dict[str, str]] = {}
    repetidos: set[tuple[str, str]] = set()
    for f in filas:
        k = llave(f["nom_mun"])
        if k in municipios.setdefault(f["cve_ent"], {}):
            repetidos.add((f["cve_ent"], k))
        municipios[f["cve_ent"]][k] = f["cve_mun"]
    for ent, k in repetidos:  # homónimos: por nombre solo no se sabe cuál
        del municipios[ent][k]
    for ent, equivalencias in EQUIVALENCIAS.items():
        municipios[ent].update(equivalencias)
    return estados, municipios


def clave_estado(nombre: str, estados: dict[str, str]) -> str | None:
    """'Veracruz' es 'Veracruz de Ignacio de la Llave'; 'Estado de México', 'México'."""
    n = c.normalizar(nombre).removeprefix("ESTADO DE ")
    if n in estados:
        return estados[n]
    return next((k for e, k in estados.items() if e.startswith(n + " ")), None)


def piezas(texto: str) -> list[str]:
    """Los nombres de una celda: separados por ';' o ',', el último con 'y'."""
    salida = []
    for parte in re.split(r"[;,]", texto.replace("\n", " ")):
        parte = re.sub(r"^\s*y\s+", "", parte).strip(" .")
        if parte:
            salida.append(parte)
    return salida


def empatar(nombre: str, municipios: dict[str, str]) -> list[tuple[str | None, str, str | None]]:
    """[(cve_mun o None, nombre, cómo)]. En orden: exacto sin puntuación; sin el guion de
    un corte de palabra ("Tlalix-coyan"); el único del estado que empieza con el nombre o
    lo contiene ("Cintalapa" de Figueroa, "Heroica Ciudad de Juchitán de Zaragoza"); el
    único parecido en 0.88 o más (errores de captura); y si nada, partido en " y "."""
    for intento in (nombre, nombre.replace("-", "")):
        if (cve := municipios.get(llave(intento))) is not None:
            return [(cve, nombre, "exacto")]
    k = llave(nombre)
    if len(k) >= 5:
        contiene = [v for n, v in municipios.items() if n.startswith(k + " ") or n.endswith(" " + k)]
        if len(contiene) == 1:
            return [(contiene[0], nombre, "parcial")]
    parecidos = difflib.get_close_matches(k, list(municipios), n=2, cutoff=PARECIDO)
    if len(parecidos) == 1 or (len(parecidos) == 2 and difflib.SequenceMatcher(None, k, parecidos[0]).ratio()
                               - difflib.SequenceMatcher(None, k, parecidos[1]).ratio() > 0.05):
        return [(municipios[parecidos[0]], nombre, "aproximado")]
    partes = re.split(r"\s+y\s+", nombre)
    if len(partes) > 1:
        return [m for p in partes for m in empatar(p, municipios)]
    return [(None, nombre, None)]


def _fecha(texto: str) -> dt.date | None:
    try:
        return dt.date.fromisoformat(texto.strip()[:10])
    except ValueError:
        return None


def anio(r: dict) -> int:
    """El año del evento. La emergencia 183 (Oaxaca) trae "Oaxaca de Juárez" en la columna
    del año: se toma del boletín (BDE-006-2022) o de la fecha del boletín (03-jun-22)."""
    texto = r.get("anio") or r.get("anio_ocurrencia_evento") or ""
    if re.fullmatch(r"\d{4}(\.0)?", texto.strip()):
        return int(float(texto))
    for campo, patron, siglo in (("boletin_prensa", r"(\d{4})$", 0), ("fecha_emision_boletin_prensa", r"-(\d{2})$", 2000)):
        if m := re.search(patron, (r.get(campo) or "").strip()):
            return siglo + int(m.group(1))
    raise c.CrudoFaltante(f"declaratoria {r.get('no')}: sin año legible ({texto!r})")


def leer(crudos: Path) -> tuple[list[list], list[list]]:
    estados, municipios = catalogo(crudos)
    declaratorias, cubiertos = [], []
    for tipo, patron in ARCHIVOS.items():
        archivos = sorted((crudos / CARPETA).glob(patron))
        if not archivos:
            raise c.CrudoFaltante(f"falta {patron} en {CARPETA}")
        with open(archivos[-1], encoding="utf-8-sig", newline="") as f:
            for r in csv.DictReader(f):
                cve_ent = clave_estado(r["entidad_federativa"], estados)
                if cve_ent is None:  # el renglón final de "sin dato"
                    continue
                ident = f"{tipo}-{int(float(r['no']))}"
                texto = r["nombre_municipios_corroborados"]
                declaratorias.append([
                    ident, tipo, cve_ent, anio(r), c.texto(r["tipo_fenomeno"]),
                    c.texto(r.get("evento") or r.get("amenaza_natural")), texto,
                    c.numero(r["numero_municipios_corroborados"]),
                    _fecha(r.get("fecha_publicacion_dof") or r.get("fecha_publicacion_declaratoria_dof") or ""),
                    c.texto(r["publicacion_dof"]), c.numero(r.get("poblacion_afectada")),
                    c.numero(r.get("costo_total_declaratoria"))])
                vistos = set()
                for pieza in piezas(texto):
                    for cve_mun, nombre, como in empatar(pieza, municipios.get(cve_ent, {})):
                        if (cve_mun or nombre) not in vistos:
                            vistos.add(cve_mun or nombre)
                            cubiertos.append([ident, cve_ent, cve_mun, nombre, como])
    return declaratorias, cubiertos


async def cargar(crudos: Path) -> dict:
    declaratorias, cubiertos = leer(crudos)
    n = await c.reemplazar("fuente_declaratorias", [
        "id", "tipo", "cve_ent", "anio", "fenomeno", "evento", "municipios_texto", "municipios_declarados",
        "fecha_dof", "dof", "poblacion_afectada", "costo_total"], declaratorias)
    m = await c.reemplazar("fuente_declaratorias_municipios", ["id", "cve_ent", "cve_mun", "nombre", "empate"],
                           cubiertos)
    por_id: dict[str, int] = {}
    for f in cubiertos:
        if f[2]:
            por_id[f[0]] = por_id.get(f[0], 0) + 1
    no_cuadran = [d[0] for d in declaratorias if d[7] is not None and por_id.get(d[0], 0) != d[7]]
    empates: dict[str, int] = {}
    for f in cubiertos:
        empates[f[4] or "sin empatar"] = empates.get(f[4] or "sin empatar", 0) + 1
    return {"declaratorias": n, "municipios": m, "empates": empates,
            "sin_empatar": [f[3] for f in cubiertos if f[2] is None],
            "aproximados": [f[3] for f in cubiertos if f[4] == "aproximado"],
            "no_cuadra_el_numero": len(no_cuadran)}
