"""Lectura del texto del buscador (docs/producto/buscador.md): palabras de
intención, cifras escritas con letra, minutos, edades y errores de dedo. Todo
determinista; `buscador.interpretar` lo junta en la plantilla."""

from __future__ import annotations

import difflib
import re

# Solo los grupos que trae el censo por AGEB (docs/producto/buscador.md).
GRUPOS_EDAD = {
    (0, 2): "p_0a2",
    (3, 5): "p_3a5",
    (6, 11): "p_6a11",
    (12, 14): "p_12a14",
    (15, 17): "p_15a17",
    (18, 24): "p_18a24",
}
NOMBRES_EDAD = {
    "p_0a2": "0 a 2 años",
    "p_3a5": "3 a 5 años",
    "p_6a11": "6 a 11 años",
    "p_12a14": "12 a 14 años",
    "p_15a17": "15 a 17 años",
    "p_18a24": "18 a 24 años",
    "p_60ymas": "60 años o más",
}

# El orden importa: "¿dónde busco gente...?" es contratar aunque diga dónde.
PALABRAS_INTENCION = [
    (
        "perfil",
        r"\bcomo es\b|\bcomo esta\b|\bperfil\b|\bhablame de\b|\bque onda con\b|\bdime (?:algo )?(?:de|sobre)\b"
        r"|\bdatos (?:generales )?de\b|\bresumen de\b|\bcuantos habitantes\b"
        r"|\bque tan \w+ (?:es|esta)\b",
    ),
    (
        "donde_contratar",
        r"contrat|reclut|\bmano de obra\b|\b(?:busco|necesito) (?:a )?(?:gente|personal|trabajadores|empleados)\b"
        r"|\bpara trabajar\b",
    ),
    ("cuantos", r"\bcuant[oa]s?\b|\bnumero de\b|\bhay much[oa]s\b|\bcantidad de\b|\btotal de\b|\bexisten?\b"),
    (
        "donde_poner",
        r"\bdonde\b|\bconviene\b|\bfalta(?:n)?\b|\bpongo\b|\bponer\b|\babro\b|\babrir\b|emprend|\binvertir\b"
        r"|\bcompetencia\b|\bnecesitan?\b|\bme recomiendas\b|\btiene sentido\b|\bvale la pena\b",
    ),
]
# Preguntas que se parecen a una intención pero piden otra cosa: no se llena la
# intención, se dice por qué. Sin esto "¿cuánto cuesta la gasolina en X?" se
# resolvía solo como el conteo de gasolineras.
FUERA = [
    (r"\bcuesta\b|\bcuestan\b|\bcuanto vale\b|\bprecios?\b|\bcuanto cobran\b", "El buscador no da precios."),
    (
        r"\babrieron\b|\bcerraron\b|\bquebraron\b|\b(?:han|hayan) (?:abierto|cerrado)\b",
        "Mapo no dice cuántos negocios abren o cierran: INEGI actualiza las bajas del DENUE de golpe, con cada Censo "
        "Económico, y entre dos cortes seguidos parecería que casi nadie cierra.",
    ),
    (
        r"\bcambio\b|\bcrecio\b|\bdesde (?:el )?(?:19|20)\d\d\b|\bde (?:19|20)\d\d a (?:19|20)\d\d\b",
        "El buscador cuenta lo que hay hoy; no compara años.",
    ),
    (
        r"\bmejor(?:es)? (?:zonas?|lugar(?:es)?|colonias?|municipios?|ciudad(?:es)?) (?:para|donde) vivir\b"
        r"|\bdonde (?:es mejor|conviene|puedo|debo) vivir\b(?! sin )|\bse vive mejor\b|\bvivir mejor\b"
        r"|\b(?:mejor(?:es)?|peor(?:es)?) (?:colonias?|municipios?|ciudad(?:es)?)\b(?! (?:para|donde))",
        "Mapo no dice cuál lugar es mejor: no junta los datos en una calificación. Puedes comparar municipios, ordenar "
        "por un dato o abrir las metas «Vivir sin auto» o «Revisar antes de rentar o comprar».",
    ),
    (
        r"\b(?:que|cual(?:es)?|los)(?: es el| son los)? estados?\b",
        "El buscador trabaja dentro de un estado: no los ordena entre sí.",
    ),
    (r"\bdonde (?:esta|queda)\b", "El buscador no ubica un lugar en particular: búscalo en el mapa."),
]
METROPOLI = r"\b(?:zona|area) metropolitana de\s*$|\bzmg\s*$"
# Para minutos y edades: "a diez minutos", "de dieciocho a veinticuatro años".
_NUMEROS = {
    "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10,
    "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15, "dieciseis": 16, "diecisiete": 17,
    "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veinticuatro": 24, "veinticinco": 25, "treinta": 30,
    "cuarenta y cinco": 45, "cuarenta": 40, "cincuenta": 50, "sesenta": 60, "noventa": 90,
}  # fmt: skip
# Una palabra se corrige solo si se parece mucho a un término y a ninguno otro.
_PARECIDO = 0.85
CERCA = r"\bcerca\b|\ba la redonda\b|\balrededor\b|\bde aqui\b"
PUBLICOS = r"\bpublic[oa]s?\b|\bdel gobierno\b|\bgubernamental(?:es)?\b|\bimss\b|\bissste\b|\bseguro social\b"
# "Centro de salud" es un término de rubro, pero además quiere decir público.
IMPLICA_PUBLICOS = r"\bcentros? de salud\b"


