"""Revisión diaria de fuentes, que pide `mapo` (Mapo.Fuentes.Diario). Ver
docs/producto/actualizacion.md y `mapo_core.actualizacion`.

Solo la llama `mapo` por la red interna de Docker: mapo_core no publica puertos.
Una revisión a la vez; cada una corre como proceso aparte, sin el tope de memoria
del servidor (server.py) y sin bloquear las consultas."""

import asyncio
import json
import logging
import resource
import sys

from fastapi import APIRouter, Depends, HTTPException
from psycopg_pool import AsyncConnectionPool

from mapo_core import actualizacion, patrones, zonas
from mapo_core.db import get_pool

router = APIRouter()
_log = logging.getLogger("mapo_core.actualizacion")
_una_a_la_vez = asyncio.Lock()
# DENUE de un estado grande (Estado de México) es lo más lento.
TIEMPO_MAXIMO = 3 * 3600


@router.get("/interno/fuentes")
async def fuentes(pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    """Las fuentes que se revisan, con sus días y su última revisión."""
    catalogo = await actualizacion.catalogo(pool)
    ultimas = await actualizacion.ultimas(pool)
    return {"fuentes": [{"clave": f.clave, "titulo": f.titulo, "dias": list(f.dias), "ultima": ultimas.get(f.clave)}
                        for f in catalogo.values()]}


def _sin_tope_de_memoria() -> None:
    # El servidor fija solo el tope suave (server.py); el proceso de la carga lo sube al duro.
    _suave, duro = resource.getrlimit(resource.RLIMIT_AS)
    resource.setrlimit(resource.RLIMIT_AS, (duro, duro))


@router.post("/interno/fuentes/{clave}")
async def revisar(clave: str, pool: AsyncConnectionPool = Depends(get_pool)) -> dict:
    if clave not in await actualizacion.catalogo(pool):
        raise HTTPException(404, "fuente desconocida")
    if _una_a_la_vez.locked():
        raise HTTPException(409, "ya hay una revisión en curso")
    async with _una_a_la_vez:
        proceso = await asyncio.create_subprocess_exec(
            sys.executable, "-m", "mapo_core.actualizacion", clave,
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE, preexec_fn=_sin_tope_de_memoria)
        try:
            salida, errores = await asyncio.wait_for(proceso.communicate(), TIEMPO_MAXIMO)
        except TimeoutError:
            proceso.kill()
            await proceso.wait()
            _log.error("revisión de %s cortada a las %s s", clave, TIEMPO_MAXIMO)
            return {"fuente": clave, "resultado": "fallo", "avisos": [],
                    "detalle": {"error": f"pasó de {TIEMPO_MAXIMO // 3600} horas y se cortó"}}
    lineas = salida.decode(errors="replace").strip().splitlines()
    try:
        resultado = json.loads(lineas[-1])
    except (IndexError, json.JSONDecodeError):
        # Murió sin responder (memoria, señal): lo anterior se queda por la transacción.
        cola = errores.decode(errors="replace")[-2000:]
        _log.error("revisión de %s terminó con %s: %s", clave, proceso.returncode, cola)
        return {"fuente": clave, "resultado": "fallo", "avisos": [],
                "detalle": {"error": f"el proceso terminó con código {proceso.returncode}", "traza": cola}}
    _log.info("revisión de %s: %s", clave, resultado["resultado"])
    if resultado.get("resultado") == "recargada":
        _olvidar_resultados()
    return resultado


def _olvidar_resultados() -> None:
    """El buscador guarda zonas y patrones ya calculados en la memoria de este proceso;
    la recarga corrió en otro y no los ve. Sin esto había que reiniciar mapo_core."""
    patrones._guardados.clear()
    zonas._guardados.clear()
