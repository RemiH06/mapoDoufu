"""Casetas de cobro para la logística (sesión 29i). Ver docs/fuentes/casetas.md.

Dos fuentes que no se conocen entre sí:
- Tarifas vigentes de CAPUFE por plaza y tramo, del PDF oficial (red FONADIN,
  Fideicomiso 358 Guadalajara-Colima, red concesionada que opera y puentes), leído con
  `scripts/casetas/tarifas_pdf.py`, con la fecha en que entró en vigor cada una. El
  PDF no trae claves de plaza: salen de la tabla vieja de datos.capufe.gob.mx (TSV que
  exportó Gaiarda), que ya no sirve para precios (Palmillas a $89 contra $113 vigentes).
  Las autopistas de otras concesionarias (La Joya, Tepatitlán, Ocotlán...) no publican
  tarifas abiertas.
- Las casetas de OpenStreetMap (`barrier=toll_booth` y `highway=toll_gantry`), sacadas
  del pbf de México con `scripts/casetas/extraer.py`. Traen lugar, no precio.

Se emparejan por nombre: el número de plaza que OSM suele poner ("Nro 42") solo cuenta
si el nombre también coincide, porque hay números con otra plaza ("Nro 140 LA
CARBONERA" contra "OJO CALIENTE (140)"). Sin empate, la caseta se cuenta y se dice
"sin tarifa conocida"; nunca se le inventa un precio.

Una plaza cobra distinto según el tramo que se pagó, así que la tarifa de una caseta
cruzada es un rango: la menor y la mayor de sus tramos para la clase del vehículo.
"""

from __future__ import annotations

import csv
import json
import math
import re
import unicodedata
from pathlib import Path

from psycopg_pool import AsyncConnectionPool

TOLERANCIA_M = 150  # de la caseta al tramo de cuota de la ruta: más lejos, no se toma
PASA_M = 25  # a esto o menos, la ruta pasa por la caseta (medido en GDL, CDMX y Querétaro)
JUNTAS_M = 600  # casetas a menos de esto dentro de un mismo tramo son la misma plaza
ANCLA_KM = 5
DISPERSION_KM = 20
CLASES = ("motocicleta", "automovil", "autobus_2_ejes", "camion_2_ejes", "camion_3_ejes",
          "camion_4_ejes", "camion_5_ejes", "camion_6_ejes")
# Casetas de OSM sin nombre, puestas a mano en su plaza por el lugar (2026-12-04,
# docs/fuentes/casetas.md): las del Fideicomiso 358, medidas sobre la ruta GDL-Colima de
# OSRM y con el tramo de cada plaza en el PDF. Las de dudas no van: A (km 38.6, a la
# altura de Acatlán) y la de cerca de Ciudad Guzmán, a 14 km de la autopista.
LUGARES = {
    **dict.fromkeys(("w564428212", "n8395386424", "n8395386425"), "n:ACATLAN"),  # km 45, tramo Acatlán-Atoyac
    **dict.fromkeys(("w564428233", "n8395384227", "n8395384228"), "n:SAYULATRONCAL"),  # km 96, Atoyac-Cd. Guzmán
    **dict.fromkeys(("w564428241", "n3453160532", "n8395365612"), "7"),  # km 161, San Marcos
}
_RE_PLAZA = re.compile(r"^(.*?)\s*\((\w+)\)\s*$")
_RE_NUMERO = re.compile(r"\b(?:NRO|NO|NUMERO|N)\s*(\d+[A-Z]?)\b")
_RE_NO_ES_CASETA = re.compile(r"INSPECCION|CHECK ?POINT|REVISION|ADUANA|FITOSANITAR")
# Palabras que no distinguen una plaza de otra.
_RELLENO = {"CASETA", "CASERA", "PLAZA", "DE", "DEL", "COBRO", "COBROS", "CABINA", "PEAJE", "NRO", "NO",
            "NUMERO", "N", "KM", "PUENTE", "INTERNACIONAL", "LINEA", "AUX", "A1", "A2"}


