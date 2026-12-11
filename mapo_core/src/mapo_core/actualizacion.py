"""Revisión diaria de fuentes (sesión 31). Ver docs/producto/actualizacion.md.

`mapo` (Mapo.Fuentes.Diario) pide cada mañana la lista de fuentes (`catalogo`) y,
una por una, que se revise (`POST /interno/fuentes/{clave}`). Revisar es: bajar la
fuente, sacar su huella (sha256 de lo bajado; de un zip, de lo que trae dentro) y
compararla con la de la última recarga. Si es la misma, no se toca nada. Si cambió,
se carga con el mismo código que usa el CLI, que reemplaza todo en una transacción:
una consulta a media recarga sigue viendo lo anterior, y si la carga falla, lo
anterior se queda.

Antes de reemplazar, cada fuente se compara con lo que ya hay: una que llega con
menos del 80 % de sus filas (`MINIMO`) no se carga, porque lo más probable es que
la descarga venga incompleta y no que la fuente haya perdido la quinta parte.

Fuera a propósito: IMSS (su portal bloquea a todo programa), SEPOMEX (semestral y
a mano), SESNSP y CLUES (archivos que se bajan a mano) y lo que no cambia (Censo
2020, Intercensal, ENVI). Cada revisión queda en `fuentes_revisiones`.

Se corre como proceso aparte (`python -m mapo_core.actualizacion <clave>`) y no
dentro del servidor: una carga de DENUE usa más memoria que el tope del servidor
y no debe detener las consultas.
"""

from __future__ import annotations

import asyncio
import datetime
import hashlib
import json
import sys
import tempfile
import traceback
import zipfile
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from psycopg_pool import AsyncConnectionPool

from mapo_core import inventario

MINIMO = 0.8
DIARIO: tuple[int, ...] = ()
LUNES = (1,)
# Un GTFS que vence en menos de esto se avisa aunque no haya cambiado.
AVISO_VIGENCIA = datetime.timedelta(days=30)


def hoy() -> datetime.date:
    """La fecha en México (UTC-6 todo el año desde 2022): el contenedor vive en UTC."""
    return (datetime.datetime.now(datetime.UTC) - datetime.timedelta(hours=6)).date()


@dataclass(frozen=True)
class Obtenido:
    huella: str
    datos: Any


@dataclass(frozen=True)
class Fuente:
    clave: str
    titulo: str
    dias: tuple[int, ...]  # días ISO (1 lunes) en que se revisa; vacío = diario
    obtener: Callable[[Path], Awaitable[Obtenido]]
    cargar: Callable[[AsyncConnectionPool, Any], Awaitable[dict]]
    avisos: Callable[[AsyncConnectionPool, str], Awaitable[list[str]]] | None = None


class MuyPocas(Exception):
    """La fuente trae menos del `MINIMO` de lo que ya hay: no se carga."""


def _sha(*partes: bytes) -> str:
    h = hashlib.sha256()
    for p in partes:
        h.update(p)
    return h.hexdigest()


def huella_zip(ruta: Path) -> str:
    """De lo que trae el zip (nombre, CRC y tamaño de cada archivo), no de sus bytes:
    un servidor que vuelve a empaquetar el mismo feed cada día no es un cambio."""
    with zipfile.ZipFile(ruta) as z:
        partes = sorted(f"{i.filename}:{i.CRC:08x}:{i.file_size}" for i in z.infolist() if not i.is_dir())
    return _sha("\n".join(partes).encode())


def _sha_json(datos) -> str:
    return _sha(json.dumps(datos, sort_keys=True, ensure_ascii=False, default=str).encode())


def revisar_minimo(nuevas: int, antes: int, que: str) -> None:
    if nuevas < MINIMO * antes:
        raise MuyPocas(f"{que}: {nuevas:,} filas contra {antes:,} de la carga anterior (menos del 80 %)")


async def _contar(pool: AsyncConnectionPool, sql: str, params=()) -> int:
    async with pool.connection() as conn:
        cursor = await conn.execute(sql, params)
        return (await cursor.fetchone())[0] or 0


