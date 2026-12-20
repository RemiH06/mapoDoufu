"""Polígonos del marco geoestadístico y el censo por AGEB para pintarlos."""

from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel, Field

from mapo_core import caminabilidad, consultas, datos_propios, grados
from mapo_core.consultas import INDICADORES_CHOROPLETH, dibujo
from mapo_core.consultas import TOLERANCIA_SIMPLIFICACION as _TOLERANCIA_SIMPLIFICACION
from mapo_core.consultas import feature as _feature
from mapo_core.db import get_pool
from mapo_core.rutas.comun import TABLA_POR_NIVEL, zona_de

router = APIRouter()


def _geometria_sql(geometria: bool) -> str:
    """Las listas de nombres (selects de estado y municipio) no
    necesitan el poligono: con `geometria=false` la consulta no lo
    serializa y la respuesta baja de MB a KB."""
    return "ST_AsGeoJSON(ST_Simplify(geom, %(tolerancia)s, true), 5)" if geometria else "NULL"


@router.get("/geo/estados")
async def geo_estados(geometria: bool = True, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Los 32 estados, con su poligono real (propio de mapo_core, ya
    no un passthrough de Gaiarda)."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""SELECT cve_ent, nombre, {_geometria_sql(geometria)}
               FROM entidades ORDER BY cve_ent""",
            {"tolerancia": _TOLERANCIA_SIMPLIFICACION},
        )
        filas = await cursor.fetchall()

    features = [_feature(cve_ent, nombre, geom) for cve_ent, nombre, geom in filas]
    return {"type": "FeatureCollection", "features": features}


@router.get("/geo/municipios")
async def geo_municipios(
    cve_ent: str | None = None, geometria: bool = True, pool: AsyncConnectionPool = Depends(get_pool)
) -> dict:
    """Municipios, opcionalmente filtrados por estado, con su poligono real."""
    async with pool.connection() as conn:
        if cve_ent:
            cursor = await conn.execute(
                f"""SELECT cvegeo, cve_mun, nombre, {_geometria_sql(geometria)}
                   FROM municipios WHERE cve_ent = %(cve_ent)s ORDER BY cvegeo""",
                {"cve_ent": cve_ent, "tolerancia": _TOLERANCIA_SIMPLIFICACION},
            )
        else:
            cursor = await conn.execute(
                f"""SELECT cvegeo, cve_mun, nombre, {_geometria_sql(geometria)}
                   FROM municipios ORDER BY cvegeo""",
                {"tolerancia": _TOLERANCIA_SIMPLIFICACION},
            )
        filas = await cursor.fetchall()

    features = [_feature(cvegeo, nombre, geom, {"cve_mun": cve_mun}) for cvegeo, cve_mun, nombre, geom in filas]
    return {"type": "FeatureCollection", "features": features}


@router.get("/geo/agebs")
async def geo_agebs(
    cve_ent: str, cve_mun: str | None = None, pool: AsyncConnectionPool = Depends(get_pool)
) -> dict:
    """AGEBs urbanas, con su poligono real. `cve_ent` obligatorio:
    sin esto podrian ser decenas de miles de poligonos."""
    async with pool.connection() as conn:
        if cve_mun:
            cursor = await conn.execute(
                f"""SELECT cvegeo, ST_AsGeoJSON({dibujo()}, 5)
                   FROM agebs WHERE cve_ent = %(cve_ent)s AND cve_mun = %(cve_mun)s ORDER BY cvegeo""",
                {"cve_ent": cve_ent, "cve_mun": cve_mun, "tolerancia": _TOLERANCIA_SIMPLIFICACION},
            )
        else:
            cursor = await conn.execute(
                f"""SELECT cvegeo, ST_AsGeoJSON({dibujo()}, 5)
                   FROM agebs WHERE cve_ent = %(cve_ent)s ORDER BY cvegeo""",
                {"cve_ent": cve_ent, "tolerancia": _TOLERANCIA_SIMPLIFICACION},
            )
        filas = await cursor.fetchall()

    features = [_feature(cvegeo, cvegeo, geom) for cvegeo, geom in filas]
    return {"type": "FeatureCollection", "features": features}


class PeticionPorClave(BaseModel):
    nivel: Literal["municipio", "ageb"]
    claves: list[str] = Field(max_length=datos_propios.MAX_POLIGONOS)


@router.post("/geo/por_clave")
async def geo_por_clave(peticion: PeticionPorClave, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Polígonos de una lista de claves, de cualquier estado. La clave que
    no exista en el marco cargado simplemente no regresa."""
    async with pool.connection() as conn:
        cursor = await conn.execute(
            f"""SELECT cvegeo, ST_AsGeoJSON({dibujo()}, 5)
               FROM {TABLA_POR_NIVEL[peticion.nivel]} WHERE cvegeo = ANY(%(claves)s) ORDER BY cvegeo""",
            {"claves": peticion.claves, "tolerancia": _TOLERANCIA_SIMPLIFICACION},
        )
        filas = await cursor.fetchall()
    return {"type": "FeatureCollection", "features": [_feature(c, c, geom) for c, geom in filas]}


@router.get("/censo/choropleth")
async def censo_choropleth(
    indicador: str,
    zona: str | None = Query(default=None, max_length=6_000),
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    extra: list[str] = Query(default=[], max_length=consultas.MAX_EXTRAS),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Cruza los poligonos de AGEB con el Censo de Poblacion por AGEB,
    por cvegeo (propio de mapo_core, ya no un passthrough de Gaiarda).
    Con `zona`, los AGEB con su punto de dentro en ella; si no, los de un
    estado o un municipio, como antes. Si falta el censo de un AGEB, el
    poligono trae `valor_choropleth: null`, nunca se inventa un cero."""
    if indicador not in INDICADORES_CHOROPLETH:
        raise HTTPException(400, f"indicador invalido. Usa uno de: {sorted(INDICADORES_CHOROPLETH)}")
    if invalidas := [e for e in extra if e not in INDICADORES_CHOROPLETH and e not in consultas.DENOMINADORES_CENSO]:
        raise HTTPException(400, f"columna extra invalida: {invalidas}")

    if zona is None:
        if not cve_ent:
            raise HTTPException(422, "hace falta una zona")
        features = await consultas.coropleta(pool, indicador, cve_ent, [cve_mun] if cve_mun else None, extras=extra)
    else:
        features = await consultas.coropleta(pool, indicador, None, None, zona=zona_de(zona), extras=extra)
    return {"type": "FeatureCollection", "features": features}


@router.get("/grados/ageb")
async def grados_ageb(
    fuente: Literal["rezago", "marginacion"],
    zona: str = Query(max_length=6_000),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """El grado de rezago social (CONEVAL) o de marginación urbana (CONAPO) de cada AGEB
    de la zona, de 1 (muy bajo) a 5 (muy alto) en `valor_choropleth`; `null` donde la
    fuente no lo publica."""
    return {"type": "FeatureCollection", "features": await grados.agebs(pool, fuente, zona_de(zona))}


@router.get("/caminabilidad")
async def caminabilidad_capa(
    indicador: Literal[tuple(caminabilidad.INDICADORES)],  # type: ignore[valid-type]
    zona: str = Query(max_length=6_000),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Un componente de caminabilidad por manzana o por AGEB de la zona en `valor_choropleth`
    (`null` sin dato); `nivel` dice cuál. Por manzana, hasta `MAX_MANZANAS`: si no, 422."""
    try:
        features = await caminabilidad.capa(pool, indicador, zona_de(zona))
    except caminabilidad.ConsultaInvalida as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    return {"type": "FeatureCollection", "features": features}


@router.get("/caminabilidad/metropolis")
async def caminabilidad_metropolis(pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Las metrópolis con edificios y sombra por manzana, y las localidades fuera de ellas por estado."""
    return await caminabilidad.medidas(pool)


@router.get("/caminabilidad/centro")
async def caminabilidad_centro(
    zona: str = Query(max_length=6_000),
    lat: float = Query(ge=-90, le=90),
    lon: float = Query(ge=-180, le=180),
    oeste: float = Query(ge=-180, le=180),
    sur: float = Query(ge=-90, le=90),
    este: float = Query(ge=-180, le=180),
    norte: float = Query(ge=-90, le=90),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """A dónde acercar los edificios en 3D: `centro` ([lon, lat]) es donde vive más gente de lo
    que se ve de la zona; `null` si ya hay gente en el centro del plano (`lat`, `lon`) o si no hay
    edificios medidos a la vista."""
    return {"centro": await caminabilidad.centro_3d(pool, zona_de(zona), lat, lon, (oeste, sur, este, norte))}