class ArchivoInvalido(Exception):
    pass


def _norm(texto: str) -> str:
    texto = unicodedata.normalize("NFKD", texto).encode("ascii", "ignore").decode().upper()
    return re.sub(r"[^A-Z0-9]+", " ", texto).strip()


def _palabras(texto: str) -> list[str]:
    """Las palabras que distinguen una plaza: sin relleno, kilómetros ni números."""
    t = re.sub(r"\bKM\s*\d+(\s*\d+)?", " ", _norm(texto))
    return [p for p in t.split() if p not in _RELLENO and not p.isdigit()]


def _nucleo(texto: str) -> str:
    """El nombre sin relleno, sin kilómetros y pegado: "Caseta de Cobro Nro 42
    LAPIEDAD Km 3+100" y "PUENTE LA PIEDAD" dan LAPIEDAD."""
    return "".join(_palabras(texto))


def _pegados(palabras: list[str]) -> set[str]:
    """Cada tira de palabras seguidas, pegada: "LA PIEDAD" da LA, PIEDAD y LAPIEDAD.
    Así ACATLAN no queda dentro de AHUACATLAN, pero LAPIEDAD sí es LA PIEDAD."""
    return {"".join(palabras[i:j]) for i in range(len(palabras)) for j in range(i + 1, len(palabras) + 1)}


def leer_claves(ruta: Path) -> dict[str, str]:
    """Clave a nombre de plaza, de la primera columna del TSV de datos.capufe.gob.mx
    (`ACAYUCAN (119)`). Solo para el número que OSM suele poner en el nombre."""
    claves = {}
    for f in csv.reader(Path(ruta).read_text(encoding="utf-8-sig").splitlines()[1:], delimiter="	"):
        if f and (m := _RE_PLAZA.match(f[0])):
            claves[m.group(2)] = m.group(1).strip()
    if len(claves) < 50:
        raise ArchivoInvalido(f"solo {len(claves)} claves de plaza: el TSV de CAPUFE trae más de 100")
    return claves


def leer_tarifas(ruta: Path, claves: dict[str, str]) -> list[dict]:
    """La salida de scripts/casetas/tarifas_pdf.py, con la clave de cada plaza: la del
    catálogo si el nombre coincide ("ACAYUCAN (SAYULA)" es ACAYUCAN, 119), o su nombre
    (`n:PALMILLASBIS`) si no está en él."""
    datos = json.loads(Path(ruta).read_text(encoding="utf-8"))
    if not isinstance(datos, list) or not datos or "tarifas" not in datos[0]:
        raise ArchivoInvalido("no parece la salida de scripts/casetas/tarifas_pdf.py")
    por_nucleo: dict[str, list[str]] = {}
    for clave, nombre in claves.items():
        por_nucleo.setdefault(_nucleo(nombre), []).append(clave)
    salida = []
    for f in datos:
        nucleo = _nucleo(re.sub(r"\(.*?\)", " ", f["plaza"]))
        en_catalogo = por_nucleo.get(nucleo, [])
        clave = en_catalogo[0] if len(en_catalogo) == 1 else f"n:{nucleo}"
        salida.append({"plaza_clave": clave, "plaza_nombre": f["plaza"], "tramo": f["tramo"], "red": f["red"],
                       "sentido": f.get("sentido"), "vigente_desde": f["vigente_desde"], "tarifas": f["tarifas"]})
    return salida


