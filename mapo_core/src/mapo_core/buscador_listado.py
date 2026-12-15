"""Qué pide ordenar, comparar o abrir como meta una pregunta (sesión 60,
docs/producto/buscador.md). Determinista, como `buscador_lectura`: palabras y números
sobre el texto normalizado, donde lo ya reconocido como lugar va tapado con "#".

Ante la duda se deja vacío y se dice qué opciones hay: "el más seguro" no es un dato."""

from __future__ import annotations

import re
from dataclasses import dataclass, field

from mapo_core.listado_datos import COLONIA, DATOS, MUNICIPIO, POR_CLAVE, Dato

_COLONIAS = r"(?:colonias?|barrios?|fraccionamientos?|vecindarios?)"
_MUNICIPIOS = r"(?:municipios?|alcaldias?|delegaciones|ciudad(?:es)?|pueblos?)"
# "la colonia Americana" nombra una; "las colonias", "qué colonia" o "la colonia con más" piden una lista.
_LISTA = (
    r"\b(?:{plural}|(?:que|cual(?:es)?(?: es| son)?(?: la| el| las| los)?) {uno}"
    r"|(?:la|el) {uno} (?:con|mas|menos|donde|que|de mayor|de menor))\b"
)
PIDE_COLONIAS = _LISTA.format(plural="colonias|barrios|fraccionamientos|vecindarios", uno=_COLONIAS)
PIDE_MUNICIPIOS = _LISTA.format(plural="municipios|alcaldias|delegaciones|ciudades|pueblos", uno=_MUNICIPIOS)

_COMPARA = (
    r"\bmas\b|\bmenos\b|\bmayor(?:es)?\b|\bmenor(?:es)?\b|\bpeor(?:es)?\b|\bmejor(?:es)?\b|\btop\b|\branking\b"
    r"|\balt[oa]s?\b|\bbaj[oa]s?\b|\bpoc[oa]s?\b|\bmuch[oa]s?\b"
)
_DE_MENOS = r"\bmenos\b|\bmenor(?:es)?\b|\bbaj[oa]s?\b|\bpoc[oa]s?\b"
# Quien va a poner algo o a contratar no pide una lista: esas preguntas ya tienen su respuesta.
_ACCION = (
    r"\bpongo\b|\bponer\b|\babro\b|\babrir\b|\bconviene\b|\bfaltan?\b|\bnecesitan?\b|emprend|\binvertir\b"
    r"|\brecomiendas\b|\bcompetencia\b|\btiene sentido\b|\bvale la pena\b|contrat|reclut|\bbusco\b|\btrabajar\b"
    r"|\bmano de obra\b"
)
_CERCA = r"\bcerca de (?:aqui|mi)\b|\bminut\w*\b|\ba la redonda\b|\bde aqui\b"
_COMPARAR = r"\bcompara\w*\b|\bversus\b|\bvs\b|\bcontra\b|\bdiferencias? entre\b|\ben que se (?:parecen|diferencian)\b"

# Lo que se pide con una palabra que no es un dato. No se adivina cuál: se dicen los que hay.
_VAGOS = (
    (
        # "Seguros" solo es el rubro de las aseguradoras.
        r"\b(?:mas|menos|muy|tan|mayor|menor) segur(?:[oa]s?|idad)\b|\binsegur[oa]s?\b|\bpeligros[oa]s?\b",
        "«Seguro» no es un dato: elige uno, como homicidios, robos o violencia familiar. Son denuncias por municipio, "
        "y donde se denuncia más salen más altas.",
    ),
    (
        r"\bcontaminacion\b|\bcontaminad[oa]s?\b|\bcontaminan\b",
        "Mapo no mide la contaminación de un lugar: elige descargas de aguas residuales, sitios de agua en rojo o "
        "establecimientos que reportan emisiones.",
    ),
    (
        r"\bric[oa]s?\b|\bingresos?\b|\bdinero\b|\badinerad[oa]s?\b",
        "Mapo no tiene el ingreso por municipio ni por colonia: lo más cercano es la marginación, la escolaridad o el "
        "salario en el IMSS.",
    ),
)

GENERICOS = ("poblacion", "negocios_mil")

_NUMERO = r"(\d{1,3}(?: \d{3})+|\d+|un|medio)(?: (mil|millon|millones))?"
_FILTRO = re.compile(
    r"\b(mas|menos|mayor(?:es)?|menor(?:es)?|minimo|maximo|al menos|arriba|abajo|debajo|superior|inferior|por lo menos"
    r"|hasta)(?: (?:de|del|a|que))? " + _NUMERO + r"\b(?: por ciento)?"
)
_HACIA_ABAJO = ("menos", "menor", "menores", "maximo", "abajo", "debajo", "inferior", "hasta")


