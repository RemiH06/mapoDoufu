"""`python -m mapo_core.cli accesibilidad-tp`: la accesibilidad en transporte público, con r5
aparte (scripts/r5/accesibilidad_tp.sh). Ver accesibilidad_tp.py."""

from __future__ import annotations


def registrar(subparsers) -> None:
    p = subparsers.add_parser(
        "accesibilidad-tp", help="En transporte público, con r5 aparte (scripts/r5/accesibilidad_tp.sh)")
    p.add_argument("paso", choices=["preparar", "cargar"],
                   help="preparar: lugares, destinos y GTFS de un día; cargar: minutos.csv de r5")
    p.add_argument("--estado", required=True, help="cve_ent de 2 dígitos")
    p.add_argument("--carpeta", required=True, help="carpeta de trabajo, la misma en los dos pasos")
    p.add_argument("--gtfs", help="carpeta con los zip ya bajados (clave.zip); si falta uno, se baja")
    p.set_defaults(fn=correr)


async def correr(args) -> None:
    import json
    from pathlib import Path

    from mapo_core import accesibilidad, accesibilidad_tp, transporte
    from mapo_core.db import get_pool, inicializar_esquema

    await inicializar_esquema()
    carpeta = Path(args.carpeta)
    try:
        if args.paso == "preparar":
            datos = await accesibilidad_tp.preparar(await get_pool(), args.estado, carpeta,
                                                    gtfs=Path(args.gtfs) if args.gtfs else None)
            print(json.dumps(datos, ensure_ascii=False))
        else:
            await accesibilidad_tp.cargar(await get_pool(), args.estado, carpeta)
    except (accesibilidad.ConsultaInvalida, transporte.ArchivoInvalido, FileNotFoundError) as exc:
        raise SystemExit(str(exc)) from None
