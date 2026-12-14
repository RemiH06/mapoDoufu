"""Una plantilla completa -> capas y cifras (docs/producto/buscador.md), con las mismas
consultas del modo técnico (`consultas.py`, `listado.py`). Nunca un puntaje único: cada
cifra va con su fórmula y cada hueco de datos se dice."""

from __future__ import annotations

import asyncio

from mapo_core import buscador_contexto, consultas, listado, patrones, rubros
from mapo_core import zonas as zonas_candidatas
from mapo_core.buscador import INTENCIONES, NOMBRES_EDAD, Plantilla, PlantillaInvalida, faltantes
from mapo_core.buscador_listado import METAS
from mapo_core.isocronas import calcular_isocrona
from mapo_core.perfil import filas_de
from mapo_core.voronoi import calcular_voronoi

# Arriba de esto no se dibuja un punto por negocio: el navegador se traba y
# a escala de ciudad son una mancha. La cifra sí se da.
MAX_PUNTOS = 5000

def _validar(p: Plantilla) -> None:
    if p.intencion not in INTENCIONES:
        raise PlantillaInvalida("Falta la pregunta.", ["intencion"])
    if falta := faltantes(p):
        raise PlantillaInvalida("A la plantilla le faltan huecos: " + ", ".join(falta) + ".", falta)
    if p.rubro is not None and p.rubro not in rubros.rubros():
        raise PlantillaInvalida(f"Rubro desconocido: {p.rubro}.")
    if p.sector is not None and rubros.sectores().get(p.sector, {}).get("buscable") != "si":
        raise PlantillaInvalida(f"Sector desconocido o no buscable: {p.sector}.")
    if p.edad is not None and p.edad not in NOMBRES_EDAD:
        raise PlantillaInvalida(f"Grupo de edad desconocido: {p.edad}.")
    if p.meta is not None and p.meta not in METAS:
        raise PlantillaInvalida(f"Meta desconocida: {p.meta}.")


def _que(p: Plantilla) -> str:
    """Nombre de lo que se busca, como lo lee quien pregunta."""
    nombre = rubros.rubros()[p.rubro].nombre if p.rubro else rubros.sectores()[p.sector]["nombre"]
    return f"{nombre} (solo sector público)" if p.solo_publicos else nombre


def _unidad(p: Plantilla) -> tuple[str, str]:
    """(plural, singular). Una comisaría o un hospital público no son negocios."""
    sector = rubros.rubros()[p.rubro].sector if p.rubro else p.sector
    if p.solo_publicos or sector == "gobierno_y_seguridad":
        return "unidades", "unidad"
    return "negocios", "negocio"


def _puntos(lista) -> list[dict]:
    return [{"lat": n.lat, "lon": n.lon, "nombre": n.nombre} for n in lista]


async def resolver(pool, osrm, cve_ent: str, p: Plantilla) -> dict:
    _validar(p)
    if p.intencion == "perfil":
        zona = f"col:{p.colonia}" if p.colonia else f"mun:{cve_ent}{p.municipios[0]}"
        return {"intencion": "perfil", "perfil": {"zona": zona}}
    if p.intencion == "meta":
        # Se abre en /mapa, con su propia evaluación.
        return {"intencion": "meta", "meta": p.meta}
    if p.intencion in ("listado", "comparar"):
        return await _ordenar(pool, cve_ent, p)
    if p.intencion == "donde_contratar":
        return await _donde_contratar(pool, cve_ent, p)

    clases = rubros.clases_de(rubro=p.rubro, sector=p.sector, solo_publicos=p.solo_publicos)
    avisos = []
    if not clases:
        avisos.append(f"{_que(p)} no tiene ninguna clase de DENUE del sector público.")
    if p.rubro and rubros.rubros()[p.rubro].nota:
        avisos.append(rubros.rubros()[p.rubro].nota)

    if p.intencion == "cuantos_cerca":
        return await _cuantos_cerca(pool, osrm, p, clases, avisos)
    if p.colonia:
        return await _cuantos_en_colonia(pool, cve_ent, p, clases, avisos)
    return await _por_municipio(pool, cve_ent, p, clases, avisos)


