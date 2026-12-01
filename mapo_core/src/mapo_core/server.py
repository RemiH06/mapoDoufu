"""La app de mapo_core: monta las rutas de cada dominio (`mapo_core.rutas`)."""

import logging

import psycopg
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

from mapo_core.rutas import (
    accesibilidad,
    buscador,
    coloreado,
    datos,
    fuentes,
    geo,
    isocronas,
    logistica,
    metas,
    perfil,
    riesgos,
    transporte,
    vivienda,
    voronoi,
    zona,
)
from mapo_core.rutas.comun import get_osrm_client  # noqa: F401  (las pruebas lo sustituyen)

# Sin /docs ni /openapi.json: el único cliente es `mapo`, y la lista de
# rutas solo le serviría a quien llegara a la red interna.
app = FastAPI(title="mapo_core", docs_url=None, redoc_url=None, openapi_url=None)
_log = logging.getLogger("mapo_core")


@app.exception_handler(psycopg.OperationalError)
async def base_de_datos_no_disponible(request: Request, exc: psycopg.OperationalError) -> JSONResponse:
    # El texto de psycopg trae host, usuario y base: va al log, no a la respuesta.
    _log.error("Base no disponible en %s: %s", request.url.path, exc)
    return JSONResponse(
        status_code=503,
        content={"error": "La base de datos de mapo_core no esta disponible ahorita mismo."},
    )


@app.get("/salud")
def salud() -> dict[str, str]:
    return {"estado": "ok"}


for _modulo in (
    geo, datos, logistica, isocronas, voronoi, coloreado, perfil, buscador,
    vivienda, fuentes, zona, accesibilidad, transporte, riesgos, metas,
):
    app.include_router(_modulo.router)
