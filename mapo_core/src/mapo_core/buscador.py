"""Modo buscador (RF6, docs/producto/buscador.md).

Dos pasos, los dos deterministas:

1. `interpretar`: texto en español común -> una `Plantilla` (intención y
   parámetros de un conjunto cerrado) más lo que falta y lo que no se pudo
   entender. Sin modelo de lenguaje: normaliza, busca términos de la tabla de
   rubros, nombres de municipio, números con "minutos" o "años" y palabras de
   intención. No adivina: si dos rubros aparecen, no elige uno.
2. `buscador_resolver.resolver`: una plantilla completa -> capas y cifras, con
   las mismas consultas del modo técnico. Nunca un puntaje único: cada cifra va
   con su fórmula y cada hueco de datos se dice.

`entender` es `interpretar` más las colonias, que hay que buscar en la base.
"""

from __future__ import annotations

import re
from functools import cache
from typing import Literal

from pydantic import BaseModel, Field

from mapo_core import buscador_lectura as lectura
from mapo_core import buscador_listado as listado
from mapo_core import buscador_lugares as lugares
from mapo_core import consultas, listado_datos, rubros
from mapo_core.buscador_lectura import GRUPOS_EDAD, NOMBRES_EDAD  # noqa: F401 (las piden otros)
from mapo_core.listado import MAX_COMPARAR, MAX_FILTROS
from mapo_core import zonas as zonas_candidatas

INTENCIONES = {
    "donde_poner": "Dónde poner o dónde falta",
    "cuantos": "Contar negocios",
    "cuantos_cerca": "Contar negocios cerca de un punto",
    "donde_contratar": "Dónde buscar gente por edad",
    "listado": "Ordenar municipios o colonias por un dato",
    "comparar": "Comparar municipios",
    "perfil": "Cómo es un municipio o una colonia",
    "meta": "Abrir una meta guiada en el mapa",
}

_REQUISITOS = {
    "donde_poner": ("rubro", "municipios"),
    "cuantos": ("rubro", "municipios"),
    "cuantos_cerca": ("rubro", "punto", "minutos"),
    "donde_contratar": ("edad", "municipios"),
    "listado": ("nivel", "dato"),
    "comparar": ("varios",),
    "perfil": ("municipio",),
    "meta": ("meta",),
}


class Condicion(BaseModel):
    dato: str
    op: Literal[">=", "<="]
    valor: float


class Plantilla(BaseModel):
    intencion: str | None = None
    rubro: str | None = None
    sector: str | None = None
    municipios: list[str] = Field(default_factory=list)
    minutos: int | None = Field(default=None, gt=0)
    edad: str | None = None
    solo_publicos: bool = False
    lat: float | None = None
    lon: float | None = None
    # De "listado": qué dato, de qué lugares, en qué orden y con qué condiciones.
    dato: str | None = None
    nivel: Literal["municipio", "colonia"] | None = None
    orden: Literal["mas", "menos"] = "mas"
    filtros: list[Condicion] = Field(default_factory=list)
    # cve_col: en "cuantos" y "perfil" va en lugar de los municipios.
    colonia: str | None = None
    meta: str | None = None


class PlantillaInvalida(ValueError):
    """La plantilla no se puede resolver: le falta algo o trae un valor fuera
    del conjunto cerrado."""

    def __init__(self, mensaje: str, faltan: list[str] | None = None):
        super().__init__(mensaje)
        self.faltan = faltan or []


def faltantes(p: Plantilla) -> list[str]:
    """Huecos vacíos de la plantilla, en el orden en que se muestran."""
    if p.intencion is None:
        return ["intencion"]
    tiene = {
        "rubro": p.rubro is not None or p.sector is not None,
        "municipios": bool(p.municipios) or (p.intencion == "cuantos" and p.colonia is not None),
        "municipio": len(p.municipios) == 1 or p.colonia is not None,
        "varios": 2 <= len(set(p.municipios)) <= MAX_COMPARAR,
        "nivel": p.nivel is not None,
        "dato": p.dato is not None,
        "meta": p.meta is not None,
        "punto": p.lat is not None and p.lon is not None,
        "minutos": p.minutos is not None,
        "edad": p.edad is not None,
    }
    huecos = _REQUISITOS[p.intencion] + (("rubro",) if p.intencion == "listado" and p.dato == "giro" else ())
    return [r for r in huecos if not tiene[r]]