async def _ordenar(pool, cve_ent: str, p: Plantilla) -> dict:
    """`listado` y `comparar` (listado.py)."""
    try:
        if p.intencion == "comparar":
            return await listado.comparar(pool, cve_ent, list(dict.fromkeys(p.municipios)))
        giro = p.dato == "giro"
        return await listado.consultar(
            pool,
            cve_ent,
            p.municipios,
            nivel=p.nivel,
            dato=p.dato,
            orden=p.orden,
            filtros=[f.model_dump() for f in p.filtros],
            clases=rubros.clases_de(rubro=p.rubro, sector=p.sector, solo_publicos=p.solo_publicos) if giro else None,
            giro=_que(p) if giro else None,
        )
    except listado.ConsultaInvalida as exc:
        raise PlantillaInvalida(str(exc)) from None


async def zonas(
    pool,
    osrm,
    cve_ent: str,
    p: Plantilla,
    *,
    indicador: str = "pobtot",
    minimo: float | None = None,
    minutos: float | None = None,
    orden: str = "indicador",
    sentido: str = "lejos",
) -> dict:
    """Zonas candidatas de un `donde_poner`: AGEB que cumplen criterios a la
    vista, sin puntaje (docs/producto/buscador.md)."""
    _validar(p)
    if p.intencion != "donde_poner":
        raise PlantillaInvalida("Las zonas candidatas son de la pregunta dónde poner.")
    if indicador not in zonas_candidatas.INDICADORES:
        raise PlantillaInvalida(f"Indicador desconocido: {indicador}.")

    clases = rubros.clases_de(rubro=p.rubro, sector=p.sector, solo_publicos=p.solo_publicos)
    try:
        return await zonas_candidatas.calcular(
            pool,
            osrm,
            cve_ent,
            p.municipios,
            clases,
            indicador=indicador,
            minimo=minimo,
            minutos=minutos,
            orden=orden,
            unidad=_unidad(p)[0],
            sentido=sentido,
        )
    except zonas_candidatas.DemasiadasZonas as exc:
        raise PlantillaInvalida(str(exc)) from None


async def patron(pool, cve_ent: str, p: Plantilla) -> dict:
    """Si el rubro se agrupa, en qué plazas, junto a qué y dónde, en los
    municipios de la pregunta (patrones.py). Para `donde_poner` y `cuantos`."""
    _validar(p)
    if p.intencion not in ("donde_poner", "cuantos") or p.colonia:
        raise PlantillaInvalida("El patrón es de las preguntas dónde poner y cuántos hay, por municipio.")
    clases = rubros.clases_de(rubro=p.rubro, sector=p.sector, solo_publicos=p.solo_publicos)
    try:
        resultado = await patrones.calcular(pool, cve_ent, p.municipios, clases)
    except patrones.DemasiadosNegocios as exc:
        raise PlantillaInvalida(str(exc)) from None
    return {**resultado, "que": _que(p), "unidad": _unidad(p)[0]}


