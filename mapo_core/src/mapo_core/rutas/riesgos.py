"""Peligros de una zona, cada uno por separado."""

from fastapi import APIRouter, HTTPException, Query

from mapo_core import riesgos

router = APIRouter()


@router.get("/riesgos/capas")
async def riesgos_capas(
    zona: str = Query(max_length=6_000),
    peligros: str = Query(max_length=200),
    cerca_m: int = Query(default=1000),
    alrededor_km: int = Query(default=50),
) -> dict:
    """Lo que se dibuja de cada peligro pedido (claves separadas por coma), sin contar
    gente: el acetato "Riesgos" de /mapa."""
    try:
        resultado = await riesgos.capas(
            riesgos.zona_valida(clave=zona), riesgos.cerca_valido(cerca_m), riesgos.peligros_validos(peligros),
            riesgos.alrededor_valido(alrededor_km))
    except riesgos.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "la zona no toca nada cargado en Mapo")
    return resultado


@router.get("/riesgos/zona")
async def riesgos_zona(
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    cve_mun: str | None = Query(default=None, pattern=r"^\d{3}$"),
    lon: float | None = Query(default=None, ge=-119, le=-85),
    lat: float | None = Query(default=None, ge=14, le=33.5),
    radio_m: float | None = Query(default=None, ge=100, le=riesgos.RADIO_MAX_M),
    zona: str | None = Query(default=None, max_length=6_000),
    cerca_m: int = Query(default=1000),
    alrededor_km: int = Query(default=50),
) -> dict:
    """Cada peligro de la zona por separado, con la gente que vive dentro y cerca.
    `zona` es la clave de la zona común (zona.py). Ver docs/producto/vista-riesgos.md."""
    clave = zona
    try:
        zona = riesgos.zona_valida(cve_ent, cve_mun, lon, lat, radio_m, clave=clave)
        cerca = riesgos.cerca_valido(cerca_m)
        alrededor = riesgos.alrededor_valido(alrededor_km)
    except riesgos.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    try:
        resultado = await riesgos.resumen(zona, cerca, alrededor)
    except riesgos.ZonaInvalida as exc:
        raise HTTPException(422, str(exc)) from None
    if resultado is None:
        raise HTTPException(404, "municipio no encontrado")
    return resultado