# ---------------------------------------------------------------- combustible (diario)

async def _combustible_obtener(_carpeta: Path) -> Obtenido:
    from mapo_core import combustible

    estaciones, precios = await combustible.bajar()
    return Obtenido(_sha(estaciones, precios), (estaciones, precios))


async def _combustible_cargar(pool: AsyncConnectionPool, datos) -> dict:
    from mapo_core import combustible

    estaciones, precios = datos
    return await combustible.cargar(pool, estaciones, precios, hoy())


# ---------------------------------------------------------------- SHF y SNIIV (diario, API)

async def _shf_obtener(_carpeta: Path) -> Obtenido:
    from mapo_core import shf_ipv

    filas = await shf_ipv.bajar()
    return Obtenido(_sha_json(filas), filas)


async def _shf_cargar(pool: AsyncConnectionPool, filas) -> dict:
    from mapo_core import shf_ipv

    revisar_minimo(len(filas), await _contar(pool, "SELECT count(*) FROM fuente_shf_ipv"), "SHF")
    ultimo = max((f["anio"], f["trimestre"]) for f in filas)
    return {"filas": await shf_ipv.guardar(pool, filas), "ultimo_trimestre": f"{ultimo[0]}-T{ultimo[1]}"}


async def _sniiv_obtener(_carpeta: Path) -> Obtenido:
    from mapo_core import sniiv_financiamiento

    por_estado = await sniiv_financiamiento.bajar()
    return Obtenido(_sha_json(por_estado), por_estado)


async def _sniiv_cargar(pool: AsyncConnectionPool, por_estado) -> dict:
    from mapo_core import sniiv_financiamiento

    async with pool.connection() as conn:
        cursor = await conn.execute("SELECT cve_ent, count(*) FROM fuente_sniiv_financiamiento GROUP BY cve_ent")
        antes = dict(await cursor.fetchall())
    # Todos antes de tocar uno: un estado que llega corto detiene la recarga entera.
    for cve_ent, filas in por_estado.items():
        revisar_minimo(len(filas), antes.get(cve_ent, 0), f"SNIIV, estado {cve_ent}")
    conteo = await sniiv_financiamiento.guardar(pool, por_estado)
    return {"filas": sum(conteo.values()), "estados": len(conteo)}


# ---------------------------------------------------------------- GTFS (diario, uno por feed)

def _gtfs(clave: str) -> Fuente:
    async def obtener(carpeta: Path) -> Obtenido:
        from mapo_core import transporte

        archivo, url = await asyncio.to_thread(transporte.descargar, transporte.FEEDS[clave], carpeta, lambda _m: None)
        return Obtenido(huella_zip(archivo), (archivo, url))

    async def cargar(pool: AsyncConnectionPool, datos) -> dict:
        from mapo_core import transporte

        archivo, url = datos
        antes = await _contar(pool, "SELECT rutas FROM transporte_feeds WHERE feed = %s", (clave,))
        minimas = int(MINIMO * antes + 0.999)
        try:
            return await transporte.cargar_feed(pool, transporte.FEEDS[clave], archivo, url, rutas_minimas=minimas)
        except transporte.ArchivoInvalido as exc:
            raise MuyPocas(str(exc)) from None

    async def avisos(pool: AsyncConnectionPool, resultado: str) -> list[str]:
        async with pool.connection() as conn:
            cursor = await conn.execute("SELECT vigencia_fin FROM transporte_feeds WHERE feed = %s", (clave,))
            fila = await cursor.fetchone()
        salida = []
        fin = fila[0] if fila else None
        if fin and fin < hoy():
            salida.append(f"venció el {fin} y su productor no ha publicado otro")
        elif fin and fin - hoy() <= AVISO_VIGENCIA:
            salida.append(f"vence el {fin}")
        if resultado == "recargada":
            salida.append("recalcular las paradas en /accesibilidad de sus estados (cli accesibilidad)"
                          " y el transporte público (scripts/r5/accesibilidad_tp.sh)")
            if clave == "jal-setran":
                salida.append("volver a correr scripts/transporte/auditoria_zmg.py y copiar padron_zmg.csv")
        return salida

    from mapo_core import transporte

    return Fuente(f"gtfs:{clave}", f"GTFS {transporte.FEEDS[clave].titulo}", DIARIO, obtener, cargar,
                  avisos=avisos)


