"""Zonas que se parecen para metrópolis y estados (sesión 33). Ver docs/producto/perfil.md.

Cada zona se calcula como un dibujo (el perfil de la zona entera) y lo que solo existe por
municipio se suma, con reglas que dicen cuándo la suma no está completa y entonces no hay
dato. Se guarda en `similares_zonas` con nivel `estado` o `metropoli`; la consulta es la de
`similares.buscar`.
"""

from __future__ import annotations

import json

from mapo_core import perfil as perfil_zona
from mapo_core import similares
from mapo_core import zona as zona_comun
from mapo_core.perfil import filas_de


def sumar_municipales(municipales: list[dict]) -> dict:
    """Lo municipal de una zona grande. Censos Económicos y delitos, si todos sus municipios los tienen; IMSS, si
    su estado lo da por municipio (sin puestos, cero); hacienda, si todos reportaron el mismo año."""
    def todos(k):
        xs = [m.get(k) for m in municipales]
        return None if not xs or any(x is None for x in xs) else sum(xs)

    def los_que_hay(k):
        xs = [m[k] for m in municipales if m.get(k) is not None]
        return sum(xs) if xs else None

    anios = {m.get("anio_hacienda") for m in municipales}
    ingresos = todos("ingresos") if len(anios) == 1 and None not in anios else None
    imss = all(m.get("imss_estado") for m in municipales)
    masa, con_salario = (los_que_hay("masa"), los_que_hay("con_salario")) if imss else (None, None)
    return {"personal": todos("personal"), "vacb": todos("vacb"), "puestos": los_que_hay("puestos") if imss else None,
            "salario": masa / con_salario if masa is not None and con_salario else None,
            **{k: todos(k) for k in similares.DELITOS},
            "ingresos": ingresos, "predial": todos("predial") if ingresos is not None else None,
            "propios": 100 * todos("propios_monto") / ingresos if ingresos else None}


async def cargar(pool) -> dict:
    """Reemplaza las variables de los estados y las metrópolis: el perfil de la zona entera y lo municipal sumado."""
    async with pool.connection() as conn:
        zonas = [{"tipo": "estado", "cve_ent": f["cve_ent"]}
                 for f in await filas_de(conn, "SELECT cve_ent FROM entidades ORDER BY 1")]
        zonas += [{"tipo": "metropoli", "clave": f["clave"]}
                  for f in await filas_de(conn, "SELECT clave FROM metropolis ORDER BY 1")]
        filas, sin_datos = [], []
        for z in zonas:
            b = await perfil_zona.base(conn, z)
            if b is None:
                sin_datos.append(zona_comun.clave(z))
                continue
            r = b["resuelta"]
            denue = await perfil_zona.negocios(conn, z, b["muns"], True)
            # Con un estado de la zona sin DENUE, el conteo saldría corto.
            sectores = (None if denue is None or denue["estados_sin_denue"]
                        else {"total": denue["total_negocios"], **dict(denue["sectores"])})
            municipales = await similares._municipales(conn, b["muns"])
            v = similares.valores(b["censo"], b["km2"], sectores, b["servicios"],
                        sumar_municipales([municipales[m] for m in b["muns"]]))
            detalle = ("Estado" if z["tipo"] == "estado"
                       else "Metrópoli · " + ", ".join(sorted({m["estado"] for m in r["municipios"] if m["estado"]})))
            filas.append((z["tipo"], zona_comun.clave(z), r["nombre"], detalle, b["muns"][0][:2], b["muns"][0],
                          b["censo"].total("POBTOT"), json.dumps(v)))
        async with conn.transaction():
            await conn.execute("DELETE FROM similares_zonas WHERE nivel = ANY(%s)", (list(similares.AGREGADOS),))
            async with conn.cursor() as cur:
                async with cur.copy("COPY similares_zonas (nivel, clave, nombre, detalle, cve_ent, mun, pobtot,"
                                    " valores) FROM STDIN") as copia:
                    for f in filas:
                        await copia.write_row(f)
    return {"estados": sum(f[0] == "estado" for f in filas), "metropolis": sum(f[0] == "metropoli" for f in filas),
            "sin_datos": sin_datos}
