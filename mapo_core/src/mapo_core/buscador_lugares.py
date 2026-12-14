"""Los lugares que nombra una pregunta además de los municipios (sesión 60,
docs/producto/buscador.md): otro estado, una metrópoli o una colonia.

El estado y la metrópoli salen de listas fijas; la colonia se busca en la base por su
nombre entero. Un nombre que tienen varias colonias no se elige: se ofrecen todas."""

from __future__ import annotations

import re
from functools import cache

from mapo_core import zona
from mapo_core.perfil import filas_de
from mapo_core.rubros import normalizar

ESTADOS = {
    "01": "aguascalientes", "02": "baja california", "03": "baja california sur", "04": "campeche",
    "05": "coahuila", "06": "colima", "07": "chiapas", "08": "chihuahua", "09": "ciudad de mexico|cdmx",
    "10": "durango", "11": "guanajuato", "12": "guerrero", "13": "hidalgo", "14": "jalisco",
    "15": "estado de mexico|edomex|edo mex", "16": "michoacan", "17": "morelos", "18": "nayarit", "19": "nuevo leon",
    "20": "oaxaca", "21": "puebla", "22": "queretaro", "23": "quintana roo", "24": "san luis potosi", "25": "sinaloa",
    "26": "sonora", "27": "tabasco", "28": "tamaulipas", "29": "tlaxcala", "30": "veracruz", "31": "yucatan",
    "32": "zacatecas",
}  # fmt: skip
# "Morelos" o "Hidalgo" también son calles y apellidos: solo cuentan si la frase los usa de lugar.
_DE_LUGAR = r"\b(?:en|de|del|es|esta|todo|estado de|sobre)\s+"
_SIGLAS = {"zmg": "14.1.01", "amg": "14.1.01", "zmm": "19.1.01", "zmvm": "09.1.01", "zmcm": "09.1.01"}


def estado(texto: str) -> tuple[int, int, str] | None:
    """(inicio, fin, cve_ent) del estado que nombra. El nombre más largo gana: "baja
    california sur" no es "baja california"."""
    mejores = []
    for cve, nombres in ESTADOS.items():
        for m in re.finditer(_DE_LUGAR + rf"({nombres})\b", texto):
            mejores.append((m.start(1), m.end(1), cve))
    return max(mejores, key=lambda e: e[1] - e[0], default=None)


@cache
def _metropolis() -> list[tuple[str, dict]]:
    """(nombre sin "Zona metropolitana de", metrópoli), los largos primero. Una de dos
    nombres ("Puebla-Tlaxcala") también responde por el primero."""
    salida = []
    for m in zona.leer_metropolis():
        corto = re.sub(r"^(?:zona metropolitana|zona conurbada|metropoli municipal) de ", "", normalizar(m["nombre"]))
        salida.append((corto, m))
        if "-" in m["nombre"]:
            salida.append((normalizar(m["nombre"].split("-")[0]).split(" de ", 1)[-1], m))
        if m["clave"] == _SIGLAS["zmvm"]:
            salida.append(("valle de mexico", m))
    return sorted(salida, key=lambda x: -len(x[0]))


def metropoli(texto: str) -> tuple[int, int, dict] | None:
    if m := re.search(r"\b(" + "|".join(_SIGLAS) + r")\b", texto):
        clave = _SIGLAS[m[1]]
        return m.start(), m.end(), next(x for _, x in _metropolis() if x["clave"] == clave)
    if not (m := re.search(r"\b(?:(?:zona|area) (?:metropolitana|conurbada)|zm) (?:de |del )?", texto)):
        return None
    resto = texto[m.end() :]
    for nombre, metro in _metropolis():
        if hit := re.match(re.escape(nombre) + r"\b", resto):
            return m.start(), m.end() + hit.end(), metro
    return None


# --- Colonias ----------------------------------------------------------------

MAX_OPCIONES = 12
_DICE_COLONIA = r"\b(?:colonia|col|fraccionamiento|fracc|barrio)\s+(?:de\s+)?"
# Palabras que cierran un nombre: lo que sigue ya es del municipio o de otra cosa.
_CIERRE = r"#|\b(?:a|y|que|hay|tiene|con|para|o)\b"


def nombres_posibles(texto: str) -> tuple[list[tuple[int, int, str]], bool]:
    """(pedazos que podrían ser el nombre de una colonia con su lugar en el texto, si la
    pregunta dice "colonia"). Sin decirlo, solo lo que cierra la frase después de "en",
    "de" o "es": "¿cuántas cafeterías hay en Chapalita?"."""
    dichas = list(re.finditer(_DICE_COLONIA, texto))
    inicios = [m.end() for m in dichas] or [
        m.end() for m in re.finditer(r"\b(?:en|de|es|esta|sobre)\s+(?:la |el |los |las )?", texto)
    ]
    salida = []
    for inicio in inicios:
        resto = re.split(_CIERRE, texto[inicio:])[0]
        palabras = list(re.finditer(r"\S+", resto))[:7]
        for k in range(len(palabras), 0, -1):
            fin = palabras[k - 1].end()
            # Sin decir "colonia" el nombre llega hasta el final de la frase.
            if fin >= 4 and (dichas or k == len(palabras)):
                salida.append((inicio, inicio + fin, resto[:fin].strip()))
    return salida, bool(dichas)


async def buscar_colonias(pool, cve_ent: str, cve_muns: list[str], nombres: list[str]) -> list[dict]:
    """Las colonias que se llaman exactamente así, por su nombre sin signos, en los
    municipios nombrados o en todo el estado."""
    if not nombres:
        return []
    async with pool.connection() as conn:
        return await filas_de(
            conn,
            """
            SELECT cve_col, nombre, cve_mun, nom_mun, pobtot, n.norm
            FROM colonias c CROSS JOIN LATERAL
                 (SELECT trim(regexp_replace(c.nombre_norm, '[^a-z0-9]+', ' ', 'g')) AS norm) n
            WHERE c.cve_ent = %(ent)s AND (%(muns)s::text[] IS NULL OR c.cve_mun = ANY(%(muns)s))
              AND n.norm = ANY(%(n)s)
            ORDER BY length(n.norm) DESC, pobtot DESC NULLS LAST, cve_col""",
            {"ent": cve_ent, "muns": cve_muns or None, "n": nombres},
        )
