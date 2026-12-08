"""La app de mapo_core: monta las rutas de cada dominio (`mapo_core.rutas`)."""

import logging
import os
import resource

import psycopg
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

from mapo_core import db
from mapo_core.rutas import (
    accesibilidad,
    buscador,
    coloreado,
    datos,
    fuentes,
    geo,
    interno,
    inventario,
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

# El receive_timeout más largo de `mapo` hacia aquí (vrp_zona, 150 s).
db.tiempo_consulta = "150s"

# Memoria del proceso del servidor: una petición que se pasa recibe MemoryError
# (500 de esa sola petición) en vez de llenar la VM que comparte con todo lo demás
# (sesión 30b). Va aquí y no como mem_limit del contenedor para no topar las
# cargas del CLI, que corren con `run` sobre el mismo servicio. Solo el tope suave:
# la revisión diaria de fuentes (rutas/interno.py) lo sube en su propio proceso.
if _gb := os.environ.get("MAPO_CORE_MEMORIA_GB"):
    _tope = int(float(_gb) * 1024**3)
    resource.setrlimit(resource.RLIMIT_AS, (_tope, resource.getrlimit(resource.RLIMIT_AS)[1]))


@app.exception_handler(psycopg.OperationalError)
async def base_de_datos_no_disponible(request: Request, exc: psycopg.OperationalError) -> JSONResponse:
    # El texto de psycopg trae host, usuario y base: va al log, no a la respuesta.
    _log.error("Base no disponible en %s: %s", request.url.path, exc)
    return JSONResponse(
        status_code=503,
        content={"error": "La base de datos de mapo_core no esta disponible ahorita mismo."},
    )


@app.exception_handler(psycopg.DataError)
async def dato_invalido(request: Request, exc: psycopg.DataError) -> JSONResponse:
    # Un valor que Postgres no acepta (un NUL en un texto, un número fuera de rango):
    # es error de quien pidió, no del servidor.
    _log.warning("Dato que la base no acepta en %s: %s", request.url.path, exc)
    return JSONResponse(status_code=422, content={"detail": "Un valor de la consulta no es válido."})


@app.exception_handler(psycopg.errors.QueryCanceled)
async def consulta_cancelada(request: Request, exc: psycopg.errors.QueryCanceled) -> JSONResponse:
    _log.warning("Consulta cortada por tiempo en %s", request.url.path)
    return JSONResponse(status_code=504, content={"detail": "La consulta tardó demasiado. Prueba con una zona más chica."})


@app.get("/salud")
def salud() -> dict[str, str]:
    return {"estado": "ok"}


for _modulo in (
    geo, datos, logistica, isocronas, voronoi, coloreado, perfil, buscador,
    vivienda, fuentes, zona, accesibilidad, transporte, riesgos, metas, interno, inventario,
):
    app.include_router(_modulo.router)