def catalogo() -> dict:
    """Lo que la pantalla necesita para las plantillas con huecos. `buscar`
    son el nombre y los sinónimos normalizados, para filtrar el menú de rubros
    con las mismas palabras que entiende el analizador."""

    def buscar(*terminos: str) -> str:
        return " | ".join(rubros.normalizar(t) for t in terminos if t)

    por_sector: dict[str, list[dict]] = {}
    for clave, r in rubros.rubros().items():
        por_sector.setdefault(r.sector, []).append(
            {"rubro": clave, "nombre": r.nombre, "buscar": buscar(r.nombre, *r.sinonimos)}
        )
    return {
        "intenciones": [{"intencion": k, "nombre": v, "huecos": list(_REQUISITOS[k])} for k, v in INTENCIONES.items()],
        "sectores": [
            {
                "sector": s,
                "nombre": f["nombre"],
                "buscar": buscar(f["nombre"], *f["sinonimos"].split("|")),
                "rubros": sorted(por_sector[s], key=lambda r: r["nombre"]),
            }
            for s, f in rubros.sectores().items()
            if f["buscable"] == "si"
        ],
        "edades": [{"edad": k, "nombre": v} for k, v in NOMBRES_EDAD.items()],
        "datos": listado_datos.catalogo(),
        "max_filtros": MAX_FILTROS,
        "max_comparar": MAX_COMPARAR,
        "indicadores_zonas": [{"indicador": k, "nombre": v} for k, v in zonas_candidatas.INDICADORES.items()],
    }


# --- Interpretar -------------------------------------------------------------


@cache
def _patrones_rubros() -> list[tuple[re.Pattern, str, str]]:
    return [(re.compile(lectura.patron(t)), tipo, clave) for t, (tipo, clave) in rubros.terminos().items()]


def _buscar_terminos(
    texto: str, cve_ent: str, municipios: list[tuple[str, str]], corregidos: list | None = None
) -> list[tuple[int, int, str, str]]:
    """Todas las coincidencias (inicio, fin, tipo, clave), y luego se quedan
    las más largas sin traslape: "tienda de mascotas" le gana al municipio
    Mascota, "San Juan de los Lagos" a "Lagos". Lo que se leyó por parecido
    (error de dedo) se agrega además a `corregidos`."""
    candidatos = []
    for patron, tipo, clave in _patrones_rubros():
        candidatos += [(m.start(), m.end(), tipo, clave) for m in patron.finditer(texto)]

    nombres = [(rubros.normalizar(n), cve) for cve, n in municipios]
    validos = {cve for cve, _ in municipios}
    nombres += [(a, cve) for a, cve in rubros.alias_municipios().get(cve_ent, []) if cve in validos]
    for nombre, cve in nombres:
        candidatos += [
            (m.start(), m.end(), "municipio", cve) for m in re.finditer(r"\b" + re.escape(nombre) + r"\b", texto)
        ]

    aceptados: list[tuple[int, int, str, str]] = []
    for c in sorted(candidatos, key=lambda c: (c[0] - c[1], c[0])):
        if all(c[1] <= a[0] or c[0] >= a[1] for a in aceptados):
            aceptados.append(c)
    vocabulario = list(rubros.terminos().items()) + [(n, ("municipio", cve)) for n, cve in nombres]
    parecidos = lectura.parecidos(texto, aceptados, vocabulario)
    if corregidos is not None:
        corregidos += parecidos
    return sorted(aceptados + parecidos)


def _nombre(tipo: str, clave: str, municipios: dict[str, str]) -> str:
    if tipo == "rubro":
        return rubros.rubros()[clave].nombre
    if tipo == "sector":
        return rubros.sectores()[clave]["nombre"]
    return municipios[clave]


def _avisos_de_marca(norm: str, encontrados: list[tuple[int, int, str, str]]) -> list[str]:
    """DENUE clasifica por giro: "oxxos" se resuelve como todos los minisúpers
    y hay que decirlo."""
    avisos = []
    for inicio, fin, tipo, clave in encontrados:
        if tipo != "rubro":
            continue
        rubro = rubros.rubros()[clave]
        if any(re.fullmatch(lectura.patron(rubros.normalizar(m)), norm[inicio:fin]) for m in rubro.marcas):
            avisos.append(
                f"DENUE clasifica por giro, no por marca: la cifra son todos los negocios de "
                f"{rubro.nombre}, no solo los de la marca que nombraste."
            )
    return avisos


def giro_tecnico(texto: str) -> tuple[list[str] | None, str | None]:
    """Interpreta el filtro "giro" del modo técnico: (clases exactas, nombre de
    lo reconocido). Un término de la tabla da su rubro o sector; si no, las
    clases que contienen el texto, sin importar acentos. Sin coincidencia da
    (None, None) y `consultas.negocios` cae al ILIKE, para clases que todavía
    no están en la tabla."""
    norm = rubros.normalizar(texto)
    encontrados = _buscar_terminos(norm, "", [])
    if len(encontrados) == 1 and encontrados[0][:2] == (0, len(norm)):
        _, _, tipo, clave = encontrados[0]
        return rubros.clases_de(**{tipo: clave}), _nombre(tipo, clave, {})
    return rubros.clases_con_texto(texto) or None, None