def emparejar(nombre: str | None, plazas: dict[str, str]) -> tuple[str | None, str | None]:
    """(clave de plaza de CAPUFE, cómo se emparejó) para el nombre de una caseta de OSM.
    `plazas` va de clave a nombre. Número y nombre, o el nombre si solo una plaza lo
    tiene; con dudas, nada."""
    if not nombre:
        return None, None
    norm = _norm(nombre)
    tiras = _pegados(_palabras(nombre))
    nucleo = _nucleo(nombre)

    def directa(nombre_plaza: str) -> bool:
        np_ = _nucleo(nombre_plaza)
        return len(np_) >= 4 and np_ in tiras

    def inversa(nombre_plaza: str) -> bool:
        # "Nopala" dentro de SAN MATEO NOPALA, solo si cubre casi todo: si no,
        # "Caseta de acceso" sería ACCESO A LA REFINERÍA.
        np_ = _nucleo(nombre_plaza)
        return len(nucleo) >= 5 and nucleo in _pegados(_palabras(nombre_plaza)) and len(nucleo) >= 0.6 * len(np_)

    numero = _RE_NUMERO.search(norm)
    if numero and numero.group(1) in plazas:
        # Un número de otra plaza ("No. 184 ALPUYECA" es la 184, en el mismo km que
        # la 101 de Alpuyeca) no deja emparejar por nombre.
        p_ = plazas[numero.group(1)]
        return (numero.group(1), "número y nombre") if directa(p_) or inversa(p_) else (None, None)
    # Primero las plazas cuyo nombre entero está en el de OSM ("Palmillas" es
    # PALMILLAS, no PALMILLAS BIS); al revés, solo si no hay ninguna.
    candidatas = [c for c, n in plazas.items() if directa(n)] or [c for c, n in plazas.items() if inversa(n)]
    # "SAN MARCOS" y "SAN MARCOS BIS" dentro de "San Marcos Bis": gana el más largo.
    if len(candidatas) > 1:
        largo = max(len(_nucleo(plazas[c])) for c in candidatas)
        candidatas = [c for c in candidatas if len(_nucleo(plazas[c])) == largo]
    # Dos plazas con el mismo nombre (ESPERANZA 27 y 150): sin número no se sabe cuál.
    return (candidatas[0], "nombre") if len(candidatas) == 1 else (None, None)


def leer_osm(ruta: Path) -> list[dict]:
    """La salida de scripts/casetas/extraer.py: [{osm, lat, lon, tags}]."""
    datos = json.loads(Path(ruta).read_text(encoding="utf-8"))
    if not isinstance(datos, list) or not datos or "tags" not in datos[0]:
        raise ArchivoInvalido("no parece la salida de scripts/casetas/extraer.py")
    salida = []
    for e in datos:
        t = e["tags"]
        nombre = t.get("name")
        if t.get("fee") == "no" or (nombre and _RE_NO_ES_CASETA.search(_norm(nombre))):
            continue
        salida.append({"osm_id": e["osm"], "lat": e["lat"], "lon": e["lon"], "nombre": nombre,
                       "operador": t.get("operator"), "tipo": "arco" if t.get("highway") == "toll_gantry" else "caseta"})
    return salida


