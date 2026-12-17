# /// script
# requires-python = ">=3.11"
# dependencies = ["geopandas>=1.0", "pyogrio", "shapely>=2"]
# ///
"""Los lugares con calor, dosel, altura, sombra y 3D: la lista, de qué se compone cada uno y la
unión de sus resultados (docs/producto/caminabilidad.md, "Agregar lugares").

    uv run --script scripts/caminabilidad/lugares.py --paso lista
    uv run --script scripts/caminabilidad/lugares.py --paso husos
    uv run --script scripts/caminabilidad/lugares.py --paso preparar --ciudades CIUDADES LUGAR
    uv run --script scripts/caminabilidad/lugares.py --paso juntar --trabajo T --edificios E --crudos C

Todo sale de la base de Mapo, que solo se lee (MAPO_CONTENEDOR, MAPO_USUARIO y MAPO_BD cambian
cuál), de `mapo_core/metropolis_2020.csv` y de `mapo_core/husos.py`.

- `lista`: `lugares.csv`, junto a este archivo. Una metrópoli de municipios grandes tiene
  localidades a 100 km una de otra y su caja es casi toda campo (Ensenada, 11,500 km²): se parte
  en lugares. Se arranca de la caja de cada localidad urbana y se juntan dos mientras la caja de
  ambas cueste menos que las dos por separado, con FIJO km² de costo por lugar; dos que se tocan
  siempre se juntan. El más poblado lleva la clave de la metrópoli; los demás, `CLAVE-2`, `-3`...
  Las 23 de antes de la sesión 62 (HECHAS) van enteras y primero, con su clave corta.
  Después, las localidades con gente en AGEB urbanas fuera de las metrópolis, cada una un lugar
  con su clave de INEGI de 9 dígitos. Van al final: un edificio en dos cajas es del primero de la lista.
- `husos`: `mapo/assets/js/husos.js`, los polígonos de donde no rige la hora del centro.
- `preparar`: `CIUDADES/LUGAR/ciudad.json` y `manzanas.gpkg` (las de sus municipios con un punto
  dentro de la caja, o las de la localidad, con su gente).
- `juntar`: los tres CSV por manzana de todos los lugares en `T/juntos/`, sin claves repetidas y con
  las mismas manzanas en los tres. Solo entran las metrópolis y localidades con todos sus
  lugares terminados.
"""
from __future__ import annotations

import argparse
import csv
import io
import json
import math
import os
import subprocess
import sys
from pathlib import Path

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parents[1]
LISTA = AQUI / "lugares.csv"
METROPOLIS = RAIZ / "mapo_core/src/mapo_core/metropolis_2020.csv"
sys.path.insert(0, str(RAIZ / "mapo_core/src"))
from mapo_core import husos  # noqa: E402  (sin dependencias)

# Clave de Metrópolis de México 2020 → la clave corta con que se calcularon (sesiones 36 a 59).
HECHAS = {"14.1.01": "zmg", "19.1.01": "mty", "09.1.01": "cdmx", "21.1.01": "pue", "11.1.02": "leo",
          "31.1.01": "mer", "26.2.03": "hmo", "22.1.01": "qro", "02.1.01": "tij", "08.2.03": "jua",
          "24.1.01": "slp", "15.1.01": "tol", "01.1.01": "ags", "05.1.01": "lag", "02.2.03": "mxl",
          "05.1.04": "sal", "08.1.01": "chi", "25.2.01": "cul", "17.1.02": "cue", "16.1.02": "mor",
          "27.1.01": "vil", "23.1.01": "can", "04.2.01": "cam"}
MARGEN = 0.01  # grados alrededor de las AGEB
GENTE_MIN = 1  # en sus AGEB urbanas: todas. Van por gente, así que las de antes no se mueven
FIJO = 150.0  # km²: lo que cuesta un lugar más, por chico que sea
LADOS = ("oeste", "sur", "este", "norte")
CAMPOS = ["lugar", "clave", "nombre", "epsg", "huso", *LADOS, "gente"]


