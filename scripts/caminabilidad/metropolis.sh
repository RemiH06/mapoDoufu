#!/usr/bin/env bash
# Calor, dosel, altura, sombra y 3D de cada lugar de lugares.csv, en orden y sin cargar nada
# (docs/producto/caminabilidad.md, "Agregar lugares").
#
#   systemd-run --user --unit=lugares -p MemoryMax=3G bash scripts/caminabilidad/metropolis.sh CLAVE ...
#   bash scripts/caminabilidad/metropolis.sh juntar
#
# CLAVE es la de una metrópoli (28.1.02: todos sus lugares) o la de un solo lugar (28.1.02-2). Se puede
# relanzar: un lugar terminado (listo.json) se salta, y en uno a medias se salta cada paso cuya salida
# ya existe. Al terminar cada lugar se borran sus intermedios: quedan los CSV, sus teselas y
# listo.json con fecha, versiones y qué ve cada fuente. Si una fuente no ve el lugar, su paso se salta
# y queda "sin dato". Se para sola si al disco le quedan menos de LIBRE_MIN GB: se mide C:, porque el
# de WSL ve el tope de su disco virtual. Los logs, uno por lugar, y cadena.log, en LOGS.
#
# `juntar` une los CSV en TRABAJO/juntos y los mosaicos en TRABAJO/teselas: copiarlos a producción es
# otro paso, a mano.
set -uo pipefail

