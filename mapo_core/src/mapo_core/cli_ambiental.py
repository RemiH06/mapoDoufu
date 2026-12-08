"""Las fuentes ambientales del CLI (`python -m mapo_core.cli ambiental`): cada una se carga
de su crudo ya bajado por scripts/crudos-ambientales.sh y reemplaza la de antes."""

from __future__ import annotations

AMBIENTALES = {
    "acuiferos": ("ambiental_agua", "cargar_acuiferos"), "inegi_tematico": ("inegi_tematico", "cargar"),
    "renameca": ("ambiental_agua", "cargar_renameca"), "sina": ("sina", "cargar"),
    "repda": ("ambiental_agua", "cargar_repda"), "declaratorias": ("declaratorias", "cargar"),
    "retc": ("ambiental_emisiones", "cargar_retc"), "marginacion": ("marginacion_urbana", "cargar"),
    "siap": ("ambiental_municipal", "cargar_siap"), "renameca_historico": ("renameca_historico", "cargar"),
    "firms": ("ambiental_emisiones", "cargar_firms"), "sismos_usgs": ("riesgo_geologico", "cargar_usgs"),
    "uso_suelo": ("ambiental_territorio", "cargar_uso_suelo"), "geologia": ("riesgo_geologico", "cargar"),
    "anp": ("ambiental_territorio", "cargar_anp"), "sep": ("sep_escuelas", "cargar"),
    "sequia": ("ambiental_municipal", "cargar_sequia"),
    "defunciones": ("ambiental_municipal", "cargar_defunciones"), "morbilidad": ("morbilidad", "cargar"),
    "sinaica": ("sinaica", "cargar"), "era5": ("era5", "cargar"), "inegi_climas": ("inegi_climas", "cargar"),
    "inegi_extremos": ("inegi_extremos", "cargar"), "ciclones": ("ciclones", "cargar"),
    "entorno": ("entorno_urbano", "cargar"), "caminabilidad": ("caminabilidad", "cargar"),
    "ambiente_manzana": ("caminabilidad", "cargar_ambiente"), "sombra": ("sombra", "cargar"),
    "sombra_total": ("sombra", "cargar_total"), "viento": ("viento", "cargar"),
    "frentes": ("calles", "cargar_frentes")}


async def cargar(args) -> None:
    import importlib
    import json
    import time
    from pathlib import Path

    from mapo_core.crudos import CrudoFaltante
    from mapo_core.db import inicializar_esquema

    await inicializar_esquema()
    crudos = Path(args.crudos)
    fuentes = args.fuente.split(",") if args.fuente else list(AMBIENTALES)
    desconocidas = [f for f in fuentes if f not in AMBIENTALES]
    if desconocidas:
        raise SystemExit(f"Fuentes desconocidas: {', '.join(desconocidas)}. Hay: {', '.join(AMBIENTALES)}")
    for fuente in fuentes:
        modulo, funcion = AMBIENTALES[fuente]
        inicio = time.monotonic()
        try:
            resumen = await getattr(importlib.import_module(f"mapo_core.{modulo}"), funcion)(crudos)
        except CrudoFaltante as exc:
            raise SystemExit(f"No se cargó {fuente}: {exc}") from None
        print(f"{fuente} ({time.monotonic() - inicio:.0f} s): {json.dumps(resumen, ensure_ascii=False, default=str)}")