async def cargar(pool: AsyncConnectionPool, tarifas: Path, claves: Path, osm: Path, fecha_osm: str) -> dict:
    filas = leer_tarifas(tarifas, leer_claves(claves))
    if len(filas) < 150:
        raise ArchivoInvalido(f"solo {len(filas)} tramos: el PDF de CAPUFE de 2026 trae 236")
    casetas = leer_osm(osm)
    # Sin lo de entre paréntesis: "ACAYUCAN (SAYULA)" se llama ACAYUCAN en OSM.
    plazas = {f["plaza_clave"]: re.sub(r"\(.*?\)", " ", f["plaza_nombre"]).strip() for f in filas}
    for c in casetas:
        c["plaza_clave"], c["empate"] = emparejar(c["nombre"], plazas)
    depurar(casetas)
    for c in casetas:
        if not c["plaza_clave"] and c["osm_id"] in LUGARES:
            c["plaza_clave"], c["empate"] = LUGARES[c["osm_id"]], "lugar"

    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("DELETE FROM fuente_casetas_tarifas")
            await conn.execute("DELETE FROM fuente_casetas_osm")
            async with conn.cursor() as cur:
                async with cur.copy("COPY fuente_casetas_tarifas (plaza_clave, plaza_nombre, tramo, red, sentido,"
                                    " tarifas, vigente_desde) FROM STDIN") as copia:
                    for f in filas:
                        await copia.write_row([f["plaza_clave"], f["plaza_nombre"], f["tramo"], f["red"], f["sentido"],
                                               json.dumps(f["tarifas"]), f["vigente_desde"]])
                await cur.executemany(
                    """INSERT INTO fuente_casetas_osm (osm_id, nombre, operador, tipo, plaza_clave, empate, fecha, geom)
                       VALUES (%(osm_id)s, %(nombre)s, %(operador)s, %(tipo)s, %(plaza_clave)s, %(empate)s,
                               %(fecha)s, ST_SetSRID(ST_MakePoint(%(lon)s, %(lat)s), 4326))
                       ON CONFLICT (osm_id) DO NOTHING""",
                    [{**c, "fecha": fecha_osm} for c in casetas])
    emparejadas = [c for c in casetas if c["plaza_clave"]]
    return {
        "tramos_capufe": len(filas), "plazas_capufe": len(plazas),
        "plazas_con_clave": len({f["plaza_clave"] for f in filas if not f["plaza_clave"].startswith("n:")}), "casetas_osm": len(casetas),
        "osm_con_nombre": sum(1 for c in casetas if c["nombre"]),
        "osm_emparejadas": len(emparejadas),
        "plazas_con_lugar": len({c["plaza_clave"] for c in emparejadas}),
        "por_numero_y_nombre": sum(1 for c in emparejadas if c["empate"] == "número y nombre"),
    }


def depurar(casetas: list[dict]) -> None:
    """Quita el empate por nombre que el lugar contradice: una plaza está en un solo
    sitio. Si la plaza tiene casetas emparejadas por número, las de solo nombre deben
    quedar a `ANCLA_KM` de alguna; si no, todas a `DISPERSION_KM` entre sí, o ninguna
    se queda (dos "Aeropuerto" en ciudades distintas no son la misma plaza)."""
    por_plaza: dict[str, list[dict]] = {}
    for c in casetas:
        if c["plaza_clave"]:
            por_plaza.setdefault(c["plaza_clave"], []).append(c)
    for grupo in por_plaza.values():
        anclas = [c for c in grupo if c["empate"] == "número y nombre"]
        if anclas:
            dudosas = [c for c in grupo if c["empate"] == "nombre"
                       and min(_metros((a["lon"], a["lat"]), (c["lon"], c["lat"])) for a in anclas) > ANCLA_KM * 1000]
        elif max(_metros((a["lon"], a["lat"]), (b["lon"], b["lat"])) for a in grupo for b in grupo) > DISPERSION_KM * 1000:
            dudosas = grupo
        else:
            dudosas = []
        for c in dudosas:
            c["plaza_clave"], c["empate"] = None, None


