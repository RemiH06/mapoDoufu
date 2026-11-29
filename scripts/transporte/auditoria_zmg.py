# /// script
# dependencies = ["pypdf"]
# ///
"""Auditoría de las rutas de transporte de la ZMG (sesión 29k, docs/fuentes/gtfs.md):
el padrón oficial de SETRAN contra su GTFS y contra las relaciones de OpenStreetMap.

    uv run scripts/transporte/auditoria_zmg.py padron.pdf jal-setran.zip rutas-AAMMDD.opl salida/

- padron.pdf: "Padrón de Empresas Concesionarias de Transporte Público en sus
  modalidades de Colectivo y Masivo", en setran.jalisco.gob.mx, Transporte Público,
  Padrón de Transporte Público. Una fila por ruta concesionada.
- jal-setran.zip: el GTFS que carga `cli transporte` (en ~/srv/mapo-crudos/transporte).
- rutas-AAMMDD.opl: la salida de scripts/transporte/rutas_osm.sh.

Escribe padron.csv (el PDF en tabla), auditoria.csv (una fila por clave del padrón,
con lo que hay de ella en el GTFS y en OSM), solo_gtfs.csv, solo_osm.csv y
padron_zmg.csv, e imprime el resumen. padron_zmg.csv se copia a
mapo_core/src/mapo_core/transporte_padron_zmg.csv: con ella, el acetato de transporte
dice qué rutas del padrón no trae el GTFS. Nada entra a la base.

Los códigos no se escriben igual en las tres fuentes (C111-V3 y C111-V3, T04B-01 y
T04B-1, AMC03 y MC-A03, "Troncal 15 / Complementaria 1/2-3"): todo se lleva a una
clave base (C111, T04B, MC-A03, T15-C01...) y la variante (V1, Vía 2, nombre de
colonia) se queda en el texto. Lo que solo se empareja por nombre está en `A_MANO`,
con su razón.
"""

import csv
import io
import re
import sys
import zipfile
from collections import defaultdict
from pathlib import Path

from pypdf import PdfReader

# Caja de la ZMG (los diez municipios). Una ruta de OSM cuenta si la mitad de sus
# puntos (paradas y vías) cae adentro.
CAJA = (-103.62, 20.40, -103.10, 20.85)
# Del padrón, lo que no es de la ZMG (el PDF no trae municipio).
FUERA_ZMG = re.compile(r"^(Ciudad Guzmán|Puerto Vallarta|Tepatitlan|CS-|C-0|T-01 )")
# Agencias del GTFS fuera de la ZMG: Lagos de Moreno, Vallarta y Tepatitlán.
AGENCIAS_FUERA = {"LGM", "PV", "PVMT", "TEP"}
# Agencias del GTFS que no son concesiones de SETRAN: no van a estar en el padrón.
NO_CONCESION = {
    "MT": "Mi Tren (SITEUR, organismo público)",
    "ST": "Mi Transporte Tren Ligero / SiTren (SITEUR)",
    "MMA": "Mi Macro Aeropuerto, Línea 5 (inaugurada en 2026)",
    "ZAP": "Servicio de Zapopan, no concesión estatal",
}