# ---------------------------------------------------------------- DENUE (lunes, uno por estado)

def _denue(cve_ent: str) -> Fuente:
    async def obtener(carpeta: Path) -> Obtenido:
        from mapo_core import denue_downloader

        ruta = carpeta / f"denue_{cve_ent}_csv.zip"
        await denue_downloader.descargar_zip(cve_ent, ruta)
        with open(ruta, "rb") as fh:
            if fh.read(2) != b"PK":
                raise denue_downloader.ArchivoInvalido("INEGI respondió algo que no es un zip")
        return Obtenido(huella_zip(ruta), ruta)

    async def cargar(pool: AsyncConnectionPool, ruta: Path) -> dict:
        from mapo_core import denue_downloader, rubros

        antes = await _contar(pool, "SELECT count(*) FROM fuente_denue_negocios WHERE cve_ent = %s", (cve_ent,))
        # cargar_zip suma sin borrar hasta el final; el conteo se revisa antes, leyendo el zip.
        nuevas = sum(1 for _ in denue_downloader.leer_zip(ruta, cve_ent))
        revisar_minimo(nuevas, antes, f"DENUE, estado {cve_ent}")
        total, borrados = await denue_downloader.cargar_zip(ruta, cve_ent)
        async with pool.connection() as conn:
            cursor = await conn.execute(
                "SELECT DISTINCT clase_actividad FROM fuente_denue_negocios"
                " WHERE cve_ent = %s AND clase_actividad IS NOT NULL", (cve_ent,))
            sin_rubro = rubros.sin_clasificar({f[0] for f in await cursor.fetchall()})
        return {"negocios": total, "borrados": borrados, "clases_sin_rubro": sin_rubro}

    return Fuente(f"denue:{cve_ent}", f"DENUE, estado {cve_ent}", LUNES, obtener, cargar)


def _avisos_de_detalle(fuente: str, detalle: dict) -> list[str]:
    """Lo que una recarga exitosa trae y alguien tiene que ver."""
    salida = []
    if fuente.startswith("denue:"):
        if detalle.get("borrados") is None:
            salida.append("más del 10 % de los negocios no vino: no se borró ninguno, revisar")
        if detalle.get("clases_sin_rubro"):
            salida.append(f"clases sin rubro, agregar a rubros/clases.csv: {', '.join(detalle['clases_sin_rubro'])}")
    return salida