@dataclass
class Lectura:
    intencion: str
    dato: str | None = None
    nivel: str | None = None
    orden: str = "mas"
    filtros: list[dict] = field(default_factory=list)
    avisos: list[str] = field(default_factory=list)
    # Pedazos del texto que ya son de un dato: un rubro que los toque no cuenta.
    usados: list[tuple[int, int]] = field(default_factory=list)
    # El dato solo existe por municipio y se nombró uno: se ordena el estado entero.
    estado_entero: bool = False


def tapar(texto: str, inicio: int, fin: int) -> str:
    return texto[:inicio] + "#" * (fin - inicio) + texto[fin:]


def _ajeno(a: tuple[int, int], otros: list[tuple[int, int]]) -> bool:
    return all(a[1] <= o[0] or a[0] >= o[1] for o in otros)


def datos_en(texto: str) -> list[tuple[int, int, Dato]]:
    """Los datos que nombra, sin traslape (el más largo gana; a igual largo, el primero
    del catálogo), en el orden en que salen."""
    todos = [(m.start(), m.end(), d) for d in DATOS if d.patron for m in re.finditer(d.patron, texto)]
    salida: list[tuple[int, int, Dato]] = []
    for c in sorted(todos, key=lambda c: c[0] - c[1]):
        if _ajeno(c[:2], [s[:2] for s in salida]):
            salida.append(c)
    return sorted(salida, key=lambda c: c[0])


def _cantidad(numero: str, escala: str | None) -> float | None:
    if numero in ("un", "medio"):
        return None if escala in (None, "mil") else 1e6 if numero == "un" else 5e5
    return float(numero.replace(" ", "")) * {"mil": 1e3, "millon": 1e6, "millones": 1e6}.get(escala or "", 1)


def condiciones(texto: str) -> tuple[list[dict], str, list[tuple[int, int]]]:
    """(condiciones, texto sin ellas, pedazos usados): "con más de 50 mil habitantes". El
    dato es el que sigue al número o, si no hay, el que iba justo antes."""
    filtros, usados = [], []
    for m in _FILTRO.finditer(texto):
        valor = _cantidad(m[2], m[3])
        if valor is None:
            continue
        hallados = datos_en(re.split(r"\b(?:y|pero|con|o)\b", texto[m.end() : m.end() + 60])[0])
        propios = [h for h in hallados if h[2].clave not in GENERICOS] or hallados
        if propios and propios[0][0] <= 30:
            _, fin, d = propios[0]
            tramo = (m.start(), m.end() + fin)
        else:
            antes = [h for h in datos_en(texto[: m.start()]) if m.start() - h[1] <= 12]
            if not antes:
                continue
            inicio, _, d = antes[-1]
            tramo = (inicio, m.end())
        filtros.append({"dato": d.clave, "op": "<=" if m[1] in _HACIA_ABAJO else ">=", "valor": valor})
        usados.append(tramo)
    for tramo in usados:
        texto = tapar(texto, *tramo)
    return filtros, texto, usados