# Emparejados por nombre o por troncal, no por código. Clave del GTFS (route_id) a
# claves del padrón.
A_MANO = {
    # Mismo nombre y misma concesionaria (Transbus El Salto): el GTFS le pone C a la troncal.
    "T13C-C02 Faro-Ctral de Auto": (["T13-C02"], "mismo destino y concesionaria; el GTFS dice T13C-C02"),
    # El padrón tiene una sola fila con las dos: "T21, T21-C01".
    "T21-C01 Zapotlanejo": (["T21"], 'el padrón las junta en una fila: "T21, T21-C01"'),
    # Troncal 18: el padrón la parte en A (Federalismo 622) y B; el GTFS en 1 y 2, cada
    # una por López Mateos y por Terranova (622 y 622A). No se sabe cuál es cuál.
    "T18-1-L": (["T18A", "T18B"], "troncal 18: el padrón la divide en A y B, el GTFS en 1 y 2"),
    "T18-1-T": (["T18A", "T18B"], "troncal 18: el padrón la divide en A y B, el GTFS en 1 y 2"),
    "T18-2-L": (["T18A", "T18B"], "troncal 18: el padrón la divide en A y B, el GTFS en 1 y 2"),
    "T18-2-T": (["T18A", "T18B"], "troncal 18: el padrón la divide en A y B, el GTFS en 1 y 2"),
    # Corredor Lázaro Cárdenas Ruta 646: el padrón solo lista T04A-C01; el GTFS, la
    # troncal 04A en dos vías (646).
    "T04A-1": (["T04A-C01"], "misma ruta 646; el padrón solo lista T04A-C01"),
    "T04A-2": (["T04A-C01"], "misma ruta 646; el padrón solo lista T04A-C01"),
    # Complementarias que el padrón agrupa en la troncal (nota 1 del PDF: "los
    # corredores pueden estar agrupados en un mismo número de concesión").
    "T03-C01": (["T03"], "complementaria agrupada en la troncal del padrón"),
    "T08-C01": (["T08"], "complementaria agrupada en la troncal del padrón"),
    "T08-C02": (["T08"], "complementaria agrupada en la troncal del padrón"),
    "T09-C1 Oblatos - Belisario": (["T09"], "complementaria agrupada en la troncal del padrón"),
    "T09-C1 Oblatos - Circunv": (["T09"], "complementaria agrupada en la troncal del padrón"),
    "T09-C2 Belisario": (["T09"], "complementaria agrupada en la troncal del padrón"),
    "T09-C2 Circunv": (["T09"], "complementaria agrupada en la troncal del padrón"),
    "T11A-C01": (["T11A"], "complementaria agrupada en la troncal del padrón"),
    "T11A-C02": (["T11A"], "complementaria agrupada en la troncal del padrón"),
    "T11A-C03": (["T11A"], "complementaria agrupada en la troncal del padrón"),
    "T11B-C01 Tonala Centro": (["T11B"], "complementaria agrupada en la troncal del padrón"),
    # La troncal 16-B (275-F) no tiene fila propia: el padrón lista sus complementarias.
    "T16B": (["T16B-C01"], "el padrón lista las complementarias de la 16-B, no la troncal"),
    # Mi Macro Calzada (BRT): el padrón le da una fila, "TMC-Mi Macro Calzada".
    "MC-L1E": (["TMC"], "Mi Macro Calzada, exprés"),
    "MC-L1P": (["TMC"], "Mi Macro Calzada, parador"),
}

_ESCAPE = re.compile(r"%([0-9a-fA-F]+)%")
_FILA = re.compile(r"^(?P<ruta>.+?) (?P<modo>Colectivo|Masivo) (?P<cobertura>Urbana) (?P<concesionaria>.+?) "
                   r"(?P<inicio>\d{2}/\d{2}/\d{4}) (?:(?P<anios>-?\d+) )?(?P<vehiculos>\d+) (?P<estado>[A-ZÁÉÍÓÚ].+)$")


def clave(texto: str) -> str | None:
    """C111-V3 -> C111, T04B-01 -> T04B, AMC03 -> MC-A03, T13B-C01 Cima -> T13B-C01."""
    s = texto.upper().replace("*", "").strip()
    s = re.sub(r"^AMC(\d+)", r"MC-A\1", s)
    if s.startswith("TMC"):
        return "TMC"
    m = re.match(r"^((?:MP-|MC-|LM-)?[A-Z]{1,2}\d+[A-D]?)(?:[- ]?C-?(\d+))?", s)
    if not m:
        return None
    base = re.sub(r"([A-Z])(\d+)", lambda x: x.group(1) + str(int(x.group(2))).zfill(2), m.group(1))
    return base + (f"-C{int(m.group(2)):02d}" if m.group(2) else "")