aqui="$(cd "$(dirname "$0")" && pwd)"
ambiental="$aqui/../ambiental"
estudios="${ESTUDIOS:-$HOME/srv/mapo-estudios}"
crudos="${CRUDOS:-$HOME/srv/mapo-crudos/ambiental}"
CIUDADES="$estudios/ciudades/salida"
export EDIFICIOS="$estudios/edificios36" NOCHE="$estudios/noche53"
TRABAJO="${TRABAJO:-$estudios/metropolis}"
export TESELAS="$TRABAJO/teselas"
LOGS="$TRABAJO/logs"
DISCO="${DISCO:-/mnt/c}"
LIBRE_MIN="${LIBRE_MIN:-100}"
ANIO=2025 # el de las imágenes de temperatura
export UV="${UV:-$HOME/.local/bin/uv}"
[ $# -gt 0 ] || { echo "faltan claves"; exit 1; }
mkdir -p "$LOGS" "$TRABAJO/ambiente"

uvs() { "$UV" run -q --script "$@" </dev/null; }
py() { uvs "$aqui/$1.py" "${@:2}"; }
edif() { py "$1" --ciudades "$CIUDADES" --salida "$EDIFICIOS" --paso "$2" "$3"; }

if [ "$1" = juntar ]; then
  py lugares --paso juntar --trabajo "$TRABAJO" --edificios "$EDIFICIOS" --crudos "$crudos" &&
    bash "$aqui/teselas.sh" unir
  exit
fi

exec >>"$LOGS/cadena.log" 2>&1

# paso LUGAR SALIDA orden...: corre la orden si no existe SALIDA; falla si al terminar no está.
paso() {
  local c="$1" salida="$2" t0=$SECONDS; shift 2
  [ -e "$salida" ] && return 0
  "$@" >>"$LOGS/$c.log" 2>&1 && [ -e "$salida" ] &&
    echo "   $(date '+%T') $(basename "$salida"), $((SECONDS - t0)) s" && return 0
  echo "   FALLÓ $c, $(basename "$salida"): $(tail -2 "$LOGS/$c.log" | tr '\n' ' ')"
  return 1
}
# marcar MARCA orden...: para los pasos sin una salida única que diga que terminaron.
marcar() { local marca="$1"; shift; "$@" && date '+%F %T' >"$marca"; }

temperatura() { # sin escenas despejadas no escribe el ráster, y la manzana queda sin dato
  local caja epsg
  read -r caja epsg < <(python3 -c "import json;d=json.load(open('$CIUDADES/$1/ciudad.json'));print(','.join(map(str,d['caja'])),d['epsg'])")
  uvs "$ambiental/imagenes.py" --salida "$CIUDADES/$1/imagenes" --caja="$caja" --epsg "$epsg" --lst "$ANIO/$ANIO" &&
    uvs "$ambiental/ciudades.py" --base "$CIUDADES" --paso reales --ciudad "$1" --anio "$ANIO"
}

terminar() { # listo.json y adiós a los intermedios
  local c="$1" e="$EDIFICIOS/$1" t0="$2"
  python3 - "$c" "$e" "$CIUDADES/$c" "$TRABAJO/ambiente/$c.csv" "$((SECONDS - t0))" "$aqui" <<'FIN' || return 1
import csv, datetime, json, pathlib, re, sys
c, e, ciudad, ambiente, segundos, aqui = sys.argv[1:]
e = pathlib.Path(e)
codigo = (pathlib.Path(aqui) / "edificios.py").read_text() + (pathlib.Path(aqui) / "arboles_relieve.py").read_text()
temp = [bool(r["lst_c"]) for r in csv.DictReader(open(ambiente, encoding="utf-8"))]
listo = json.loads((e / "fuentes.json").read_text()) | {
    "lugar": c, "nombre": json.loads((pathlib.Path(ciudad) / "ciudad.json").read_text())["nombre"],
    "temperatura_pct_manzanas": round(100 * sum(temp) / len(temp), 1), "fecha": datetime.date.today().isoformat(),
    "overture": re.search(r"release/([\d.-]+)/", codigo)[1], "edificios": "Open Buildings 2.5D, 2023_06_30",
    "copa": re.search(r"forests/(v2[^{]+)/chm", codigo)[1], "segundos": int(segundos)}
(e / "listo.json").write_text(json.dumps(listo, ensure_ascii=False, indent=1))
print("  ", json.dumps(listo, ensure_ascii=False))
FIN
  mv -f "$CIUDADES/$c/imagenes/procedencia_imagenes.csv" "$CIUDADES/$c/" 2>/dev/null
  rm -rf "${CIUDADES:?}/$c/imagenes" "$CIUDADES/$c"/*.tif "$e/ob" "$e"/*.tif "$e"/*.geojsonl "$NOCHE/$c"
}

lugar() {
  local c="$1" e="$EDIFICIOS/$1" d="$CIUDADES/$1" t0=$SECONDS
  mkdir -p "$e" "$d"
  paso "$c" "$d/ciudad.json" py lugares --paso preparar --ciudades "$CIUDADES" "$c" &&
    ln -sfn "$d/manzanas.gpkg" "$e/manzanas.gpkg" &&
    paso "$c" "$e/fuentes.json" edif arboles_relieve previa "$c" &&
    paso "$c" "$d/temperatura.listo" marcar "$d/temperatura.listo" temperatura "$c" &&
    paso "$c" "$d/dosel_cobertura_10m.tif" uvs "$ambiental/ciudades.py" --base "$CIUDADES" --paso dosel --ciudad "$c" &&
    paso "$c" "$TRABAJO/ambiente/$c.csv" py ambiente_manzanas --ciudades "$CIUDADES" --salida "$TRABAJO/ambiente/$c.csv" "$c" &&
    paso "$c" "$e/mosaicos.listo" marcar "$e/mosaicos.listo" edif edificios mosaicos "$c" &&
    paso "$c" "$e/sombra_manzanas.csv" edif edificios sombra "$c" &&
    paso "$c" "$e/edificios.geojsonl" edif edificios overture "$c" &&
    paso "$c" "$e/relieve.tif" edif arboles_relieve relieve "$c" &&
    paso "$c" "$e/copa.tif" edif arboles_relieve copa "$c" &&
    paso "$c" "$e/sombra_total_manzanas.csv" edif arboles_relieve sombra "$c" &&
    paso "$c" "$e/mascara.listo" marcar "$e/mascara.listo" edif arboles_relieve mascara "$c" &&
    paso "$c" "$e/arboles.geojsonl" edif arboles_relieve arboles "$c" &&
    paso "$c" "$NOCHE/$c/alumbrado.geojsonl" py calles --paso lineas --marco "$crudos/marco/2020" \
      --entorno "$crudos/entorno" --ciudades "$CIUDADES" --salida "$NOCHE" "$c" &&
    paso "$c" "$TESELAS/alumbrado/$c.pmtiles" bash "$aqui/teselas.sh" lugar "$c" &&
    terminar "$c" "$t0"
}

mal=0
for clave in "$@"; do
  nombres=$(python3 -c "
import csv, sys
for r in csv.DictReader(open('$aqui/lugares.csv', encoding='utf-8')):
    if sys.argv[1] in (r['clave'], r['lugar']): print(r['lugar'])" "$clave")
  [ -n "$nombres" ] || { echo "$clave no está en lugares.csv"; mal=1; continue; }
  for c in $nombres; do
    # Las 23 de antes van con su clave corta: sus valores no se rehacen ni se borran sus rásteres.
    case "$c" in [0-9]*) ;; *) echo "$c ya está hecha"; continue ;; esac
    [ -e "$EDIFICIOS/$c/listo.json" ] && continue
    libres=$(df --output=avail -BG "$DISCO" | tail -1 | tr -dc 0-9)
    [ "$libres" -ge "$LIBRE_MIN" ] || { echo "ALTO: quedan $libres GB en $DISCO, menos de $LIBRE_MIN; $(date '+%F %T')"; exit 2; }
    echo "== $c $(date '+%F %T'), $libres GB libres"
    lugar "$c" || mal=1
  done
done
[ $mal = 0 ] && echo "LISTO $(date '+%F %T')" || { echo "con fallas: relanzar retoma ahí $(date '+%F %T')"; exit 1; }
