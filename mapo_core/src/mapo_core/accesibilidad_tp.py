"""Accesibilidad en transporte público (sesión 56). Ver docs/producto/accesibilidad.md,
"En transporte público".

r5 (Java) no va en la imagen de mapo_core: corre en su propio contenedor (scripts/r5/). Este
módulo pone lo que necesita y guarda lo que regresa, en tres pasos por estado:

1. `preparar`: lugares (solo en municipios con paradas de un GTFS), destinos (los ya
   guardados por `cli accesibilidad`, con los del vecino) y cada feed que toca la caja del
   estado, reducido a un día (transporte_r5.un_dia).
2. scripts/r5/calcular.py: minutos de cada lugar a cada destino, de 7 a 9 de la mañana, solo
   donde el transporte gana a ir a pie con el mismo r5.
3. `cargar`: el menor por lugar y servicio, contra los minutos a pie ya guardados.
"""

from __future__ import annotations

import csv
import datetime
import json
import time
from pathlib import Path

from psycopg_pool import AsyncConnectionPool

from mapo_core import transporte, transporte_r5
from mapo_core.accesibilidad import RED, SERVICIOS, ConsultaInvalida, lugares, vecinos_en_linea
from mapo_core.accesibilidad_destinos import MARGEN_VECINOS

MODO = "tp"
# r5 deja de buscar a los 120 minutos (accesibilidad.MAX_MINUTOS).
SALIDA = datetime.time(7, 0)
VENTANA_MIN = 120  # de 7 a 9, la hora pico de transporte.PICO


def servicios_tp() -> list[str]:
    return [c for c, s in SERVICIOS.items() if MODO in s.modos]


def dia_comun(hoy: datetime.date) -> datetime.date:
    """El miércoles que sigue: r5 calcula en una fecha y cada feed se pone en ella."""
    return hoy + datetime.timedelta(days=(2 - hoy.weekday()) % 7 or 7)


# Solo los feeds con frecuencias de verdad: los de relleno (la misma cantidad de pasadas en
# casi todas sus rutas, docs/fuentes/gtfs.md) no los usa el plano ni las paradas frecuentes,
# y con ellos r5 calcularía una espera inventada. En Oaxaca, la primaria salía "en
# transporte" en el 38 % de los lugares contra 2 a 11 % en los demás estados.
_UTIL = "f.feed <> 'osm' AND f.frecuencia_util"


async def cobertura(pool: AsyncConnectionPool, cve_ent: str) -> set[str]:
    """Municipios del estado con paradas de un GTFS con frecuencias de verdad."""
    async with pool.connection() as conn:
        cur = await conn.execute(
            f"""SELECT DISTINCT p.cve_mun FROM transporte_paradas p JOIN transporte_feeds f USING (feed)
                WHERE p.cve_ent = %s AND p.cve_mun IS NOT NULL AND {_UTIL}""", (cve_ent,))
        return {r[0] for r in await cur.fetchall()}


async def feeds_del_estado(pool: AsyncConnectionPool, cve_ent: str) -> list[str]:
    """Los feeds útiles con paradas en la caja del estado con su margen: la del OSRM a pie,
    que es la red que r5 recibe (el Metro para el Estado de México)."""
    async with pool.connection() as conn:
        cur = await conn.execute(
            f"""SELECT DISTINCT p.feed FROM transporte_paradas p JOIN transporte_feeds f USING (feed),
                  (SELECT ST_Expand(ST_Extent(geom)::geometry, %s) AS b FROM entidades WHERE cve_ent = %s) x
                WHERE {_UTIL} AND p.geom && x.b ORDER BY 1""", (MARGEN_VECINOS, cve_ent))
        return [r[0] for r in await cur.fetchall() if r[0] in transporte.FEEDS]