def leer(texto: str, rubros: list[tuple[int, int]], n_municipios: int) -> Lectura | None:
    """Si la pregunta pide ordenar o comparar lugares, qué pide; si no, `None`. `rubros` son
    los pedazos reconocidos como rubro o sector."""
    texto = re.sub(r"\bper capita\b|\bpor (?:habitante|persona|cabeza)s?\b", lambda m: "#" * len(m[0]), texto)
    if re.search(_ACCION, texto) or re.search(_CERCA, texto):
        return None
    filtros, resto, usados = condiciones(texto)
    datos = datos_en(resto)
    propios = [h for h in datos if h[2].clave not in GENERICOS]
    vago = None if propios else next(((m.span(), a) for p, a in _VAGOS if (m := re.search(p, resto))), None)
    ajenos = [r for r in rubros if _ajeno(r, usados + [h[:2] for h in propios] + ([vago[0]] if vago else []))]
    nivel = COLONIA if re.search(PIDE_COLONIAS, resto) else MUNICIPIO if re.search(PIDE_MUNICIPIOS, resto) else None
    compara = bool(re.search(_COMPARA, resto))

    if re.search(_COMPARAR, resto) and not propios and not ajenos:
        return Lectura("comparar")

    if propios:
        elegido = propios[0][2]
    elif ajenos and (nivel or compara):
        elegido = POR_CLAVE["giro"]
    elif vago:
        elegido = None
    elif datos and (nivel or compara):
        elegido = datos[0][2]
    else:
        elegido = POR_CLAVE[filtros[0]["dato"]] if filtros else None

    lectura = Lectura("listado", nivel=nivel, filtros=filtros, usados=usados + [h[:2] for h in propios])
    if not _es_listado(resto, lectura, bool(propios), bool(ajenos), bool(vago), compara, n_municipios):
        return None
    if elegido is None:
        lectura.usados += [vago[0]] if vago else []
        lectura.avisos.append(vago[1] if vago else "No reconocí por qué dato ordenar: elígelo en la plantilla.")
        lectura.nivel = nivel or MUNICIPIO
    else:
        lectura.dato = elegido.clave
        _poner_nivel(lectura, elegido, resto, compara, n_municipios)
        lectura.orden = _orden(resto, elegido, propios[0][:2] if propios else None)
        otros = list(dict.fromkeys(h[2].etiqueta for h in propios if h[2].clave != elegido.clave))
        if otros:
            lectura.avisos.append(
                f"La lista se ordena por un solo dato ({elegido.etiqueta}); {', '.join(otros)} puede ir como condición. "
                "No se juntan en una calificación."
            )
    _quitar_condiciones(lectura)
    return lectura


def _es_listado(
    resto: str, lectura: Lectura, propios: bool, ajenos: bool, vago: bool, compara: bool, n_municipios: int
) -> bool:
    if lectura.nivel:
        # "¿Cuántas farmacias hay en los municipios de...?" sigue siendo contar.
        contar = re.search(r"\bcuant[oa]s\b(?! (?:municipios|colonias|alcaldias|barrios))", resto)
        return not (contar and ajenos and not compara and not lectura.filtros)
    if propios:
        # "¿Cuántas tiendas de ropa para niños hay?" es de la tienda.
        return not ajenos and (compara or n_municipios > 0 or bool(re.search(r"\bdonde\b|\bcual(?:es)?\b", resto)))
    if vago or ajenos:
        return bool(re.search(r"\b(?:donde|cual(?:es)?)\b.*\b(?:mas|menos|mayor|menor)\b", resto))
    return bool(lectura.filtros)


def _poner_nivel(lectura: Lectura, d: Dato, resto: str, compara: bool, n_municipios: int) -> None:
    pedido = lectura.nivel
    if pedido is None:
        # "¿Dónde hay más descargas en Zapopan?" pregunta por dentro de Zapopan; "¿cuántas hay?", por el total.
        dentro = compara and n_municipios > 0 and not re.search(r"\bcuant[oa]s?\b", resto)
        lectura.nivel = COLONIA if dentro and COLONIA in d.niveles else MUNICIPIO
    elif pedido not in d.niveles:
        lectura.nivel = MUNICIPIO
        lectura.avisos.append(f"{d.etiqueta}: ese dato solo existe por municipio, no por colonia.")
    if lectura.nivel == MUNICIPIO and n_municipios == 1 and (pedido or compara):
        lectura.estado_entero = True


def _quitar_condiciones(lectura: Lectura) -> None:
    fuera = [f for f in lectura.filtros if lectura.nivel not in POR_CLAVE[f["dato"]].niveles]
    if fuera:
        lectura.filtros = [f for f in lectura.filtros if f not in fuera]
        nombres = ", ".join(POR_CLAVE[f["dato"]].etiqueta for f in fuera)
        lectura.avisos.append(f"Sin la condición de {nombres}: ese dato solo existe por municipio.")


def _orden(resto: str, d: Dato, lugar: tuple[int, int] | None) -> str:
    """De más a menos, salvo que lo que acompaña al dato diga menos, bajo o poco. El frío
    es temperatura al revés."""
    cerca = resto[max(0, lugar[0] - 22) : lugar[1] + 12] if lugar else resto
    menos = bool(re.search(_DE_MENOS, cerca))
    if d.clave == "temperatura" and re.search(r"\bfri[ao]s?\b", cerca):
        menos = not menos
    return "menos" if menos else "mas"


# --- Metas guiadas -------------------------------------------------------------

