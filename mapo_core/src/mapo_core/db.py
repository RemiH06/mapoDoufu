"""Conexion a la Postgres/PostGIS compartida con mapo (Elixir/Ecto).

mapo_core es dueno de sus propias tablas en esa misma base (nombres
que no chocan con las de Ecto: users, teams, team_memberships,
sesiones, anotaciones, invitaciones), sin pasar por Ecto para nada:
cada quien administra su parte con su propia herramienta. Sin ORM a
proposito, igual que el resto de mapo_core (vrp.py/isocronas.py/
voronoi.py son funciones + dataclasses directas, no un framework
pesado): SQL directo, funciones nativas de PostGIS.

Los poligonos viven directo en una columna `geometry`, no como ruta a
un archivo en disco (a diferencia del `geom_path` que usa Gaiarda):
un solo dato, fuente de verdad, sin necesitar un volumen aparte para
mapo_core (que hoy no tiene ninguno). El dibujo de AGEB y municipios
va simplificado en `geom_mapa`, calculado una vez por estado como
cobertura (`ST_CoverageSimplify`): simplificar cada poligono por su lado
abria huecos entre vecinos. Sin `geom_mapa`, se simplifica al leer
(`ST_Simplify` en la consulta).
"""

from __future__ import annotations

import os
from pathlib import Path

from psycopg_pool import AsyncConnectionPool

# El DDL de mapo_core por dominio, en el orden en que se aplica (esquema/*.sql).
_ESQUEMA = Path(__file__).parent / "esquema"
SCHEMA = "\n".join(p.read_text(encoding="utf-8") for p in sorted(_ESQUEMA.glob("*.sql")))


def _conninfo() -> str:
    host = os.environ.get("DATABASE_HOST", "localhost")
    dbname = os.environ.get("DATABASE_NAME", "mapo_dev")
    user = os.environ.get("DATABASE_USER", "postgres")
    password = os.environ.get("DATABASE_PASSWORD", "postgres")
    # Sin JIT: con punto en polígono contra una zona (zona.py) Postgres estima costos
    # enormes y compila 1.4 s una consulta que corre en 0.1 s (sesión 29b).
    opciones = "-c jit=off"
    if tiempo_consulta:
        opciones += f" -c statement_timeout={tiempo_consulta}"
    return f"host={host} dbname={dbname} user={user} password={password} options='{opciones}'"


# Tope de cada consulta. Solo lo fija el servidor (server.py): lo más que `mapo`
# espera una respuesta, porque pasado eso nadie la lee y solo ocupa la base. El CLI
# no lo tiene: sus cargas tardan lo que tarden.
tiempo_consulta: str | None = None


_pool: AsyncConnectionPool | None = None


async def get_pool() -> AsyncConnectionPool:
    global _pool
    if _pool is None:
        _pool = AsyncConnectionPool(_conninfo(), open=False)
        await _pool.open()
    return _pool


async def cerrar_pool() -> None:
    global _pool
    if _pool is not None:
        await _pool.close()
        _pool = None


async def inicializar_esquema(pool: AsyncConnectionPool | None = None) -> None:
    pool = pool or await get_pool()
    async with pool.connection() as conn:
        await conn.execute(SCHEMA)


async def esta_hecho(conn, clave: str) -> bool:
    cursor = await conn.execute(
        "SELECT 1 FROM descargas_checkpoint WHERE clave = %(clave)s", {"clave": clave}
    )
    return await cursor.fetchone() is not None


async def marcar_hecho(conn, clave: str) -> None:
    await conn.execute(
        """INSERT INTO descargas_checkpoint (clave) VALUES (%(clave)s)
           ON CONFLICT (clave) DO UPDATE SET completado_en = now()""",
        {"clave": clave},
    )
