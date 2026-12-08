"""Fecha de carga de cada tabla citable."""

from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg_pool import AsyncConnectionPool

from mapo_core.db import get_pool

router = APIRouter()


# Las tablas que se citan desde la app. Las que no traen versión propia se citan
# por la fecha en que se cargaron: DENUE cambia cada semestre con el mismo
# nombre (docs/producto/citar.md). La clave es lo único que llega de `mapo`.
TABLAS_CITABLES = {
    "censo": ("fuente_censo_poblacion", True),
    "denue": ("fuente_denue_negocios", True),
    "municipios": ("municipios", True),
    "eic2025": ("fuente_eic2025_vivienda", True),
    "eic2025_movilidad": ("fuente_eic2025_movilidad", True),
    "sniiv": ("fuente_sniiv_financiamiento", True),
    "shf": ("fuente_shf_ipv", False),
    "envi": ("fuente_envi2020_entidad", False),
    "precio": ("fuente_precio_estimado", True),
    "imss": ("fuente_imss_asegurados", True),
    "ce2024": ("fuente_ce2024_municipal", True),
    "efipem": ("fuente_efipem_municipal", True),
    "rezago": ("fuente_rezago_social_ageb", True),
    "marginacion": ("fuente_marginacion_ageb", True),
    "cngmd": ("fuente_cngmd_planeacion", True),
    "cngmd_gobierno": ("fuente_cngmd_gobierno", True),
    "entorno": ("fuente_entorno_manzana", True),
    "caminabilidad": ("fuente_caminabilidad_ageb", True),
    "ambiente_manzana": ("fuente_ambiente_manzana", False),
    "sombra": ("fuente_sombra_manzana", False),
    "sombra_total": ("fuente_sombra_total_manzana", False),
    "frentes": ("fuente_frentes_manzana", False),
    "viento": ("fuente_viento_ageb", True),
}


@router.get("/fuentes/carga")
async def fuentes_carga(
    tabla: str,
    cve_ent: str | None = Query(default=None, pattern=r"^\d{2}$"),
    pool: AsyncConnectionPool = Depends(get_pool),
) -> dict:
    """Fecha de la última carga de una tabla, del estado si la tabla es por
    estado. `null` si la tabla está vacía."""
    if tabla not in TABLAS_CITABLES:
        raise HTTPException(400, f"tabla desconocida: {tabla}")
    nombre, por_estado = TABLAS_CITABLES[tabla]
    filtro = " WHERE cve_ent = %(e)s" if por_estado and cve_ent else ""
    async with pool.connection() as conn:
        cursor = await conn.execute(f"SELECT max(actualizado)::date::text FROM {nombre}{filtro}", {"e": cve_ent})
        (fecha,) = await cursor.fetchone()
    return {"tabla": tabla, "cargada": fecha}