def leer_padron(pdf: Path) -> list[dict]:
    texto = "\n".join(p.extract_text() for p in PdfReader(pdf).pages)
    filas, sin_leer = [], []
    for linea in texto.splitlines():
        linea = linea.strip()
        # Antes de la primera fila va el encabezado de la tabla, partido en renglones.
        if not linea or linea.startswith(("*", "NOTAS", "1.", "2.", "3.")) or (not filas and not _FILA.match(linea)):
            continue
        if m := _FILA.match(linea):
            filas.append(m.groupdict())
        else:
            sin_leer.append(linea)
    if sin_leer:
        print("padrón: renglones sin leer:", *sin_leer, sep="\n  ")
    if len(filas) < 250:
        sys.exit(f"padrón: solo {len(filas)} filas; el de septiembre de 2025 trae 310")
    for f in filas:
        f["zmg"] = not FUERA_ZMG.match(f["ruta"])
        f["clave"] = clave(f["ruta"]) if f["zmg"] else None
    return filas


def claves_gtfs(r: dict) -> set[str]:
    """Todas las claves que puede ser una ruta del GTFS: su nombre corto, su id, su
    nombre largo y lo que diga la descripción ("Troncal 15 / Complementaria 1/2-3",
    "Complementaria 81-82 (641)")."""
    salida = {c for c in (clave(t) for t in (r["route_short_name"], r["route_id"], r["route_long_name"]) if t) if c}
    d = r["route_desc"]
    if m := re.search(r"(?:Troncal|Complementari\w+|Alimentadora)\s+((?:T|C)\d+[A-D]?(?:-C\d+)?)", d):
        salida.add(clave(m.group(1)))
    if m := re.search(r"Troncal (\d+)-?([A-D])? / Complementaria ([\d/\-]+)", d):
        troncal = f"T{int(m.group(1)):02d}{m.group(2) or ''}"
        for n in map(int, re.findall(r"\d+", m.group(3))):
            salida.add(f"{troncal}-C{n:02d}" if n < 100 else f"C{n}")
    elif m := re.match(r"Complementari\w+ ([\d/\-]+)", d):
        salida |= {f"C{int(n):02d}" for n in re.findall(r"\d+", m.group(1))}
    if r["agency_id"] == "MM" and r["route_id"].startswith("MP-T"):
        salida.add(clave(r["route_id"]))
    salida.discard(None)
    return salida


def leer_gtfs(zip_gtfs: Path) -> list[dict]:
    with zipfile.ZipFile(zip_gtfs) as z:
        rutas = list(csv.DictReader(io.TextIOWrapper(z.open("routes.txt"), encoding="utf-8-sig")))
    return [r for r in rutas if r["agency_id"] not in AGENCIAS_FUERA]


def _texto(v: str) -> str:
    return _ESCAPE.sub(lambda m: chr(int(m.group(1), 16)), v)