def _depurar(norm: str, encontrados: list, avisos: list[str]) -> tuple[list, bool]:
    """Quita lo que no es lo que parece: "zona metropolitana de Guadalajara" no
    es el municipio, y en "clínicas del gobierno" el gobierno dice público, no
    es otro rubro. Regresa lo encontrado y si quedó dicho público."""
    metropoli = [e for e in encontrados if e[2] == "municipio" and re.search(lectura.METROPOLI, norm[: e[0]])]
    if metropoli:
        avisos.append("Para una zona metropolitana, elígela en la zona de arriba.")
        encontrados = [e for e in encontrados if e not in metropoli]
    del_gobierno = [e for e in encontrados if e[3] == "oficina_de_gobierno" and re.search(r"\bdel?\s*$", norm[: e[0]])]
    if del_gobierno and any(e[2] == "rubro" and e[3] != "oficina_de_gobierno" for e in encontrados):
        return [e for e in encontrados if e not in del_gobierno], True
    return encontrados, False


def interpretar(texto: str, cve_ent: str, municipios: list[tuple[str, str]]) -> dict:
    """Texto libre -> plantilla con lo reconocido, lo que falta y los avisos.
    `municipios` son los (cve_mun, nombre) del estado elegido. `zona` es la que
    pide la pregunta si no es la de esos municipios: otro estado (y ahí hay que
    volver a preguntar con los suyos), todo este o una metrópoli."""
    norm = rubros.normalizar(texto)
    corregidos: list[tuple[int, int, str, str]] = []
    metro = lugares.metropoli(norm)
    sin_metro = listado.tapar(norm, *metro[:2]) if metro else norm
    encontrados = _buscar_terminos(sin_metro, cve_ent, municipios, corregidos)
    nombres_mun = dict(municipios)
    avisos: list[str] = []
    encontrados, por_gobierno = _depurar(sin_metro, encontrados, avisos)

    estado = None if metro or any(e[2] == "municipio" for e in encontrados) else lugares.estado(norm)
    zona, de_metro = _zona_pedida(cve_ent, estado, metro, nombres_mun, avisos)
    if zona and not zona.startswith((f"ent:{cve_ent}", f"zm:{cve_ent}")):
        return _respuesta(Plantilla(), avisos, [], zona)

    tapado = listado.tapar(sin_metro, *estado[:2]) if estado else sin_metro
    for inicio, fin, tipo, _ in encontrados:
        if tipo == "municipio":
            tapado = listado.tapar(tapado, inicio, fin)
    fuera = lectura.de_fuera(tapado)
    pide, meta = _pide_lista_o_meta(tapado, encontrados, len(de_metro)) if not fuera else (None, None)
    if pide:
        # "Descargas de agua" es el dato, no una purificadora.
        encontrados = [
            e
            for e in encontrados
            if e[2] == "municipio"
            or (pide.dato == "giro" and all(e[1] <= u[0] or e[0] >= u[1] for u in pide.usados))
        ]
        if pide.estado_entero:
            avisos.append("Van todos los municipios del estado, para ver cuál queda dónde.")
        if zona is None and (estado or pide.estado_entero):
            zona = f"ent:{cve_ent}"

    def de_tipo(tipo: str) -> list[str]:
        return list(dict.fromkeys(clave for _, _, t, clave in encontrados if t == tipo))

    p = Plantilla()
    if not (pide and pide.estado_entero):
        p.municipios = list(dict.fromkeys(de_metro + de_tipo("municipio")))

    rubros_vistos, sectores_vistos = de_tipo("rubro"), de_tipo("sector")
    if len(rubros_vistos) > 1:
        nombres = ", ".join(_nombre("rubro", r, nombres_mun) for r in rubros_vistos)
        avisos.append(f"Reconocí varios rubros ({nombres}); elige uno.")
    elif rubros_vistos:
        p.rubro = rubros_vistos[0]
        otros = [s for s in sectores_vistos if s != rubros.rubros()[p.rubro].sector]
        if otros:
            avisos.append(f"Se usa el rubro {_nombre('rubro', p.rubro, nombres_mun)}, no el sector entero.")
    elif len(sectores_vistos) > 1:
        nombres = ", ".join(_nombre("sector", s, nombres_mun) for s in sectores_vistos)
        avisos.append(f"Reconocí varios sectores ({nombres}); elige uno.")
    elif sectores_vistos:
        p.sector = sectores_vistos[0]

    # Lo ya reconocido como término no cuenta para el resto: "baños públicos"
    # es un rubro, no el filtro `solo_publicos`.
    resto = sin_metro
    for inicio, fin, _, _ in encontrados:
        resto = resto[:inicio] + " " * (fin - inicio) + resto[fin:]

    p.minutos = lectura.minutos(resto)
    p.edad, aviso_edad = lectura.edad(resto, contratar=bool(re.search(lectura.PALABRAS_INTENCION[1][1], resto)))
    if aviso_edad:
        avisos.append(aviso_edad)
    p.solo_publicos = por_gobierno or bool(
        re.search(lectura.PUBLICOS, resto) or re.search(lectura.IMPLICA_PUBLICOS, norm)
    )

    if fuera:
        avisos.append(fuera)
    elif meta:
        p.intencion, p.meta, p.solo_publicos, p.edad = "meta", meta, False, None
        if meta != "sucursal":  # La única que lleva giro.
            p.rubro = p.sector = None
            encontrados = [e for e in encontrados if e[2] not in ("rubro", "sector")]
    elif pide:
        _poner_listado(p, pide, avisos)
    else:
        p.intencion = lectura.intencion(resto)
    if p.intencion == "cuantos" and (p.minutos or re.search(lectura.CERCA, resto)):
        p.intencion = "cuantos_cerca"
    # Sin palabra de intención, minutos y edad solo caben en una.
    if p.intencion is None and p.minutos:
        p.intencion = "cuantos_cerca"
    if p.intencion is None and p.edad:
        p.intencion = "donde_contratar"

    if p.intencion == "perfil" and len(p.municipios) > 1:
        avisos.append("El perfil es de un municipio; elige cuál.")

    # Estas dos intenciones no usan rubro: se quita y se dice, no se ignora.
    if p.intencion in ("donde_contratar", "perfil") and (p.rubro or p.sector):
        nombre = _nombre("rubro" if p.rubro else "sector", p.rubro or p.sector, nombres_mun)
        avisos.append(
            f"El censo no dice quién trabaja en qué: se busca por edad, sin distinguir {nombre}."
            if p.intencion == "donde_contratar"
            else f"El perfil es del municipio entero, sin distinguir {nombre}."
        )
        p.rubro = p.sector = None

    avisos += _avisos_de_marca(sin_metro, encontrados)
    avisos += [
        f"Leí «{norm[i:f]}» como {_nombre(t, c, nombres_mun)}."
        for i, f, t, c in corregidos
        if (i, f, t, c) in encontrados
    ]

    if not encontrados and p.intencion is None and not fuera:
        avisos.append("No reconocí ninguna pregunta, rubro ni municipio. Llena la plantilla a mano.")

    reconocidos = [
        {"fragmento": norm[i:f], "tipo": t, "clave": c, "nombre": _nombre(t, c, nombres_mun)}
        for i, f, t, c in encontrados
    ]
    if de_metro:
        reconocidos.append(
            {"fragmento": norm[metro[0] : metro[1]], "tipo": "metropoli", "clave": metro[2]["clave"],
             "nombre": metro[2]["nombre"]}
        )
    ofrecida = listado.meta_ofrecida(norm, p.intencion, p.rubro or p.sector)
    return _respuesta(p, avisos, reconocidos, zona, ofrecida)


