"""Lo que comparten varias rutas: el cliente de OSRM y la zona común de una petición."""

from fastapi import HTTPException
from psycopg_pool import AsyncConnectionPool

from mapo_core import zona as zona_comun
from mapo_core.osrm_client import OSRMClient

_osrm_client: OSRMClient | None = None


def get_osrm_client() -> OSRMClient:
    global _osrm_client
    if _osrm_client is None:
        _osrm_client = OSRMClient()
    return _osrm_client


TABLA_POR_NIVEL = {"municipio": "municipios", "ageb": "agebs"}


def zona_de(zona: str | None, cve_ent: str | None = None, cve_mun: str | None = None) -> dict:
    """La zona de una consulta: su clave (zona.py) o, como antes de la 29b, un estado
    y quizá un municipio. 422 si no hay ninguna o la clave no es válida."""
    if zona is None and cve_ent:
        zona = f"mun:{cve_ent}{cve_mun}" if cve_mun else f"ent:{cve_ent}"
    if zona is None:
        raise HTTPException(422, "hace falta una zona")
    try:
        return zona_comun.validar(zona)
    except zona_comun.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None


async def zona_resuelta(pool: AsyncConnectionPool, z: dict) -> dict:
    async with pool.connection() as conn:
        resuelta = await zona_comun.resolver(conn, z)
    if resuelta is None or not resuelta["estados"]:
        raise HTTPException(404, "No hay nada cargado en Mapo con esa zona.")
    return resuelta
