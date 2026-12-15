"""El huso horario de cada municipio (Ley de los Husos Horarios, DOF 2022-10-28, y su reforma de
noviembre de 2022), con el nombre de la base IANA. La única tabla: la usan el clima por hora
(`ambiente.py`), la sombra por manzana (`scripts/caminabilidad/edificios.py`) y los polígonos de
`mapo/assets/js/husos.js`, que hace `scripts/caminabilidad/lugares.py --paso husos`.

Solo la frontera norte cambia de horario en verano, y Sonora no. Sin dependencias: los scripts la
leen sin instalar `mapo_core`.
"""

from __future__ import annotations

CENTRO = "America/Mexico_City"
POR_ESTADO = {"02": "America/Tijuana", "03": "America/Mazatlan", "18": "America/Mazatlan",
              "23": "America/Cancun", "25": "America/Mazatlan", "26": "America/Hermosillo"}
POR_MUNICIPIO = {
    "18020": CENTRO,  # Bahía de Banderas, con la hora de Puerto Vallarta
    **dict.fromkeys(("08005", "08028", "08035", "08037", "08053"), "America/Ciudad_Juarez"),
    **dict.fromkeys(("08015", "08042", "08052"), "America/Ojinaga"),
    **dict.fromkeys(("05002", "05003", "05012", "05013", "05014", "05019", "05022", "05023", "05025", "05037",
                     "05038", "19005", "28007", "28014", "28015", "28022", "28024", "28025", "28027", "28032",
                     "28033", "28040"), "America/Matamoros"),
}


def de_municipio(cvegeo: str) -> str:
    return POR_MUNICIPIO.get(cvegeo[:5]) or POR_ESTADO.get(cvegeo[:2], CENTRO)


def de_zona(estados: list[str], muns: list[str]) -> str:
    """El de la mayoría de sus municipios: en un estado entero, la franja fronteriza no manda."""
    husos = [de_municipio(m) for m in muns] or [POR_ESTADO.get(e, CENTRO) for e in estados[:1]]
    return max(husos, key=husos.count) if husos else CENTRO