def _respuesta(
    p: Plantilla, avisos: list[str], reconocidos: list[dict], zona: str | None, meta_ofrecida: str | None = None
) -> dict:
    return {
        "plantilla": p.model_dump(),
        "faltan": faltantes(p),
        "avisos": avisos,
        "reconocidos": reconocidos,
        "zona": zona,
        "meta_ofrecida": meta_ofrecida,
        "colonias": [],
    }


def _zona_pedida(cve_ent: str, estado, metro, nombres_mun: dict, avisos: list[str]) -> tuple[str | None, list[str]]:
    """(zona que hay que poner, municipios de la metrópoli que son de este estado)."""
    if not metro:
        return (f"ent:{estado[2]}" if estado and estado[2] != cve_ent else None), []
    datos = metro[2]
    propios = [c[2:] for c in datos["cvegeos"] if c[:2] == cve_ent and c[2:] in nombres_mun]
    if len({c[:2] for c in datos["cvegeos"]}) == 1:
        return f"zm:{datos['clave']}", propios
    avisos.append(
        f"{datos['nombre']} cruza estados y el buscador trabaja dentro de uno: "
        + ("van solo sus municipios de este." if propios else "elige arriba uno de los suyos.")
    )
    return None, propios


def _pide_lista_o_meta(tapado: str, encontrados: list, de_metro: int) -> tuple[listado.Lectura | None, str | None]:
    """Si ordena o compara lugares, qué pide; y si lo suyo es una meta guiada, cuál. Una
    lista con su dato y su nivel gana: "municipios con más gente sin servicios de salud"."""
    de_rubro = [e[:2] for e in encontrados if e[2] != "municipio"]
    pide = listado.leer(tapado, de_rubro, de_metro + len(encontrados) - len(de_rubro))
    if pide and pide.dato and re.search(f"{listado.PIDE_COLONIAS}|{listado.PIDE_MUNICIPIOS}", tapado):
        return pide, None
    meta = listado.meta(tapado)
    return (None, meta) if meta else (pide, None)


