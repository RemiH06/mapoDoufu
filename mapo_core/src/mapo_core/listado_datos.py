"""Los datos con que el buscador ordena y compara lugares (sesión 60,
docs/producto/buscador.md, "Ordenar lugares por un dato").

Un solo catálogo: cómo se llama cada dato, en qué nivel existe de verdad, de qué fuente
sale, qué no dice y con qué palabras lo pide la gente. `listado.py` los consulta y
`buscador_listado.py` los reconoce en la pregunta. Cada dato va por separado: ninguno es
la mezcla de otros (RNF5)."""

from __future__ import annotations

from dataclasses import dataclass

MUNICIPIO, COLONIA = "municipio", "colonia"
AMBOS = (MUNICIPIO, COLONIA)

TEMAS = {
    "poblacion": "Población",
    "seguridad": "Delitos",
    "carencias": "Rezago y marginación",
    "economia": "Negocios y empleo",
    "servicios": "Servicios a pie",
    "agua": "Agua y emisiones",
    "eventos": "Lo que ha pasado",
    "clima": "Clima",
    "hacienda": "Hacienda municipal",
}


@dataclass(frozen=True)
class Dato:
    clave: str
    tema: str
    etiqueta: str
    unidad: str
    fuente: str  # clave de la cita en mapo (MapoWeb.Cita)
    fecha: str | None = None
    decimales: int = 1
    niveles: tuple[str, ...] = AMBOS
    # De dónde sale: "similares" (similares_zonas), "puntos", "fenomenos", "grado"
    # o el nombre de su consulta en listado.py.
    origen: str = "similares"
    # Clave en su origen, si no es la misma.
    de: str | None = None
    # Un conteo se pinta por km²: un lugar grande no debe verse peor por ser grande.
    conteo: bool = False
    # Delitos por cuántos habitantes, para decir también cuántos casos son.
    por: int | None = None
    nota: str | None = None
    # Cómo lo pide la gente, sobre el texto normalizado (minúsculas, sin acentos).
    patron: str | None = None


_SESNSP = ("Carpetas de investigación, promedio de los últimos tres años completos: lo que se denunció, no todo lo que "
           "pasó. Un municipio donde se denuncia más sale más alto.")
_PIE = "Parte de la gente que vive a 15 minutos o menos a pie, por la calle."
_GRADO = ("Parte de la gente de sus AGEB urbanas que vive en una de grado alto o muy alto. El campo no entra: el grado "
          "solo se publica para AGEB urbanas.")
_PERMISO = "Son puntos con permiso vigente: un título puede tener varios, y las descargas sin permiso no están."