async def _por_municipio(pool, cve_ent: str, p: Plantilla, clases: list[str], avisos: list[str]) -> dict:
    """`cuantos` y `donde_poner`: conteo por municipio y puntos; `donde_poner`
    agrega la población, habitantes por negocio, el Voronoi de la competencia
    y la coropleta de población."""
    censo = await consultas.censo_municipios(pool, cve_ent, p.municipios, "pobtot")
    if len(censo) != len(set(p.municipios)):
        raise PlantillaInvalida("Algún municipio no está en la base.")

    conteo = await consultas.conteo_por_municipio(pool, cve_ent, p.municipios, clases)
    puntos = await consultas.negocios(pool, cve_ent, p.municipios, clases=clases) if clases else []

    total = sum(conteo.values())
    if len(puntos) < total:
        avisos.append(f"{total - len(puntos)} {_unidad(p)[0]} sin ubicación en DENUE: cuentan, pero no se dibujan.")

    filas = []
    for cve in p.municipios:
        nombre, poblacion = censo.get(cve, (cve, None))
        filas.append({"cve_mun": cve, "nombre": nombre, "negocios": conteo[cve], "poblacion": poblacion})

    capas: dict = {}
    cifras: dict = {"que": _que(p), "unidad": _unidad(p)[0], "municipios": filas, "total_negocios": total}
    cifras |= await buscador_contexto.del_rubro(pool, cve_ent, p.municipios, p.rubro, p.sector)

    if p.intencion == "donde_poner":
        _habitantes_por_negocio(cifras, filas, avisos)
        cifras["formula"] = f"habitantes por {_unidad(p)[1]} = población total ÷ {_unidad(p)[0]} del rubro"
        capas["coropleta"] = {
            "geojson": {
                "type": "FeatureCollection",
                "features": await consultas.coropleta(pool, "pobtot", cve_ent, p.municipios),
            },
            "indicador": "pobtot",
            "etiqueta": "Población total",
        }
        capas["voronoi"] = await _voronoi(pool, cve_ent, p.municipios, puntos, avisos)
    elif len(puntos) > MAX_PUNTOS:
        avisos.append(f"Son {len(puntos)} {_unidad(p)[0]}: demasiados para dibujar uno por uno. Se dan las cifras.")
    else:
        capas["puntos"] = _puntos(puntos)

    return {"intencion": p.intencion, "capas": capas, "cifras": cifras, "avisos": avisos}


def _habitantes_por_negocio(cifras: dict, filas: list[dict], avisos: list[str]) -> None:
    """Razón con su fórmula a la vista, no una calificación (RNF5). Sin
    negocios o sin población, `null`: no se inventa."""
    for f in filas:
        f["habitantes_por_negocio"] = (
            round(f["poblacion"] / f["negocios"]) if f["negocios"] and f["poblacion"] is not None else None
        )
        if f["poblacion"] is None:
            avisos.append(f"{f['nombre']} no tiene población del censo cargada.")
    poblaciones = [f["poblacion"] for f in filas]
    cifras["total_poblacion"] = None if None in poblaciones else sum(poblaciones)
    cifras["habitantes_por_negocio"] = (
        round(cifras["total_poblacion"] / cifras["total_negocios"])
        if cifras["total_negocios"] and cifras["total_poblacion"] is not None
        else None
    )


async def _voronoi(pool, cve_ent: str, cve_muns: list[str], puntos, avisos: list[str]) -> dict | None:
    """Uno solo para todos los municipios, recortado a su unión: la
    competencia no se detiene en la frontera municipal (una florería de
    Zapopan le quita clientes a la de Guadalajara de enfrente)."""
    if aviso := consultas.aviso_voronoi(len(puntos)):
        avisos.append(aviso)
        return None
    limite = await consultas.limite_municipios(pool, cve_ent, cve_muns)
    try:
        resultado = await asyncio.to_thread(calcular_voronoi, puntos, limite=limite)
    except ValueError as exc:
        avisos.append(str(exc))
        return None
    return {"celdas": resultado.celdas, "metodo": resultado.metodo}


async def _cuantos_cerca(pool, osrm, p: Plantilla, clases: list[str], avisos: list[str]) -> dict:
    isocrona = await calcular_isocrona(osrm, p.lat, p.lon, p.minutos)
    if isocrona.metodo != "osrm_real":
        avisos.append("OSRM no respondió: el área es un círculo aproximado, no el alcance real por carretera.")
    dentro = await consultas.negocios_en_poligono(pool, isocrona.poligono, clases) if clases else []
    avisos.append("Solo se cuenta lo que trae ubicación en DENUE.")

    capas: dict = {"isocrona": {"poligono": isocrona.poligono, "metodo": isocrona.metodo}}
    if len(dentro) > MAX_PUNTOS:
        avisos.append(f"Son {len(dentro)} {_unidad(p)[0]}: demasiados para dibujar uno por uno.")
    else:
        capas["puntos"] = _puntos(dentro)

    return {
        "intencion": p.intencion,
        "capas": capas,
        "cifras": {
            "que": _que(p),
            "unidad": _unidad(p)[0],
            "total_negocios": len(dentro),
            "minutos": p.minutos,
            "metodo": isocrona.metodo,
        },
        "avisos": avisos,
    }