def leer_osm(opl: Path) -> list[dict]:
    """Relaciones de transporte con la mitad de sus puntos en la caja de la ZMG. Muchas
    no tienen vías, solo paradas: se ubican por ellas."""
    nodos, vias, relaciones = {}, {}, []
    with open(opl, encoding="utf-8") as fh:
        for linea in fh:
            partes = linea.rstrip("\n").split(" ")
            ident, c = partes[0], {p[0]: p[1:] for p in partes[1:] if p}
            if ident[0] == "n":
                try:
                    nodos[ident] = (float(c["x"]), float(c["y"]))
                except (KeyError, ValueError):
                    pass
            elif ident[0] == "w":
                vias[ident] = [(float(x), float(y)) for x, y in re.findall(r"x(-?[\d.]+)y(-?[\d.]+)", c.get("N", ""))]
            elif ident[0] == "r":
                et = {_texto(k): _texto(v) for k, _, v in (p.partition("=") for p in c.get("T", "").split(",")) if k}
                if et.get("type") == "route" and et.get("route") in {"bus", "share_taxi", "trolleybus", "tram",
                                                                     "light_rail", "subway", "train"}:
                    relaciones.append((ident, et, [m.split("@")[0] for m in c.get("M", "").split(",") if m]))
    x0, y0, x1, y1 = CAJA
    salida = []
    for ident, et, miembros in relaciones:
        con_vias = [m for m in miembros if m[0] == "w" and vias.get(m)]
        puntos = [nodos[m] for m in miembros if m in nodos] + [p for m in con_vias for p in vias[m]]
        if not puntos or sum(x0 <= x <= x1 and y0 <= y <= y1 for x, y in puntos) < len(puntos) / 2:
            continue
        salida.append({"osm": ident, "ref": et.get("ref", ""), "nombre": et.get("name", ""),
                       "red": et.get("network", ""), "fuente": et.get("source", ""),
                       "de_gtfs": any(k.startswith("gtfs") for k in et), "vias": len(con_vias),
                       "clave": clave(et.get("ref", "")) if et.get("ref") else None})
    return salida


def auditar(padron: list[dict], gtfs: list[dict], osm: list[dict]) -> dict:
    del_padron = defaultdict(list)
    for f in padron:
        if f["zmg"]:
            del_padron[f["clave"]].append(f)
    cubre = defaultdict(list)       # clave del padrón -> rutas del GTFS
    solo_gtfs = []
    for r in gtfs:
        # Lo que no es concesión no se empareja por código: la troncal T01 de Mi Macro
        # Aeropuerto no es la T01 de camión del padrón.
        if r["agency_id"] in NO_CONCESION:
            solo_gtfs.append(r)
            continue
        if r["route_id"] in A_MANO:
            claves, razon = A_MANO[r["route_id"]]
            for k in claves:
                cubre[k].append((r, razon))
            continue
        claves = [k for k in claves_gtfs(r) if k in del_padron]
        for k in claves:
            cubre[k].append((r, "código"))
        if not claves:
            solo_gtfs.append(r)
    # Una relación de OSM cuyo ref es el nombre de una ruta del GTFS (T18-Lopez, T04A-1)
    # hereda las claves del padrón de esa ruta.
    por_nombre = defaultdict(set)
    for k, rs in cubre.items():
        for r, _ in rs:
            for n in (r["route_id"], r["route_short_name"]):
                if n:
                    por_nombre[n.upper()].add(k)
    en_osm = defaultdict(list)
    solo_osm = []
    for o in osm:
        claves = {o["clave"]} if o["clave"] in del_padron else por_nombre.get(o["ref"].upper(), set())
        for k in claves:
            en_osm[k].append(o)
        if not claves:
            solo_osm.append(o)
    return {"del_padron": del_padron, "cubre": cubre, "solo_gtfs": solo_gtfs, "en_osm": en_osm, "solo_osm": solo_osm}


