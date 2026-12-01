"""Basura en todas las rutas: cada ruta de la app, con valores raros en cada campo
del cuerpo y en cada parámetro, no puede responder 500. Las rutas salen del
esquema de la app (no de una lista a mano), así que una ruta nueva entra sola.

La base es `mapo_test` casi vacía y OSRM es un falso que responde todo
alcanzable: lo que se busca aquí es lo que truena antes o alrededor de los
datos (validación, conversiones, NaN, números enormes), no las cifras."""

import json

import pytest
from fastapi.testclient import TestClient

from mapo_core.db import get_pool
from mapo_core.rutas.comun import get_osrm_client
from mapo_core.server import app

# Lo que vale la pena en cualquier campo de texto o número.
RAROS = ["", "²", "9" * 40, "{{7*7}}", "c:/Windows/system.ini", "zqa\"zqb'<zqx>", "-1", "1e308", "NaN", "\x00"]
NUMEROS = [0, -1, 10**40, 1e308, -1e308, 0.5]


class _OSRMFalso:
    """Todo a un minuto; una ruta en línea recta."""

    async def matriz_carretera(self, origenes, destinos=None, **_):
        destinos = destinos if destinos is not None else origenes
        return [[60.0] * len(destinos) for _ in origenes]

    async def duraciones_desde(self, origen, destinos, **_):
        return [60.0] * len(destinos)

    async def duraciones_matriz(self, puntos, *_, **__):
        n = len(puntos)
        return [[60.0] * n for _ in range(n)]

    async def ruta(self, puntos, **_):
        return {"distancia_m": 1000.0, "duracion_s": 60.0, "geometria": [list(p) for p in puntos]}

    async def aclose(self):
        pass


def _rutas() -> list[tuple[str, str, dict]]:
    esquema = app.openapi()
    salida = []
    for ruta, metodos in esquema["paths"].items():
        for metodo, op in metodos.items():
            salida.append((metodo.upper(), ruta, op))
    return salida


def _resolver(esquema: dict, raiz: dict) -> dict:
    if "$ref" in esquema:
        nombre = esquema["$ref"].rsplit("/", 1)[-1]
        return raiz["components"]["schemas"][nombre]
    return esquema


_PRIMITIVOS = {"number": 1.0, "boolean": False, "string": "14"}


def _ejemplo(esquema: dict, raiz: dict, profundidad: int = 0):
    """Un valor válido mínimo para el esquema: la base sobre la que se cambia un campo."""
    esquema = _resolver(esquema, raiz)
    for llave in ("default", "const"):
        if esquema.get(llave) is not None:
            return esquema[llave]
    if "enum" in esquema:
        return esquema["enum"][0]
    for llave in ("anyOf", "oneOf", "allOf"):
        if llave in esquema:
            opciones = [o for o in esquema[llave] if _resolver(o, raiz).get("type") != "null"] or esquema[llave]
            return _ejemplo(opciones[0], raiz, profundidad + 1)
    tipo = esquema.get("type")
    if tipo == "object" or "properties" in esquema:
        req = set(esquema.get("required", [])) if profundidad <= 4 else set()
        return {k: _ejemplo(v, raiz, profundidad + 1) for k, v in esquema.get("properties", {}).items() if k in req}
    if tipo == "integer":
        return max(1, esquema.get("minimum", esquema.get("exclusiveMinimum", 0) + 1))
    return [] if tipo == "array" else _PRIMITIVOS.get(tipo)


def _cuerpo(op: dict, raiz: dict) -> dict | None:
    contenido = op.get("requestBody", {}).get("content", {}).get("application/json")
    if not contenido:
        return None
    esquema = _resolver(contenido["schema"], raiz)
    base = _ejemplo(esquema, raiz)
    return base if isinstance(base, dict) else None


def _casos():
    raiz = app.openapi()
    for metodo, ruta, op in _rutas():
        if "{" in ruta:
            continue
        parametros = [p["name"] for p in op.get("parameters", []) if p.get("in") == "query"]
        cuerpo = _cuerpo(op, raiz)
        campos = []
        if cuerpo is not None:
            esquema = _resolver(op["requestBody"]["content"]["application/json"]["schema"], raiz)
            campos = list(esquema.get("properties", {}))
        for p in parametros:
            for raro in RAROS:
                yield pytest.param(metodo, ruta, {p: raro}, cuerpo, id=f"{metodo} {ruta} ?{p}={raro[:12]!r}")
        for campo in campos:
            for raro in RAROS + NUMEROS + [None, [], {}, ["zqx"] * 3, [[1e308, 1e308]]]:
                cambiado = {**(cuerpo or {}), campo: raro}
                yield pytest.param(metodo, ruta, {}, cambiado, id=f"{metodo} {ruta} {campo}={str(raro)[:12]!r}")
        if cuerpo is None and op.get("requestBody"):
            # Cuerpo binario (archivos): basura en bytes.
            for raro in (b"", b"\x00" * 10, b"PK\x03\x04" + b"\x00" * 30, b"II*\x00" + b"\xff" * 64):
                yield pytest.param(metodo, ruta, {}, raro, id=f"{metodo} {ruta} bytes={raro[:6]!r}")


@pytest.mark.asyncio
@pytest.mark.parametrize(("metodo", "ruta", "query", "cuerpo"), list(_casos()))
async def test_ninguna_ruta_responde_500_con_basura(pool_de_una_conexion, metodo, ruta, query, cuerpo):
    app.dependency_overrides[get_pool] = lambda: pool_de_una_conexion
    app.dependency_overrides[get_osrm_client] = lambda: _OSRMFalso()
    cliente = TestClient(app, raise_server_exceptions=False)
    if isinstance(cuerpo, bytes):
        respuesta = cliente.request(metodo, ruta, params=query, content=cuerpo)
    elif cuerpo is not None:
        # NaN e infinito como los escribiría alguien a mano (json.dumps los deja pasar).
        respuesta = cliente.request(metodo, ruta, params=query, content=json.dumps(cuerpo),
                                    headers={"content-type": "application/json"})
    else:
        respuesta = cliente.request(metodo, ruta, params=query)
    app.dependency_overrides.clear()
    assert respuesta.status_code < 500, respuesta.text[:300]