async def preparar(pool: AsyncConnectionPool, cve_ent: str, carpeta: Path, *, gtfs: Path | None = None,
                   hoy: datetime.date | None = None, avisar=print) -> dict:
    """Escribe en `carpeta` lugares.csv, destinos.csv, gtfs/*.zip y datos.json. `gtfs` es una
    carpeta con los zip ya bajados (clave.zip); si falta alguno, se baja."""
    hoy = hoy or datetime.date.today()
    cubiertos = await cobertura(pool, cve_ent)
    origenes = [o for o in await lugares(pool, cve_ent) if o["cve_mun"] in cubiertos]
    if not origenes:
        raise ConsultaInvalida(f"el estado {cve_ent} no tiene municipios con paradas de un GTFS"
                               " con frecuencias de verdad")
    claves = servicios_tp()
    async with pool.connection() as conn:
        cur = await conn.execute(
            "SELECT servicio, id, lat, lon FROM accesibilidad_destinos WHERE cve_ent = %s AND servicio = ANY(%s)",
            (cve_ent, claves))
        destinos = await cur.fetchall()
    faltan = sorted(set(claves) - {d[0] for d in destinos})
    if faltan:
        avisar(f"sin destinos guardados (correr antes cli accesibilidad): {', '.join(faltan)}")

    carpeta.mkdir(parents=True, exist_ok=True)
    with open(carpeta / "lugares.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["id", "lat", "lon"])
        w.writerows([o["clave"], o["lat"], o["lon"]] for o in origenes)
    with open(carpeta / "destinos.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["id", "lat", "lon"])
        # Un mismo punto puede ser destino de dos servicios: el id lleva el servicio.
        w.writerows([f"{s}|{i}", lat, lon] for s, i, lat, lon in destinos)

    dia = dia_comun(hoy)
    feeds = {}
    for clave in await feeds_del_estado(pool, cve_ent):
        feed = transporte.FEEDS[clave]
        zip_ = gtfs / f"{clave}.zip" if gtfs else None
        if zip_ is None or not zip_.exists():
            zip_, _ = transporte.descargar(feed, carpeta / "crudos", avisar)
        r = transporte_r5.un_dia(zip_, carpeta / "gtfs" / f"{clave}.zip", dia, feed.excluir_agencias, hoy)
        if not r["viajes"]:
            avisar(f"{clave}: sin viajes en ningún día, no entra")
            (carpeta / "gtfs" / f"{clave}.zip").unlink(missing_ok=True)
            continue
        feeds[clave] = {**r, "fecha_ref": r["fecha_ref"].isoformat()}
        avisar(f"{clave}: {r['rutas']} rutas, {r['viajes']} viajes del {r['fecha_ref']}")
    if not feeds:
        raise ConsultaInvalida(f"ningún GTFS con viajes toca el estado {cve_ent}")
    datos = {"cve_ent": cve_ent, "dia": dia.isoformat(), "salida": SALIDA.isoformat("minutes"),
             "ventana_min": VENTANA_MIN, "lugares": len(origenes), "destinos": len(destinos), "feeds": feeds}
    (carpeta / "datos.json").write_text(json.dumps(datos, ensure_ascii=False, indent=1), encoding="utf-8")
    return datos


def leer_minutos(ruta: Path) -> dict[tuple[str, str], tuple[float, str]]:
    """minutos.csv de scripts/r5/calcular.py: (lugar, servicio) -> (minutos, destino)."""
    salida = {}
    with open(ruta, newline="", encoding="utf-8") as fh:
        for f in csv.DictReader(fh):
            salida[(f["lugar"], f["servicio"])] = (float(f["minutos"]), f["destino"])
    return salida


def combinar(tp: tuple[float, str] | None, pie: tuple[float | None, str | None] | None):
    """El menor de los dos: a pie también es ir en transporte público (r5 lo considera,
    con su propio modelo de la calle). Sin r5 en 120 minutos, cuenta a pie, que puede pasar
    de 120 o no tener ruta. Regresa (minutos, destino)."""
    if pie is not None and pie[0] is not None and (tp is None or pie[0] <= tp[0]):
        return pie
    if tp is not None:
        return tp
    return (None, None)


async def cargar(pool: AsyncConnectionPool, cve_ent: str, carpeta: Path, avisar=print) -> list[dict]:
    """Guarda modo `tp` de cada servicio, cada uno en su propia transacción."""
    datos = json.loads((carpeta / "datos.json").read_text(encoding="utf-8"))
    if datos["cve_ent"] != cve_ent:
        raise ConsultaInvalida(f"{carpeta} es del estado {datos['cve_ent']}, no del {cve_ent}")
    minutos = leer_minutos(carpeta / "minutos.csv")
    cubiertos = await cobertura(pool, cve_ent)
    origenes = [o for o in await lugares(pool, cve_ent) if o["cve_mun"] in cubiertos]
    feeds = ", ".join(f"{k} del {v['fecha_ref']}" for k, v in datos["feeds"].items())
    red = f"{RED[MODO]}; GTFS {feeds}, salidas de {datos['salida']} a 9:00"
    resumen = []
    for clave in servicios_tp():
        inicio = time.monotonic()
        async with pool.connection() as conn:
            cur = await conn.execute(
                "SELECT clave, minutos, destino FROM accesibilidad_minutos"
                " WHERE cve_ent = %s AND servicio = %s AND modo = 'pie'", (cve_ent, clave))
            pie = {r[0]: (r[1], r[2]) for r in await cur.fetchall()}
            cur = await conn.execute(
                "SELECT id, lat, lon FROM accesibilidad_destinos WHERE cve_ent = %s AND servicio = %s",
                (cve_ent, clave))
            dest = [{"id": r[0], "lat": r[1], "lon": r[2]} for r in await cur.fetchall()]
            cur = await conn.execute("SELECT fuente, destinos FROM accesibilidad_cargas"
                                     " WHERE cve_ent = %s AND servicio = %s AND modo = 'pie'", (cve_ent, clave))
            carga_pie = await cur.fetchone()
        if not dest or carga_pie is None or not pie:
            avisar(f"{clave}: sin destinos o sin el cálculo a pie del estado, no se calcula")
            continue
        linea_m = vecinos_en_linea(origenes, dest)[0]
        filas, con_tp = [], 0
        for o, lm in zip(origenes, linea_m):
            tp = minutos.get((o["clave"], clave))
            m, d = combinar(None if tp is None else (tp[0], tp[1].split("|", 1)[1]), pie.get(o["clave"]))
            con_tp += tp is not None and m == tp[0]
            filas.append([cve_ent, clave, MODO, o["clave"], o["cve_mun"], m, d, round(float(lm), 1)])
        sin_ruta = sum(f[5] is None for f in filas)
        async with pool.connection() as conn:
            async with conn.transaction():
                await conn.execute("DELETE FROM accesibilidad_minutos WHERE cve_ent = %s AND servicio = %s"
                                   " AND modo = %s", (cve_ent, clave, MODO))
                async with conn.cursor() as cur:
                    async with cur.copy("COPY accesibilidad_minutos (cve_ent, servicio, modo, clave, cve_mun,"
                                        " minutos, destino, linea_m) FROM STDIN") as copia:
                        for f in filas:
                            await copia.write_row(f)
                segundos = round(time.monotonic() - inicio, 1)
                await conn.execute(
                    """INSERT INTO accesibilidad_cargas (cve_ent, servicio, modo, origenes, destinos, sin_ruta,
                                                         fuente, red, segundos)
                       VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                       ON CONFLICT (cve_ent, servicio, modo) DO UPDATE SET origenes = EXCLUDED.origenes,
                         destinos = EXCLUDED.destinos, sin_ruta = EXCLUDED.sin_ruta, fuente = EXCLUDED.fuente,
                         red = EXCLUDED.red, segundos = EXCLUDED.segundos, actualizado = now()""",
                    (cve_ent, clave, MODO, len(filas), carga_pie[1], sin_ruta, carga_pie[0], red, segundos))
        fila = {"servicio": clave, "modo": MODO, "origenes": len(filas), "en_transporte": con_tp,
                "sin_ruta": sin_ruta}
        avisar(json.dumps(fila, ensure_ascii=False))
        resumen.append(fila)
    return resumen