def escribir(a: dict, padron: list[dict], gtfs: list[dict], osm: list[dict], carpeta: Path) -> None:
    carpeta.mkdir(parents=True, exist_ok=True)
    with open(carpeta / "padron.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(padron[0]))
        w.writeheader()
        w.writerows(padron)
    with open(carpeta / "auditoria.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["clave", "rutas_padron", "concesionarias", "vehiculos", "estado", "gtfs", "como",
                    "osm_relaciones", "osm_con_vias"])
        for k in sorted(a["del_padron"]):
            filas, g, o = a["del_padron"][k], a["cubre"].get(k, []), a["en_osm"].get(k, [])
            w.writerow([k, " | ".join(f["ruta"] for f in filas),
                        " | ".join(sorted({f["concesionaria"] for f in filas})),
                        sum(int(f["vehiculos"]) for f in filas),
                        " | ".join(sorted({f["estado"] for f in filas})),
                        " | ".join(r["route_id"] for r, _ in g), " | ".join(sorted({c for _, c in g})),
                        len(o), sum(1 for x in o if x["vias"])])
    # La que lee mapo_core (transporte_padron_zmg.csv): copiarla allá al refrescar el feed.
    with open(carpeta / "padron_zmg.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh, lineterminator="\n")
        w.writerow(["clave", "rutas", "vehiculos", "estado", "en_gtfs"])
        for k in sorted(a["del_padron"]):
            filas = a["del_padron"][k]
            w.writerow([k, ", ".join(f["ruta"].replace("*", "").strip() for f in filas),
                        sum(int(f["vehiculos"]) for f in filas), " | ".join(sorted({f["estado"] for f in filas})),
                        int(k in a["cubre"])])
    with open(carpeta / "solo_gtfs.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["route_id", "agencia", "nombre_corto", "descripcion", "por_que"])
        for r in a["solo_gtfs"]:
            w.writerow([r["route_id"], r["agency_id"], r["route_short_name"], r["route_desc"] or r["route_long_name"],
                        NO_CONCESION.get(r["agency_id"], "")])
    with open(carpeta / "solo_osm.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(osm[0]))
        w.writeheader()
        w.writerows(a["solo_osm"])


def resumen(a: dict, gtfs: list[dict], osm: list[dict]) -> None:
    dp, cubre = a["del_padron"], a["cubre"]
    filas = [f for fs in dp.values() for f in fs]
    vehiculos = sum(int(f["vehiculos"]) for f in filas)
    sin = sorted(k for k in dp if k not in cubre)
    veh_sin = sum(int(f["vehiculos"]) for k in sin for f in dp[k])
    print(f"Padrón, ZMG: {len(filas)} filas en {len(dp)} claves, {vehiculos} vehículos")
    print(f"  con ruta en el GTFS: {len(dp) - len(sin)} claves "
          f"({sum(1 for k in cubre if any(c == 'código' for _, c in cubre[k]))} por código)")
    print(f"  sin ruta en el GTFS: {len(sin)} claves, {veh_sin} vehículos ({100 * veh_sin / vehiculos:.1f} %)")
    for k in sin:
        print(f"    {k}: " + "; ".join(f"{f['ruta']} ({f['vehiculos']} veh., {f['estado']})" for f in dp[k])
              + ("  [en OSM, sin trazo]" if a["en_osm"].get(k) else ""))
    print(f"GTFS, ZMG: {len(gtfs)} rutas; {len(a['solo_gtfs'])} sin clave en el padrón")
    for r in a["solo_gtfs"]:
        print(f"    {r['route_id']} ({r['agency_id']}) {r['route_desc'] or r['route_long_name']}"
              + (f"  [{NO_CONCESION[r['agency_id']]}]" if r["agency_id"] in NO_CONCESION else ""))
    con_vias = sum(1 for o in osm if o["vias"])
    print(f"OSM, caja de la ZMG: {len(osm)} relaciones; {con_vias} con vías, {len(osm) - con_vias} solo con paradas; "
          f"{sum(o['de_gtfs'] for o in osm)} con etiquetas gtfs:*")
    print(f"  claves del padrón en OSM: {len(a['en_osm'])}; "
          f"con vías: {sum(1 for os in a['en_osm'].values() if any(o['vias'] for o in os))}")
    print(f"  sin clave en el padrón: {len(a['solo_osm'])} "
          f"({', '.join(sorted({o['ref'] or o['nombre'] for o in a['solo_osm']}))})")


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    padron = leer_padron(Path(sys.argv[1]))
    gtfs = leer_gtfs(Path(sys.argv[2]))
    osm = leer_osm(Path(sys.argv[3]))
    a = auditar(padron, gtfs, osm)
    escribir(a, padron, gtfs, osm, Path(sys.argv[4]))
    resumen(a, gtfs, osm)


if __name__ == "__main__":
    main()