_AUTO = r"(?:auto|coche|carro|automovil)"
# (clave de MapoWeb.Metas.Plantillas, palabras). Van antes que las demás preguntas.
_METAS = (
    ("sucursal", r"\b(?:otra|nueva|segunda|abrir|abro|poner|pongo)\b.{0,30}\bsucursal(?:es)?\b"),
    (
        "proteccion_civil",
        r"\bproteccion civil\b|\b(?:vive|viven|gente|personas|quien)\b.{0,40}\bcerca de "
        r"(?:un |algun |los |el )?(?:peligros?|riesgos?)\b",
    ),
    (
        "sin_auto",
        rf"\b(?:vivir|vivo|vive|mudar\w*|rentar|moverse|moverme)\b.{{0,40}}\bsin (?:tener )?(?:un )?{_AUTO}\b"
        r"|\bvivir a pie\b|\btodo (?:queda )?a pie\b",
    ),
    (
        "rentar",
        r"\b(?:rentar|comprar|rento|compro|busco|mudar\w*)\b.{0,25}\b(?:casas?|depas?|departamentos?|terrenos?"
        r"|viviendas?|cuartos?)\b|\b(?:donde|antes de) (?:me conviene |conviene |puedo )?(?:rentar|rento)\b",
    ),
    (
        "mayores",
        r"\bcuid\w+\b.{0,25}\b(?:adultos mayores|personas mayores|gente mayor|viejitos|ancianos|abuel\w+)\b"
        r"|\bcentros? de dia\b",
    ),
    (
        "escuela",
        r"\b(?:camino|caminar|caminan|caminando|ir|van|rutas?|banquetas?|calles?)\b.{0,30}\b(?:a pie )?"
        r"(?:a la|a las|de la|de las|hacia la|cerca de (?:la|las|una)?) ?(?:escuelas?|primarias?)\b",
    ),
    (
        "agua",
        r"\b(?:sin|falta|faltan) (?:el |servicio de )?(?:agua|drenaje)\b(?! purificada)"
        r"|\bno (?:hay|tienen?|llega|les llega) (?:el )?(?:agua|drenaje)\b|\bescasez de agua\b",
    ),
    ("biblioteca", r"\bcentros? (?:comunitarios?|culturales? comunitarios?)\b"),
    (
        "arboles",
        r"\b(?:plantar|planto|plantamos|sembrar|siembro|poner|faltan?)\b.{0,25}\barbol(?:es)?\b"
        r"|\breforest\w+\b|\bfalta (?:mas )?sombra\b",
    ),
    (
        "noche",
        r"\b(?:calles?|caminar|camino|andar|salir)\b.{0,40}\b(?:de noche|oscur\w+|alumbrad\w+)\b"
        r"|\b(?:faltan?|sin|poc[oa]s?|menos)\b.{0,15}\b(?:luz|alumbrado|iluminacion|luminarias?|banquetas?)\b",
    ),
    ("transporte", r"\b(?:faltan?|sin|necesitan?)\b.{0,25}\b(?:camion(?:es)?|transporte(?: publico)?)\b"),
    (
        "brechas",
        r"\bbrechas?\b|\blejos de (?:un |una |el |la |los |las )?(?:lo basico|servicios|hospital(?:es)?|"
        r"centros? de salud|escuelas?|primarias?)\b|\bsin (?:acceso a )?servicios(?: basicos)?\b",
    ),
)
# Preguntas que ya se contestan y además tienen una meta con más criterios: se ofrece, no se cambia.
# (meta, intención, palabras o rubros; None es cualquier giro).
_OFRECER = (
    ("restaurante", "donde_contratar", r"\brestaurant\w*\b|\bmeser[oa]s?\b|\bcociner[oa]s?\b|\bfondas?\b|\bcocinas?\b"),
    ("guarderia", "donde_poner", r"\bguarderias?\b|\bestancias? infantil(?:es)?\b"),
    ("consultorio", "donde_poner", {"consultorio_medico"}),
    ("mayores", "donde_poner", {"asilo_y_cuidado"}),
    ("biblioteca", "donde_poner", {"biblioteca"}),
    ("sucursal", "donde_poner", None),
)
METAS = tuple(dict.fromkeys([c for c, _ in _METAS] + [c for c, _, _ in _OFRECER]))


def meta(texto: str) -> str | None:
    return next((clave for clave, patron in _METAS if re.search(patron, texto)), None)


def meta_ofrecida(texto: str, intencion: str | None, giro: str | None) -> str | None:
    for clave, de, que in _OFRECER:
        si = bool(giro) if que is None else giro in que if isinstance(que, set) else re.search(que, texto)
        if intencion == de and si:
            return clave
    return None