async def catalogo(pool: AsyncConnectionPool) -> dict[str, Fuente]:
    from mapo_core import transporte

    fuentes = [
        Fuente("combustible", "Precios de combustible de la CRE", DIARIO, _combustible_obtener, _combustible_cargar),
        Fuente("shf", "Índice SHF de precios de la vivienda", DIARIO, _shf_obtener, _shf_cargar),
        Fuente("sniiv", "Financiamientos para vivienda del SNIIV", DIARIO, _sniiv_obtener, _sniiv_cargar),
        *(_gtfs(clave) for clave in transporte.FEEDS),
    ]
    # DENUE solo de los estados que ya están cargados: cargar uno nuevo es decisión aparte.
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT e.cve_ent FROM entidades e
               WHERE EXISTS (SELECT 1 FROM fuente_denue_negocios n WHERE n.cve_ent = e.cve_ent)
               ORDER BY e.cve_ent""")
        fuentes += [_denue(cve_ent) for (cve_ent,) in await cursor.fetchall()]
    return {f.clave: f for f in fuentes}


async def ultimas(pool: AsyncConnectionPool) -> dict[str, dict]:
    """La última revisión de cada fuente. Vacío si nunca hubo una: el servidor no crea
    tablas, y `fuentes_revisiones` nace con la primera revisión (inicializar_esquema)."""
    import psycopg

    async with pool.connection() as conn:
        try:
            cursor = await conn.execute(
                """SELECT DISTINCT ON (fuente) fuente, revisado_en, resultado
                   FROM fuentes_revisiones ORDER BY fuente, revisado_en DESC""")
        except psycopg.errors.UndefinedTable:
            return {}
        return {f: {"revisado_en": r.isoformat(), "resultado": res} for f, r, res in await cursor.fetchall()}


# Qué fuentes del inventario de /datos cambia cada recarga.
_INVENTARIO = {"gtfs": ["gtfs", "rutas"], "denue": ["denue"], "combustible": ["combustible"],
               "shf": ["shf_municipio", "shf_estado"], "sniiv": ["sniiv"]}


def inventario_de(clave: str) -> list[str]:
    return _INVENTARIO.get(clave.split(":")[0], [])


async def _huella_previa(pool: AsyncConnectionPool, fuente: Fuente) -> str | None:
    async with pool.connection() as conn:
        cursor = await conn.execute(
            """SELECT huella FROM fuentes_revisiones WHERE fuente = %s AND resultado = 'recargada'
               ORDER BY revisado_en DESC LIMIT 1""", (fuente.clave,))
        fila = await cursor.fetchone()
    return fila[0] if fila else None


async def revisar(pool: AsyncConnectionPool, fuente: Fuente) -> dict:
    """Baja, compara y, si cambió, recarga. Nunca lanza: un fallo es un resultado."""
    huella = None
    detalle: dict = {}
    try:
        previa = await _huella_previa(pool, fuente)
        with tempfile.TemporaryDirectory(prefix="mapo-fuente-") as carpeta:
            obtenido = await fuente.obtener(Path(carpeta))
            huella = obtenido.huella
            if huella == previa:
                resultado = "igual"
            else:
                detalle = await fuente.cargar(pool, obtenido.datos)
                resultado = "recargada"
    except Exception as exc:  # noqa: BLE001  cualquier error de una fuente se reporta, no tumba la revisión
        resultado = "fallo"
        detalle = {"error": f"{type(exc).__name__}: {exc}"[:2000]}
        if not isinstance(exc, MuyPocas):
            detalle["traza"] = traceback.format_exc(limit=6)[-4000:]
    avisos = _avisos_de_detalle(fuente.clave, detalle) if resultado == "recargada" else []
    if resultado == "recargada":
        try:
            await inventario.recalcular(pool, inventario_de(fuente.clave))
        except Exception as exc:  # noqa: BLE001  la carga ya quedó; solo /datos se atrasa
            avisos.append(f"no se pudo recalcular /datos: {exc}")
    if fuente.avisos:
        try:
            avisos += await fuente.avisos(pool, resultado)
        except Exception as exc:  # noqa: BLE001
            avisos.append(f"no se pudieron revisar sus avisos: {exc}")
    async with pool.connection() as conn:
        await conn.execute(
            """INSERT INTO fuentes_revisiones (fuente, resultado, huella, detalle, avisos)
               VALUES (%s, %s, %s, %s, %s)""",
            (fuente.clave, resultado, huella, json.dumps(detalle, ensure_ascii=False, default=str),
             json.dumps(avisos, ensure_ascii=False)))
    return {"fuente": fuente.clave, "titulo": fuente.titulo, "resultado": resultado, "huella": huella,
            "detalle": detalle, "avisos": avisos}


async def _main(clave: str) -> dict:
    from mapo_core.db import cerrar_pool, get_pool, inicializar_esquema

    pool = await get_pool()
    try:
        await inicializar_esquema(pool)
        fuentes = await catalogo(pool)
        if clave not in fuentes:
            return {"fuente": clave, "resultado": "fallo", "detalle": {"error": "fuente desconocida"}, "avisos": []}
        return await revisar(pool, fuentes[clave])
    finally:
        await cerrar_pool()


if __name__ == "__main__":
    # Una sola línea de JSON en stdout: la lee rutas/interno.py.
    if len(sys.argv) != 2:
        raise SystemExit("uso: python -m mapo_core.actualizacion <clave>")
    print(json.dumps(asyncio.run(_main(sys.argv[1])), ensure_ascii=False, default=str), flush=True)