async def _cuantos_en_colonia(pool, cve_ent: str, p: Plantilla, clases: list[str], avisos: list[str]) -> dict:
    """Los negocios dentro del contorno de la colonia, con su gente."""
    async with pool.connection() as conn:
        filas = await filas_de(
            conn,
            """SELECT c.nombre, c.nom_mun, ST_AsGeoJSON(c.geom)::json AS geom, s.pobtot
               FROM colonias c LEFT JOIN similares_zonas s ON s.nivel = 'colonia' AND s.clave = 'col:' || c.cve_col
               WHERE c.cve_col = %(c)s AND c.cve_ent = %(e)s AND c.geom IS NOT NULL""",
            {"c": p.colonia, "e": cve_ent},
        )
    if not filas:
        raise PlantillaInvalida("Esa colonia no está en la base.")
    colonia = filas[0]
    dentro = await consultas.negocios_en_poligono(pool, colonia["geom"], clases) if clases else []
    avisos.append(
        "Solo se cuenta lo que trae ubicación en DENUE dentro del contorno de CONAPO: lo que está en la acera de "
        "enfrente ya es de otra colonia."
    )
    capas: dict = {"isocrona": {"poligono": colonia["geom"], "metodo": "colonia"}}
    if len(dentro) > MAX_PUNTOS:
        avisos.append(f"Son {len(dentro)} {_unidad(p)[0]}: demasiados para dibujar uno por uno.")
    else:
        capas["puntos"] = _puntos(dentro)
    return {
        "intencion": p.intencion,
        "capas": capas,
        "cifras": {
            "que": _que(p),
            "unidad": _unidad(p)[0],
            "total_negocios": len(dentro),
            "colonia": {"clave": f"col:{p.colonia}", "nombre": colonia["nombre"], "municipio": colonia["nom_mun"],
                        "poblacion": colonia["pobtot"]},
        },
        "avisos": avisos,
    }


async def _donde_contratar(pool, cve_ent: str, p: Plantilla) -> dict:
    censo = await consultas.censo_municipios(pool, cve_ent, p.municipios, p.edad)
    if len(censo) != len(set(p.municipios)):
        raise PlantillaInvalida("Algún municipio no está en la base.")
    filas = [
        {"cve_mun": cve, "nombre": censo.get(cve, (cve, None))[0], "poblacion": censo.get(cve, (cve, None))[1]}
        for cve in p.municipios
    ]
    avisos = [f"{f['nombre']} no tiene ese dato del censo cargado." for f in filas if f["poblacion"] is None]
    laboral = await consultas.laboral_de(pool, cve_ent)
    if laboral is None:
        avisos.append("No hay ningún trimestre de la ENOE cargado para el estado.")
    else:
        avisos.append("La desocupación es de todo el estado: la ENOE no es representativa por municipio.")

    return {
        "intencion": p.intencion,
        "capas": {
            "coropleta": {
                "geojson": {
                    "type": "FeatureCollection",
                    "features": await consultas.coropleta(pool, p.edad, cve_ent, p.municipios),
                },
                "indicador": p.edad,
                "etiqueta": f"Población de {NOMBRES_EDAD[p.edad]}",
            }
        },
        "cifras": {"que": f"Población de {NOMBRES_EDAD[p.edad]}", "municipios": filas, "laboral": laboral},
        "avisos": avisos,
    }
