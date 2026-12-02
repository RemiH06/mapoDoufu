"""Calidad del aire de SINAICA (INECC): catálogo de estaciones y datos horarios crudos,
a una carpeta de crudos, para `cli sinaica` (docs/fuentes/sinaica.md).

    python3 scripts/sinaica/bajar.py ~/srv/mapo-crudos/ambiental/aire/sinaica [--estado 14]

SINAICA no tiene descarga masiva: el sitio pide los datos de una estación, un parámetro
y un rango a la vez (`pags/datGrafs.php`, hasta dos años por consulta) y los regresa
dentro de una página HTML (`var dat = [...]`). Es lo mismo que hace el paquete rsinaica.

- `estaciones.json`: todas las estaciones del país (`infoEstacion` de la 1 en adelante,
  hasta 80 claves seguidas sin estación), con sus parámetros y fechas de datos.
- `<estacion>/<parametro>_<inicio>.csv.gz`: horas de dos años (fecha, hora, valor y
  las banderas `bandO` y `val` tal como vienen). Un bloque que llega a hoy se llama
  `..._parcial.csv.gz` y se vuelve a pedir en cada corrida; los demás no.

Solo biblioteca estándar. Una consulta por segundo: el servidor es de gobierno y no
hay prisa. Se puede cortar y volver a correr: sigue donde iba.
"""

import argparse
import csv
import datetime as dt
import gzip
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

BASE = "https://sinaica.inecc.gob.mx"
AGENTE = "Mapo (datos abiertos; descarga pausada)"
PAUSA = 1.0
VACIAS_PARA_PARAR = 80
DATOS = re.compile(r"var\s+dat\s*=\s*(\[[\s\S]*?\]);")


def pedir(ruta: str, campos: dict, intentos: int = 4) -> str:
    cuerpo = urllib.parse.urlencode(campos).encode()
    for intento in range(intentos):
        time.sleep(PAUSA)
        try:
            req = urllib.request.Request(BASE + ruta, data=cuerpo, headers={"User-Agent": AGENTE})
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read().decode("utf-8", "replace")
        except OSError as exc:
            espera = 20 * 2**intento
            print(f"  {ruta} {campos}: {exc}; otra vez en {espera} s", file=sys.stderr)
            time.sleep(espera)
    raise RuntimeError(f"SINAICA no respondió: {ruta} {campos}")


def cnxn(metodo: str, **campos) -> object:
    texto = pedir("/lib/libd/cnxn.php", {"metodo": metodo, **campos}).strip()
    return json.loads(texto) if texto and texto != "0" else None


def catalogo(carpeta: Path, rehacer: bool) -> list[dict]:
    ruta = carpeta / "estaciones.json"
    if ruta.exists() and not rehacer:
        return json.loads(ruta.read_text(encoding="utf-8"))
    estaciones, vacias, clave = [], 0, 1
    while vacias < VACIAS_PARA_PARAR:
        info = cnxn("infoEstacion", estacionId=clave, json="true")
        if isinstance(info, dict) and info.get("id"):
            vacias = 0
            info["parametros"] = [p["id"] for p in cnxn("getParamsPorEstAjax", estId=clave, tipoDatos="") or []]
            info["fechas_datos"] = cnxn("getFechasLimiteEstacionAjax", id=clave)
            estaciones.append(info)
            print(f"estación {clave}: {info.get('nombre')} ({len(info['parametros'])} parámetros)")
        else:
            vacias += 1
        clave += 1
    ruta.write_text(json.dumps(estaciones, ensure_ascii=False, indent=1), encoding="utf-8")
    return estaciones


def bloques(desde: dt.date, hasta: dt.date):
    inicio = desde
    while inicio <= hasta:
        fin = inicio.replace(year=inicio.year + 2) - dt.timedelta(days=1)
        yield inicio, fin
        inicio = fin + dt.timedelta(days=1)


def bajar_estacion(carpeta: Path, e: dict, desde: dt.date, hoy: dt.date) -> int:
    fechas = e.get("fechas_datos") or []
    if len(fechas) != 2 or not e["parametros"]:
        return 0
    primero = max(desde, dt.date.fromisoformat(fechas[0]))
    ultimo = min(hoy, dt.date.fromisoformat(fechas[1]))
    destino = carpeta / str(e["id"])
    destino.mkdir(parents=True, exist_ok=True)
    horas = 0
    for parametro in e["parametros"]:
        for inicio, fin in bloques(primero, ultimo):
            parcial = fin >= hoy
            nombre = f"{parametro}_{inicio.isoformat()}{'_parcial' if parcial else ''}.csv.gz"
            if (destino / nombre).exists() and not parcial:
                continue
            html = pedir("/pags/datGrafs.php", {"estacionId": e["id"], "param": parametro,
                                                "fechaIni": inicio.isoformat(), "rango": 6,
                                                "tipoDatos": "", "datoBase": 1})
            m = DATOS.search(html)
            filas = json.loads(m.group(1)) if m else []
            temporal = destino / (nombre + ".tmp")
            with gzip.open(temporal, "wt", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                w.writerow(["fecha", "hora", "valor", "bandO", "val"])
                for r in filas:
                    w.writerow([r.get("fecha"), r.get("hora"), r.get("valor"), r.get("bandO"), r.get("val")])
            temporal.replace(destino / nombre)
            if not parcial:  # el bloque ya está completo: el parcial de antes sobra
                (destino / f"{parametro}_{inicio.isoformat()}_parcial.csv.gz").unlink(missing_ok=True)
            horas += len(filas)
            print(f"  {e['id']} {parametro} {inicio}: {len(filas)} horas")
    return horas


def main() -> None:
    a = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    a.add_argument("carpeta", type=Path)
    a.add_argument("--estado", help="clave de estado de dos dígitos (estadoId de SINAICA); sin ella, todo el país")
    a.add_argument("--desde", default="2015-01-01", help="primer día (AAAA-MM-DD)")
    a.add_argument("--rehacer-catalogo", action="store_true")
    args = a.parse_args()
    args.carpeta.mkdir(parents=True, exist_ok=True)
    estaciones = catalogo(args.carpeta, args.rehacer_catalogo)
    if args.estado:
        estaciones = [e for e in estaciones if int(e.get("estadoId") or 0) == int(args.estado)]
    print(f"{len(estaciones)} estaciones por bajar")
    hoy = dt.date.today()
    total = sum(bajar_estacion(args.carpeta, e, dt.date.fromisoformat(args.desde), hoy) for e in estaciones)
    print(f"Listo: {total:,} horas nuevas o renovadas.")


if __name__ == "__main__":
    main()