def patron(termino: str) -> str:
    """Cada palabra admite su plural ("consultorios medicos") y la que está en
    plural, su singular ("medicina" por "medicinas")."""

    def palabra(p: str) -> str:
        return re.escape(p[:-1] if len(p) > 4 and p.endswith("s") else p) + r"(?:s|es)?"

    return r"\b" + r"\s".join(palabra(p) for p in termino.split()) + r"\b"


def parecidos(
    texto: str, aceptados: list[tuple[int, int, str, str]], vocabulario: list[tuple[str, tuple[str, str]]]
) -> list[tuple[int, int, str, str]]:
    """Errores de dedo ("farmasias", "tlaquepake"): pedazos de una a tres
    palabras que no son de ningún término y se parecen mucho a uno solo, de
    las mismas palabras, la misma primera letra y casi el mismo largo. Con dos claves igual de
    parecidas no se elige."""
    palabras = [m for m in re.finditer(r"\w+", texto) if all(m.end() <= a[0] or m.start() >= a[1] for a in aceptados)]
    salida: list[tuple[int, int, str, str]] = []
    for n in (3, 2, 1):
        for i in range(len(palabras) - n + 1):
            grupo = palabras[i : i + n]
            inicio, fin = grupo[0].start(), grupo[-1].end()
            pedazo = texto[inicio:fin]
            if len(pedazo) < 5 or len(pedazo.split()) != n or any(inicio < s[1] and fin > s[0] for s in salida):
                continue
            mejores: dict[tuple[str, str], float] = {}
            for termino, clave in vocabulario:
                if len(termino.split()) != n or termino[0] != pedazo[0]:
                    continue
                for forma in (termino, termino + "s", termino + "es"):
                    # Una letra de más o de menos, no dos: "tienda" no es "tiendita".
                    if abs(len(forma) - len(pedazo)) > 1:
                        continue
                    comparador = difflib.SequenceMatcher(None, pedazo, forma)
                    if comparador.real_quick_ratio() >= _PARECIDO and (r := comparador.ratio()) >= _PARECIDO:
                        mejores[clave] = max(r, mejores.get(clave, 0))
            if mejores and pedazo not in (t for t, _ in vocabulario):
                tope = max(mejores.values())
                ganadores = [c for c, r in mejores.items() if r == tope]
                if len(ganadores) == 1:
                    salida.append((inicio, fin, *ganadores[0]))
    return salida


def de_fuera(texto: str) -> str | None:
    """Por qué no se contesta lo que se parece a una intención pero pide otra cosa
    (precios, años, un lugar)."""
    aviso = next((a for expresion, a in FUERA if re.search(expresion, texto)), None)
    return aviso and aviso + " Llena la plantilla si sí era una de estas preguntas."


def intencion(texto: str) -> str | None:
    """La intención por sus palabras."""
    return next((i for i, expresion in PALABRAS_INTENCION if re.search(expresion, texto)), None)


def con_cifras(texto: str) -> str:
    """ "diez" -> "10", para minutos y edades. "Un" y "una" no: son artículos."""
    for palabra, valor in _NUMEROS.items():
        texto = re.sub(rf"\b{palabra}\b", str(valor), texto)
    return texto


def minutos(texto: str) -> int | None:
    texto = con_cifras(texto)
    if m := re.search(r"\b(\d{1,3})\s*min\w*\b", texto):
        return int(m.group(1)) or None
    for expresion, valor in (
        (r"\bhora y media\b", 90),
        (r"\b3 cuartos de hora\b", 45),
        (r"\bcuarto de hora\b", 15),
        (r"\bmedia hora\b", 30),
        (r"\buna hora\b", 60),
    ):
        if re.search(expresion, texto):
            return valor
    if m := re.search(r"\b(\d) horas\b", texto):
        return int(m.group(1)) * 60
    return None


def edad(texto: str, contratar: bool = False) -> tuple[str | None, str | None]:
    """(indicador del censo, aviso). Un rango que no es un grupo del censo no
    se aproxima: se avisa. Sin "años", el rango solo cuenta si se habla de
    contratar: "de 15 a 17" puede ser cualquier cosa."""
    texto = con_cifras(texto)
    if re.search(
        r"\badultos mayores\b|\btercera edad\b|\b60 (?:anos )?(?:o|y) mas\b|\bmayores de 60\b"
        r"|\bviejitos\b|\babuelitos\b|\bjubilados\b|\bpensionados\b|\bpersonas mayores\b",
        texto,
    ):
        return "p_60ymas", None
    anos = r"\s+an\w{0,3}\b" if not contratar else r"(?:\s+an\w{0,3}\b)?"
    if m := re.search(r"\b(\d{1,3})\s+(?:a|y)\s+(\d{1,3})" + anos, texto):
        rango = (int(m.group(1)), int(m.group(2)))
        if rango in GRUPOS_EDAD:
            return GRUPOS_EDAD[rango], None
        grupos = ", ".join(NOMBRES_EDAD.values())
        return None, (
            f"El censo por AGEB no trae el grupo de {rango[0]} a {rango[1]} años y no se aproxima. "
            f"Los grupos son: {grupos}."
        )
    if m := re.search(r"\bmayores de (\d{1,3})\b", texto):
        return None, f"El censo por AGEB no trae mayores de {m.group(1)}; el grupo más alto es 60 años o más."
    return None, None