async def en_ruta(conn, cuota: dict | None, clase: str) -> dict:
    """Las casetas de los tramos de cuota de una ruta (MultiLineString de
    `OSRMClient.ruta`) y lo que cobran a `clase`. Cada tramo de cuota seguido es una
    pasada: ir y volver por la misma autopista cruza la plaza dos veces y paga dos.

    Una plaza "cruza" si alguna de sus casetas queda a `PASA_M` o menos de la ruta (la
    ruta va por uno de sus carriles); si la más cercana queda más lejos, hasta
    `TOLERANCIA_M`, es "cerca": casi siempre la de una rampa de salida, que no se paga
    sin salir, pero a veces una troncal mapeada a un lado. Por eso `min` suma solo las
    que cruza y `max` también las cercanas.

    Regresa `casetas` (en orden de la ruta: nombre, plaza, tarifa_min, tarifa_max,
    cruza), `min`, `max`, `sin_tarifa` y `cerca` (cuántas son dudosas)."""
    vacio = {"casetas": [], "min": 0.0, "max": 0.0, "sin_tarifa": 0, "cerca": 0}
    if clase not in CLASES:
        raise ValueError(f"clase de vehículo desconocida: {clase}")
    if not cuota or not cuota.get("coordinates"):
        return vacio
    cursor = await conn.execute(
        """WITH r AS (SELECT (ST_Dump(ST_SetSRID(ST_GeomFromGeoJSON(%(cuota)s), 4326))).*)
           SELECT r.path[1], c.nombre, c.plaza_clave, ST_X(c.geom), ST_Y(c.geom),
                  ST_Distance(c.geom::geography, r.geom::geography),
                  (SELECT min((t.tarifas->>%(clase)s)::float) FROM fuente_casetas_tarifas t
                    WHERE t.plaza_clave = c.plaza_clave),
                  (SELECT max((t.tarifas->>%(clase)s)::float) FROM fuente_casetas_tarifas t
                    WHERE t.plaza_clave = c.plaza_clave),
                  (SELECT min(t.plaza_nombre) FROM fuente_casetas_tarifas t WHERE t.plaza_clave = c.plaza_clave)
           FROM r JOIN fuente_casetas_osm c
             ON c.geom && ST_Expand(r.geom, 0.002)
            AND ST_DWithin(c.geom::geography, r.geom::geography, %(tol)s)
           ORDER BY 1, ST_LineLocatePoint(r.geom, c.geom)""",
        {"cuota": json.dumps(cuota), "clase": clase, "tol": TOLERANCIA_M},
    )
    filas = await cursor.fetchall()

    grupos: list[dict] = []
    for tramo, nombre, clave, lon, lat, metros, tmin, tmax, plaza_nombre in filas:
        llave = clave or (_nucleo(nombre) if nombre else None)
        previo = grupos[-1] if grupos and grupos[-1]["_tramo"] == tramo else None
        # Las casetas de una plaza (una por carril y sentido) quedan a metros entre sí.
        if previo and ((llave and llave == previo["_llave"]) or _metros(previo["_lugar"], (lon, lat)) < JUNTAS_M):
            previo["_metros"] = min(previo["_metros"], metros)
            previo["_lugar"] = (lon, lat)
            previo["_llave"] = previo["_llave"] or llave
            if previo["plaza"] is None and clave:
                previo.update(plaza=clave, plaza_nombre=plaza_nombre, tarifa_min=tmin, tarifa_max=tmax)
            if previo["nombre"] is None and nombre:
                previo["nombre"] = nombre
            continue
        grupos.append({"_tramo": tramo, "_llave": llave, "_lugar": (lon, lat), "_metros": metros,
                       "nombre": nombre or plaza_nombre, "plaza": clave, "plaza_nombre": plaza_nombre,
                       "tarifa_min": tmin, "tarifa_max": tmax, "lat": lat, "lon": lon})
    casetas = [{**{k: v for k, v in g.items() if not k.startswith("_")}, "cruza": g["_metros"] <= PASA_M,
                "metros": round(g["_metros"])} for g in grupos]
    cruza = [c for c in casetas if c["cruza"] and c["tarifa_min"] is not None]
    cerca = [c for c in casetas if not c["cruza"] and c["tarifa_max"] is not None]
    return {
        "casetas": casetas,
        "min": round(sum(c["tarifa_min"] for c in cruza), 2),
        "max": round(sum(c["tarifa_max"] for c in cruza + cerca), 2),
        "sin_tarifa": sum(1 for c in casetas if c["cruza"] and c["tarifa_min"] is None),
        "cerca": sum(1 for c in casetas if not c["cruza"]),
    }


def _metros(a: tuple[float, float], b: tuple[float, float]) -> float:
    # Aproximación plana: basta para decir si dos casetas están a menos de 600 m.
    dx = (a[0] - b[0]) * 111_320 * math.cos(math.radians(a[1]))
    dy = (a[1] - b[1]) * 110_540
    return math.hypot(dx, dy)