def _poner_listado(p: Plantilla, pide: listado.Lectura, avisos: list[str]) -> None:
    p.intencion, p.dato, p.nivel, p.orden = pide.intencion, pide.dato, pide.nivel, pide.orden
    p.filtros = [Condicion(**f) for f in pide.filtros[:MAX_FILTROS]]
    p.minutos = p.edad = None
    avisos += pide.avisos
    if p.intencion == "comparar" and len(set(p.municipios)) > MAX_COMPARAR:
        avisos.append(f"Se comparan hasta {MAX_COMPARAR} municipios: quita los que sobran.")


# --- Colonias ----------------------------------------------------------------


async def entender(pool, texto: str, cve_ent: str) -> dict:
    """`interpretar`, y si la pregunta nombra una colonia, cuál es. Con varias del mismo
    nombre van todas en `colonias`, para que la elija quien pregunta."""
    municipios = await consultas.municipios_de(pool, cve_ent)
    r = interpretar(texto, cve_ent, municipios)
    p = r["plantilla"]
    if p["intencion"] not in ("cuantos", "perfil", "donde_poner", None) or r["zona"]:
        return r
    norm = tapado = rubros.normalizar(texto)
    for inicio, fin, tipo, _ in _buscar_terminos(norm, cve_ent, municipios):
        if tipo == "municipio":
            tapado = listado.tapar(tapado, inicio, fin)
    posibles, dicha = lugares.nombres_posibles(tapado)
    if not posibles or (not dicha and (p["municipios"] or p["intencion"] is None)):
        return r
    filas = await lugares.buscar_colonias(pool, cve_ent, p["municipios"], [n for _, _, n in posibles])
    if filas:
        nombre = filas[0]["norm"]
        inicio, fin = next((i, f) for i, f, n in posibles if n == nombre)
        sin_colonia = interpretar(norm[:inicio] + " " + norm[fin:], cve_ent, municipios)
        return _con_colonia(sin_colonia, [f for f in filas if f["norm"] == nombre])
    if dicha:
        r["avisos"].append(f"No encontré la colonia «{posibles[0][2]}» en el catálogo de CONAPO.")
        # Sin la colonia, los municipios contestarían otra cosa.
        if p["intencion"] != "donde_poner":
            r["plantilla"]["intencion"], r["faltan"] = None, ["intencion"]
    return r


def _con_colonia(r: dict, filas: list[dict]) -> dict:
    p = Plantilla(**r["plantilla"])
    nombre = filas[0]["nombre"]
    if p.intencion == "donde_poner":
        muns = sorted({f["cve_mun"] for f in filas})
        if len(muns) == 1:
            p.municipios = muns
            r["avisos"].append(
                f"Dónde poner se contesta por municipio: va {filas[0]['nom_mun']} entero, no solo {nombre}."
            )
    elif len(filas) == 1:
        p.colonia, p.municipios = filas[0]["cve_col"], []
        r["reconocidos"].append(
            {"fragmento": filas[0]["norm"], "tipo": "colonia", "clave": p.colonia,
             "nombre": f"{nombre}, {filas[0]['nom_mun']}"}
        )
    else:
        p.municipios = []
        r["colonias"] = [
            {"colonia": f["cve_col"], "nombre": f["nombre"], "municipio": f["nom_mun"], "poblacion": f["pobtot"]}
            for f in filas[: lugares.MAX_OPCIONES]
        ]
        sobran = len(filas) > lugares.MAX_OPCIONES
        r["avisos"].append(
            f"Hay {len(filas)} colonias que se llaman {nombre}: elige cuál."
            + (f" Salen las {lugares.MAX_OPCIONES} con más gente." if sobran else "")
        )
    return {**r, "plantilla": p.model_dump(), "faltan": faltantes(p)}