def leer() -> list[dict]:
    with open(LISTA, encoding="utf-8", newline="") as f:
        return [r | {"epsg": int(r["epsg"]), "gente": int(r["gente"]), "caja": [float(r[k]) for k in LADOS]}
                for r in csv.DictReader(f)]


def toca(a, b) -> bool:
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def cajas_antes(lugar: str) -> list[list[float]]:
    """Las cajas de los lugares anteriores de la lista que tocan la de este: lo que cae en ellas ya
    es de otro (un edificio en dos mosaicos se pintaría dos veces)."""
    lista = leer()
    i = next(k for k, r in enumerate(lista) if r["lugar"] == lugar)
    return [r["caja"] for r in lista[:i] if toca(r["caja"], lista[i]["caja"])]


def epsg_utm(lon: float) -> int:
    return 32600 + int((lon + 180) // 6) + 1


def _metropolis() -> dict[str, dict]:
    salida: dict[str, dict] = {}
    with open(METROPOLIS, encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            m = salida.setdefault(r["clave_metropoli"], {"nombre": r["metropoli"], "municipios": []})
            m["municipios"].append(r["cvegeo"])
    return salida


def consultar(sql: str) -> list[dict]:
    """Una consulta a la base, en CSV: `docker exec`, sin puerto ni contraseña."""
    e = os.environ.get
    orden = ["docker", "exec", e("MAPO_CONTENEDOR", "mapo-prod-db-1"), "psql", "-U", e("MAPO_USUARIO", "mapo"),
             "-d", e("MAPO_BD", "mapo_prod"), "-c", f"COPY ({sql}) TO STDOUT CSV HEADER"]
    r = subprocess.run(orden, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode:
        sys.exit(f"la base respondió: {r.stderr.strip()}")
    csv.field_size_limit(1 << 30)
    return list(csv.DictReader(io.StringIO(r.stdout)))


# ------------------------------------------------------------------ lista

def _km2(b) -> float:
    return (b[2] - b[0]) * (b[3] - b[1]) * 111.2 ** 2 * math.cos(math.radians((b[1] + b[3]) / 2))


def _une(a, b) -> tuple:
    return min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3])


def partir(cajas: list[tuple], fijo: float = FIJO) -> list[tuple]:
    """Las cajas juntadas de a dos, primero las que más ahorran, hasta que ninguna ahorre."""
    cajas = list(cajas)
    while True:
        mejor = None
        for i in range(len(cajas)):
            for j in range(i):
                u = _une(cajas[i], cajas[j])
                costo = _km2(u) - _km2(cajas[i]) - _km2(cajas[j]) - fijo
                if toca(cajas[i], cajas[j]):
                    costo -= 1e9
                if costo < 0 and (mejor is None or costo < mejor[0]):
                    mejor = (costo, i, j, u)
        if mejor is None:
            return cajas
        _, i, j, u = mejor
        cajas = [c for k, c in enumerate(cajas) if k not in (i, j)] + [u]


def _lugares_de(clave: str, nombre: str, agebs: list[tuple], fijo: float = FIJO) -> list[dict]:
    """Los renglones de la lista de una metrópoli o una localidad; `agebs` trae (cvegeo, caja, gente)."""
    locs: dict[str, tuple] = {}
    for cvegeo, (o, s, e, n), _ in agebs:
        c = (o - MARGEN, s - MARGEN, e + MARGEN, n + MARGEN)
        locs[cvegeo[:9]] = _une(locs[cvegeo[:9]], c) if cvegeo[:9] in locs else c
    cajas = partir(list(locs.values()), math.inf if clave in HECHAS else fijo)
    partes = []
    for c in cajas:
        dentro = [(a, (x[0] + x[2]) / 2, g) for a, x, g in agebs if toca(x, c)]
        # Con uno de más, para que un lugar sin gente publicada también tenga centro.
        lon = sum(x * (g + 1) for _, x, g in dentro) / sum(g + 1 for *_, g in dentro)
        por_mun: dict[str, int] = {}
        for a, _, g in dentro:
            por_mun[a[:5]] = por_mun.get(a[:5], 0) + g
        partes.append((sum(por_mun.values()), c, epsg_utm(lon),
                       husos.de_municipio(max(por_mun, key=por_mun.get))))
    partes.sort(key=lambda p: -p[0])
    for quita in ("Zona metropolitana de la ", "Zona metropolitana de ", "Metrópoli municipal de ", "Zona conurbada de "):
        nombre = nombre.removeprefix(quita)
    return [dict(zip(CAMPOS, [HECHAS.get(clave, clave) + (f"-{k}" if k > 1 else ""), clave,
                              nombre + (f" ({k})" if k > 1 else ""), epsg, huso, *(round(v, 4) for v in c), gente]))
            for k, (gente, c, epsg, huso) in enumerate(partes, 1)]


def paso_lista() -> None:
    agebs: dict[str, list] = {}
    for r in consultar("SELECT a.cvegeo, ST_XMin(a.geom) AS o, ST_YMin(a.geom) AS s, ST_XMax(a.geom) AS e, "
                       "ST_YMax(a.geom) AS n, coalesce(c.pobtot, 0) AS gente FROM agebs a "
                       "LEFT JOIN fuente_censo_poblacion c ON c.cvegeo = a.cvegeo ORDER BY a.cvegeo"):
        agebs.setdefault(r["cvegeo"][:5], []).append(
            (r["cvegeo"], tuple(float(r[k]) for k in "osen"), int(r["gente"])))
    hechas, nuevas, sueltas = [], [], []
    for clave, m in _metropolis().items():
        suyas = [a for mun in m["municipios"] for a in agebs.get(mun, [])]
        if not suyas:
            sys.exit(f"{clave}: la base no tiene AGEB de {m['municipios']}")
        (hechas if clave in HECHAS else nuevas).append(_lugares_de(clave, m["nombre"], suyas))
    en_metropoli = {mun for m in _metropolis().values() for mun in m["municipios"]}
    nombres = {r["cvegeo"]: r["nombre"] for r in consultar("SELECT cvegeo, nombre FROM localidades")}
    locs: dict[str, list] = {}
    for mun, suyas in agebs.items():
        for a in suyas if mun not in en_metropoli else []:
            locs.setdefault(a[0][:9], []).append(a)
    for clave, suyas in locs.items():
        if sum(g for *_, g in suyas) >= GENTE_MIN:
            sueltas.append(_lugares_de(clave, nombres[clave], suyas, math.inf))
    # De la más grande a la más chica: el orden en que se calculan.
    for grupo in (hechas, nuevas, sueltas):
        grupo.sort(key=lambda filas: -sum(f["gente"] for f in filas))
    with open(LISTA, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, CAMPOS, lineterminator="\n")
        w.writeheader()
        w.writerows(r for grupo in (hechas, nuevas, sueltas) for filas in grupo for r in filas)
    print(f"{LISTA}: {len(hechas)} metrópolis de antes de la sesión 62")
    for que, grupo in (("metrópolis", nuevas), ("localidades", sueltas)):
        planas = [r for filas in grupo for r in filas]
        km2, gente = sum(_km2([r[k] for k in LADOS]) for r in planas), sum(r["gente"] for r in planas)
        print(f"  {len(grupo)} {que} en {len(planas)} lugares, {km2:,.0f} km², {gente:,} personas")


# ------------------------------------------------------------------ husos

def _lista_sql(claves) -> str:
    return ",".join(f"'{c}'" for c in claves) or "''"  # claves de nuestras propias tablas


def paso_husos() -> None:
    """Los polígonos de cada huso, con 2 km de más y simplificados a otros 2: basta para saber en cuál
    cae el plano. Se cierran los huecos de menos de 30 km, para que las islas (Isla Mujeres) queden
    con su costa. De las 64,808 AGEB urbanas, 9 salen en el del vecino."""
    renglones = []
    for h in sorted({h for h in [*husos.POR_ESTADO.values(), *husos.POR_MUNICIPIO.values()] if h != husos.CENTRO}):
        estados = [e for e, z in husos.POR_ESTADO.items() if z == h]
        muns = [m for m, z in husos.POR_MUNICIPIO.items() if z == h]
        fuera = [m for m, z in husos.POR_MUNICIPIO.items() if z != h and m[:2] in estados]
        g = json.loads(consultar(
            "SELECT ST_AsGeoJSON(ST_SimplifyPreserveTopology("
            "ST_Buffer(ST_Buffer(ST_Union(geom), 0.15), -0.125), 0.02), 2) AS g "
            f"FROM municipios WHERE (cve_ent IN ({_lista_sql(estados)}) OR cvegeo IN ({_lista_sql(muns)})) "
            f"AND cvegeo NOT IN ({_lista_sql(fuera)})")[0]["g"])
        polis = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
        # Sin huecos ni islotes: un anillo de menos de 0.1° de lado no es ninguna ciudad.
        for anillo in (p[0] for p in polis):
            xs, ys = [p[0] for p in anillo], [p[1] for p in anillo]
            if max(max(xs) - min(xs), max(ys) - min(ys)) >= 0.1:
                renglones.append(f'  ["{h}", {json.dumps(anillo, separators=(",", ":"))}],')
    destino = RAIZ / "mapo/assets/js/husos.js"
    destino.write_text(
        "// Generado por scripts/caminabilidad/lugares.py --paso husos, de mapo_core/husos.py y los municipios:\n"
        "// no editar a mano. Dónde no rige la hora del centro: [huso, anillo en grados], simplificado a unos 2 km.\n"
        "export default [\n" + "\n".join(renglones) + "\n]\n", encoding="utf-8", newline="\n")
    print(destino, f"{destino.stat().st_size / 1000:.1f} KB, {len(renglones)} polígonos")


# ------------------------------------------------------------------ preparar

def _de_quien(clave: str) -> str:
    """El filtro de `manzanas` de una metrópoli (sus municipios) o de una localidad (9 dígitos)."""
    muns = [clave[:5]] if clave.isdigit() else _metropolis()[clave]["municipios"]
    return (f"cve_ent || cve_mun IN ({_lista_sql(muns)})"
            + (f" AND left(cvegeo, 9) = '{clave}'" if clave.isdigit() else ""))

def paso_preparar(ciudades: Path, lugar: str) -> None:
    import geopandas as gpd

    r = next((x for x in leer() if x["lugar"] == lugar), None)
    if r is None:
        sys.exit(f"{lugar} no está en {LISTA}")
    if r["clave"] in HECHAS:
        sys.exit(f"{lugar} ya está hecha: sus manzanas no se rehacen")
    caja = f"ST_MakeEnvelope({','.join(map(str, r['caja']))}, 4326)"
    # INEGI reserva la gente de todas las manzanas de 1,970 AGEB (1.3 % de la población): ahí se reparte
    # por igual la de la AGEB. Solo sirve para decir qué parte de la gente ve cada fuente.
    filas = consultar(
        "WITH m AS (SELECT cvegeo, ageb, pobtot, geom, sum(pobtot) OVER a AS suma, count(*) OVER a AS n "
        f"FROM manzanas WHERE {_de_quien(r['clave'])} "
        "WINDOW a AS (PARTITION BY ageb)) "
        "SELECT m.cvegeo, ST_AsHEXEWKB(m.geom) AS g, round(CASE WHEN coalesce(m.suma, 0) > 0 "
        "THEN coalesce(m.pobtot, 0) ELSE coalesce(c.pobtot, 0)::numeric / m.n END, 2) AS gente "
        "FROM m LEFT JOIN fuente_censo_poblacion c ON c.cvegeo = m.ageb "
        f"WHERE m.geom && {caja} AND ST_Covers({caja}, ST_PointOnSurface(m.geom)) ORDER BY m.cvegeo")
    if not filas:
        sys.exit(f"{lugar}: la base no tiene manzanas en su caja")
    g = gpd.GeoDataFrame({"cvegeo": [f["cvegeo"] for f in filas], "gente": [float(f["gente"]) for f in filas]},
                         geometry=gpd.GeoSeries.from_wkb([f["g"] for f in filas], crs=4326))
    carpeta = ciudades / lugar
    carpeta.mkdir(parents=True, exist_ok=True)
    g.to_file(carpeta / "manzanas.gpkg")
    parcial = carpeta / "ciudad.parcial"
    parcial.write_text(json.dumps({
        "ciudad": lugar, "nombre": r["nombre"], "clave_metropoli": r["clave"], "epsg": r["epsg"], "huso": r["huso"],
        "caja": r["caja"], "municipios": sorted({c[:5] for c in g.cvegeo}), "por_manzana": True,
        "manzanas": len(g), "gente": round(g.gente.sum())}, ensure_ascii=False, indent=1), encoding="utf-8")
    parcial.rename(carpeta / "ciudad.json")
    print(f"{lugar}, {r['nombre']}: {len(g):,} manzanas, {g.gente.sum():,.0f} personas, caja {r['caja']}")


# ------------------------------------------------------------------ juntar

def _unir(salida: Path, previa: Path, saltar: set[str], fuentes: list[Path]) -> set[str]:
    """Los renglones de `previa` cuya metrópoli o localidad no esté en `saltar` y los de todas las `fuentes`."""
    vistas: set[str] = set()
    campos: list[str] = []
    parcial = salida.with_suffix(".parcial")
    with open(parcial, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        for ruta in [previa, *fuentes]:
            with open(ruta, encoding="utf-8", newline="") as g:
                lector = csv.reader(g)
                cabeza = next(lector)
                if not campos:
                    campos = cabeza
                    w.writerow(cabeza)
                if cabeza != campos:
                    sys.exit(f"{ruta}: columnas distintas a las de {previa}")
                for r in lector:
                    if ruta == previa and r[1] in saltar:
                        continue
                    if r[0] in vistas:
                        sys.exit(f"{ruta}: la manzana {r[0]} ya venía en otro lugar")
                    vistas.add(r[0])
                    w.writerow(r)
    parcial.rename(salida)
    print(f"{salida}: {len(vistas):,} manzanas")
    return vistas


def paso_juntar(trabajo: Path, edificios: Path, crudos: Path) -> None:
    """Lo de antes ya viene junto en los crudos y de ahí se toma tal cual, para que no cambie."""
    nuevas: dict[str, list[str]] = {}
    for r in leer():
        if r["clave"] not in HECHAS:
            nuevas.setdefault(r["clave"], []).append(r["lugar"])
    listos = {c: [(edificios / x / "listo.json").exists() for x in ls] for c, ls in nuevas.items()}
    a_medias = [c for c, v in listos.items() if any(v) and not all(v)]
    completas = {c for c, v in listos.items() if all(v)}
    nombres = [x for c, ls in nuevas.items() if c in completas for x in ls]
    juntos = trabajo / "juntos"
    juntos.mkdir(parents=True, exist_ok=True)
    claves = [_unir(juntos / f"{n}.csv", crudos / "caminabilidad" / f"{n}.csv", completas, [de(x) for x in nombres])
              for n, de in (
                  ("ambiente_manzanas", lambda x: trabajo / "ambiente" / f"{x}.csv"),
                  ("sombra_manzanas", lambda x: edificios / x / "sombra_manzanas.csv"),
                  ("sombra_total_manzanas", lambda x: edificios / x / "sombra_total_manzanas.csv"))]
    if not claves[0] == claves[1] == claves[2]:
        sys.exit("los tres CSV no tienen las mismas manzanas")
    print(f"{len(completas)} metrópolis y localidades en {len(nombres)} lugares"
          + (f"; a medias, fuera: {', '.join(a_medias)}" if a_medias else ""))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--paso", required=True, choices=["lista", "husos", "preparar", "juntar"])
    ap.add_argument("--ciudades", type=Path)
    ap.add_argument("--trabajo", type=Path)
    ap.add_argument("--edificios", type=Path)
    ap.add_argument("--crudos", type=Path)
    ap.add_argument("lugar", nargs="?")
    a = ap.parse_args()
    if a.paso == "preparar":
        paso_preparar(a.ciudades, a.lugar)
    elif a.paso == "juntar":
        paso_juntar(a.trabajo, a.edificios, a.crudos)
    else:
        globals()[f"paso_{a.paso}"]()


if __name__ == "__main__":
    main()