# El orden manda al reconocer: "focos de calor" va antes que "calor".
DATOS: tuple[Dato, ...] = (
    Dato("homicidio_100mil", "seguridad", "Homicidios", "por 100 mil hab. al año", "sesnsp", decimales=1,
         niveles=(MUNICIPIO,), por=100_000, nota=_SESNSP + " Incluye los culposos, como los de tránsito.",
         patron=r"\bhomicidios?\b|\basesinatos?\b"),
    Dato("familiar_mil", "seguridad", "Violencia familiar", "por mil hab. al año", "sesnsp", niveles=(MUNICIPIO,),
         por=1_000, nota=_SESNSP, patron=r"\bviolencia (?:intra)?(?:familiar|domestica)\b"),
    Dato("robo_mil", "seguridad", "Robos", "por mil hab. al año", "sesnsp", niveles=(MUNICIPIO,), por=1_000,
         nota=_SESNSP, patron=r"\brobos?\b|\basaltos?\b|\broban\b|\basaltan\b"),
    Dato("lesiones_mil", "seguridad", "Lesiones", "por mil hab. al año", "sesnsp", niveles=(MUNICIPIO,), por=1_000,
         nota=_SESNSP, patron=r"\blesiones\b"),
    Dato("delitos_mil", "seguridad", "Delitos denunciados, todos", "por mil hab. al año", "sesnsp",
         niveles=(MUNICIPIO,), origen="delitos", por=1_000,
         nota=_SESNSP + " Suma delitos muy distintos: un fraude cuenta igual que un homicidio. Conviene ver también "
                        "cada tipo.",
         patron=r"\bdelincuencia\b|\bdelincuencial\b|\bdelitos?\b|\bcrimen(?:es)?\b|\bcriminalidad\b|\binseguridad\b"
                r"|\bdelictiv[ao]s?\b|\bviolencia\b|\bviolent[ao]s?\b"),
    Dato("marginacion", "carencias", "Gente en marginación alta o muy alta", "% de su gente urbana", "imu", "2020",
         origen="grado", de="fuente_marginacion_ageb", nota=_GRADO + " Marginación no es pobreza por ingreso: Mapo no "
                                                                     "tiene el ingreso por colonia ni por municipio.",
         patron=r"\bmarginad[ao]s?\b|\bmarginacion\b|\bpobres?\b|\bpobreza\b"),
    Dato("rezago", "carencias", "Gente en rezago social alto o muy alto", "% de su gente urbana", "rezago", "2020",
         origen="grado", de="fuente_rezago_social_ageb", nota=_GRADO, patron=r"\brezago(?: social)?\b|\brezagad[ao]s?\b"),
    Dato("descargas", "agua", "Descargas de aguas residuales con permiso", "puntos", "repda", "2026-11-13", decimales=0,
         origen="puntos", conteo=True, nota=_PERMISO,
         patron=r"\bdescargas?(?: de aguas?)?(?: residual(?:es)?| negras?)?\b|\baguas? (?:residual(?:es)?|negras?)\b"),
    Dato("agua_rojo", "agua", "Sitios de agua superficial en rojo", "sitios", "renameca", "2012 a 2025", decimales=0,
         origen="puntos", de="agua_superficial", conteo=True,
         nota="Sitios de la red de Conagua que incumplen. Cero puede querer decir que nadie mide ahí.",
         patron=r"\b(?:aguas?|rios?|arroyos?|presas?) (?:mas )?(?:contaminad[ao]s?|suci[ao]s?)\b"),
    Dato("retc", "agua", "Establecimientos que reportan emisiones", "establecimientos", "retc", "2004 a 2022",
         decimales=0, origen="puntos", conteo=True,
         nota="Los obligados a reportar al RETC, sin verificación pública. Reportar más no es contaminar más.",
         patron=r"\bretc\b|\bemisiones\b|\bemisoras?\b|\b(?:fabricas|industrias|empresas) (?:que )?(?:mas )?contamina\w*\b"),
    Dato("fuego", "eventos", "Focos de calor", "focos en el último año", "firms", decimales=0, origen="fuego",
         conteo=True, nota="Puntos calientes vistos por satélite: pueden ser quemas agrícolas, no solo incendios. Sin "
                           "las fuentes fijas.",
         patron=r"\bincendios?\b|\bfocos? de calor\b|\bquemas?\b"),
    Dato("masa", "eventos", "Deslizamientos y derrumbes registrados", "registros", "riesgo_geologico", "edición 2023",
         decimales=0, origen="fenomenos", conteo=True,
         nota="Lo que INEGI registró, no dónde puede pasar.",
         patron=r"\bdeslaves?\b|\bderrumbes?\b|\bdeslizamientos?\b"),
    Dato("subsidencia", "eventos", "Grietas y hundimientos registrados", "registros", "riesgo_geologico",
         "edición 2023", decimales=0, origen="fenomenos", conteo=True,
         nota="Lo que INEGI registró, no dónde puede pasar.",
         patron=r"\bhundimientos?\b|\bgrietas?\b|\bsocavon(?:es)?\b|\bsubsidencia\b"),
    Dato("declaratorias", "eventos", "Declaratorias de emergencia y desastre", "de 2018 a 2025", "declaratorias",
         decimales=0, niveles=(MUNICIPIO,), origen="declaratorias",
         nota="Cuentan trámites, no daños: un municipio que no la pidió sale en cero.",
         patron=r"\bdeclaratorias?\b|\bdesastres?\b|\binundaciones\b|\bemergencias\b"),
    Dato("sequia", "clima", "Sequía severa o peor", "% de los cortes de 5 años", "sequia", decimales=0,
         niveles=(MUNICIPIO,), origen="sequia",
         nota="Parte de los cortes quincenales del Monitor de Sequía en que el municipio estuvo en D2 o peor.",
         patron=r"\bsequias?\b|\bsec[ao]s?\b"),
    Dato("lluvia", "clima", "Lluvia del año", "mm, normal 1902-2011", "inegi_climas", decimales=0,
         niveles=(MUNICIPIO,), origen="clima", de="lluvia_anual",
         nota="Promedio de todo el municipio: en uno con sierra y costa llueve muy distinto de un lado a otro.",
         patron=r"\bllueve\b|\blluvias?\b|\blluvios[ao]s?\b"),
    Dato("temperatura", "clima", "Temperatura media", "°C, normal 1902-2011", "inegi_climas", niveles=(MUNICIPIO,),
         origen="clima", de="temperatura_media",
         nota="Promedio de todo el año y de todo el municipio, de día y de noche: no es el calor de la tarde.",
         patron=r"\bcalor\b|\bcalientes?\b|\bcaluros[ao]s?\b|\btemperaturas?\b|\bfri[ao]s?\b"),
    Dato("densidad", "poblacion", "Densidad", "personas por km²", "censo", "2020", decimales=0,
         patron=r"\bdensidad\b|\bdens[ao]s?\b|\bdensamente\b"),
    Dato("mayores60", "poblacion", "Gente de 60 años o más", "%", "censo", "2020",
         patron=r"\badultos mayores\b|\btercera edad\b|\bpersonas mayores\b|\bviejitos\b|\bgente mayor\b"),
    Dato("menores15", "poblacion", "Menores de 15 años", "%", "censo", "2020",
         patron=r"\bnin[oa]s\b|\bninez\b|\bmenores de (?:15|edad)\b"),
    Dato("escolaridad", "poblacion", "Escolaridad promedio", "años", "censo", "2020",
         patron=r"\bescolaridad\b|\bgrado de estudios?\b|\bestudios\b"),
    Dato("internet", "poblacion", "Viviendas con internet", "%", "censo", "2020", patron=r"\bcon internet\b"),
    Dato("automovil", "poblacion", "Viviendas con automóvil", "%", "censo", "2020",
         patron=r"\bcon (?:auto|automovil|coche|carro)s?\b"),
    Dato("sin_salud", "carencias", "Gente sin afiliación a servicios de salud", "%", "censo", "2020",
         patron=r"\bsin (?:servicios? (?:de salud|medicos?)|seguro|afiliacion)\b"),
    Dato("salario", "economia", "Salario diario en el IMSS", "pesos", "imss", decimales=0, niveles=(MUNICIPIO,),
         nota="Salario de cotización, con tope, del empleo formal registrado en el municipio: no es lo que gana quien "
              "vive ahí.",
         patron=r"\bsalarios?\b|\bsueldos?\b|\bpagan mejor\b|\bmejor pagad[ao]s?\b"),
    Dato("puestos_mil", "economia", "Puestos de trabajo en el IMSS", "por mil hab.", "imss", decimales=0,
         niveles=(MUNICIPIO,), nota="Solo empleo formal, en el municipio del registro patronal.",
         patron=r"\bempleo formal\b|\bpuestos de trabajo\b|\bempleos?\b"),
    Dato("a_pie_centro_salud", "servicios", "Gente con un centro de salud cerca", "%", "clues", nota=_PIE),
    Dato("a_pie_hospital_publico", "servicios", "Gente con un hospital público cerca", "%", "clues", nota=_PIE),
    Dato("a_pie_primaria_publica", "servicios", "Niñez con una primaria pública cerca", "%", "sep", nota=_PIE),
    Dato("a_pie_supermercado", "servicios", "Gente con un supermercado cerca", "%", "denue", nota=_PIE),
    Dato("a_pie_parada_transporte", "servicios", "Gente con una parada de transporte cerca", "%", "gtfs",
         nota=_PIE + " Solo donde hay GTFS."),
    Dato("predial_hab", "hacienda", "Predial cobrado", "pesos por hab.", "efipem", decimales=0, niveles=(MUNICIPIO,),
         patron=r"\bpredial\b"),
    Dato("ingresos_hab", "hacienda", "Ingresos del municipio", "pesos por hab.", "efipem", decimales=0,
         niveles=(MUNICIPIO,), patron=r"\bpresupuesto\b|\bingresos del? (?:municipio|ayuntamiento)\b"),
    Dato("negocios_mil", "economia", "Negocios", "por mil hab.", "denue",
         nota="Una zona donde se trabaja y casi nadie vive sale muy alta.", patron=r"\bnegocios\b|\bcomercios\b"),
    # El giro lo pone la pregunta ("colonias con más farmacias").
    Dato("giro", "economia", "Negocios de un giro", "negocios", "denue", decimales=0, origen="giro", conteo=True),
    # Al final: "gente" y "habitantes" salen en casi cualquier pregunta.
    Dato("poblacion", "poblacion", "Habitantes", "personas", "censo", "2020", decimales=0, origen="poblacion",
         conteo=True, patron=r"\bhabitantes\b|\bpoblacion\b|\bpoblad[ao]s?\b|\bgente\b"),
)
POR_CLAVE = {d.clave: d for d in DATOS}


def catalogo() -> list[dict]:
    """Para el menú de la pantalla."""
    return [{"dato": d.clave, "nombre": d.etiqueta, "unidad": d.unidad, "tema": TEMAS[d.tema], "niveles": d.niveles,
             "giro": d.origen == "giro"}
            for tema in TEMAS for d in DATOS if d.tema == tema]
