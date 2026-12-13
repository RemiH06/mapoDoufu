#!/usr/bin/env bash
# Todo lo que pide una metrópoli nueva con calor, dosel, sombra y 3D, en orden y sin cargar nada
# (docs/producto/caminabilidad.md, "Agregar una metrópoli"). Antes, la ciudad va en CIUDADES de
# scripts/ambiental/ciudades.py y de edificios.py (con su zona horaria si no es la del centro).
#
#   systemd-run --user --unit=metropolis -p MemoryMax=3G bash scripts/caminabilidad/metropolis.sh ciudad ...
#
# Se puede relanzar: cada paso se salta si su salida ya existe. Los logs, uno por ciudad, y
# `cadena.log` en LOGS. Al final junta los CSV de todas en TRABAJO/juntos y hace las tres teselas
# (los .pmtiles quedan en EDIFICIOS y NOCHE): copiarlos a producción es otro paso, a mano.
set -uo pipefail

aqui="$(cd "$(dirname "$0")" && pwd)"
estudios="${ESTUDIOS:-$HOME/srv/mapo-estudios}"
crudos="${CRUDOS:-$HOME/srv/mapo-crudos/ambiental}"
CIUDADES="$estudios/ciudades/salida"
EDIFICIOS="$estudios/edificios36"
NOCHE="$estudios/noche53"
TRABAJO="${TRABAJO:-$estudios/metropolis}"
LOGS="$TRABAJO/logs"
export UV="${UV:-$HOME/.local/bin/uv}"
[ $# -gt 0 ] || { echo "faltan ciudades"; exit 1; }
mkdir -p "$LOGS" "$TRABAJO/ambiente" "$TRABAJO/juntos"
exec >>"$LOGS/cadena.log" 2>&1

# paso CIUDAD SALIDA orden...: corre la orden si no existe SALIDA; falla si al terminar no está.
paso() {
  local c="$1" salida="$2"; shift 2
  [ -s "$salida" ] && return 0
  echo "   $(date '+%T') $(basename "$salida")"
  "$@" >>"$LOGS/$c.log" 2>&1 && [ -s "$salida" ] && return 0
  echo "   FALLÓ $c, $(basename "$salida"): $(tail -2 "$LOGS/$c.log" | tr '\n' ' ')"
  return 1
}
py() { "$UV" run -q --script "$aqui/$1.py" "${@:2}"; }
edif() { py "$1" --ciudades "$CIUDADES" --salida "$EDIFICIOS" --paso "$2" "$3"; }

mal=0
for c in "$@"; do
  echo "== $c $(date '+%F %T')"
  e="$EDIFICIOS/$c"
  mkdir -p "$e"
  # ob.json se escribe antes de bajar los mosaicos: la marca dice que terminaron.
  mosaicos() { edif edificios mosaicos "$c" && date >"$e/mosaicos.listo"; }
  paso "$c" "$CIUDADES/$c/dosel_cobertura_10m.tif" bash "$aqui/../ambiental/ciudades.sh" "$CIUDADES" "$c" &&
    paso "$c" "$CIUDADES/$c/temperatura_superficie_secas_2025_C.tif" bash "$aqui/../ambiental/ciudades.sh" "$CIUDADES" "$c" &&
    paso "$c" "$TRABAJO/ambiente/$c.csv" py ambiente_manzanas --ciudades "$CIUDADES" --salida "$TRABAJO/ambiente/$c.csv" "$c" &&
    paso "$c" "$e/mosaicos.listo" mosaicos &&
    paso "$c" "$e/sombra_manzanas.csv" edif edificios sombra "$c" &&
    paso "$c" "$e/edificios.geojsonl" edif edificios overture "$c" &&
    paso "$c" "$e/relieve.tif" edif arboles_relieve relieve "$c" &&
    paso "$c" "$e/copa.tif" edif arboles_relieve copa "$c" &&
    paso "$c" "$e/sombra_total_manzanas.csv" edif arboles_relieve sombra "$c" &&
    paso "$c" "$e/mascara.csv" edif arboles_relieve mascara "$c" &&
    paso "$c" "$e/arboles.geojsonl" edif arboles_relieve arboles "$c" &&
    paso "$c" "$NOCHE/$c/alumbrado.geojsonl" py calles --paso lineas --marco "$crudos/marco/2020" \
      --entorno "$crudos/entorno" --ciudades "$CIUDADES" --salida "$NOCHE" "$c" || mal=1
done
[ $mal = 0 ] || { echo "con fallas: sin juntar ni teselas; corregir y relanzar $(date '+%F %T')"; exit 1; }

# juntar SALIDA archivo...: un encabezado y los renglones de todos.
juntar() {
  local salida="$1"; shift
  { head -1 "$1"; for f in "$@"; do tail -n +2 "$f"; done; } >"$salida.parcial" && mv "$salida.parcial" "$salida"
  echo "juntas: $(($(wc -l <"$salida") - 1)) manzanas en $(basename "$salida")"
}
# Las de antes del script están ya juntas en los crudos: se les quitan las ciudades de ahora
# (solo por su segunda columna: ",25.2.01," suelto también casaba con 25 píxeles y 2.01 de dosel).
nuevas=$(for c in "$@"; do python3 -c "import json;print(json.load(open('$CIUDADES/$c/ciudad.json'))['clave_metropoli'])"; done | paste -sd'|')
grep -vE "^[^,]*,(${nuevas//./\\.})," "$crudos/caminabilidad/ambiente_manzanas.csv" >"$TRABAJO/ambiente_previas.csv"
juntar "$TRABAJO/juntos/ambiente_manzanas.csv" "$TRABAJO/ambiente_previas.csv" $(for c in "$@"; do echo "$TRABAJO/ambiente/$c.csv"; done)
juntar "$TRABAJO/juntos/sombra_manzanas.csv" "$EDIFICIOS"/*/sombra_manzanas.csv
juntar "$TRABAJO/juntos/sombra_total_manzanas.csv" "$EDIFICIOS"/*/sombra_total_manzanas.csv

for t in "edificios $EDIFICIOS" "arboles_relieve $EDIFICIOS" "calles $NOCHE"; do
  read -r script salida <<<"$t"
  "$UV" run -q --script "$aqui/$script.py" --paso teselas --salida "$salida" \
    $([ "$script" = calles ] || echo --ciudades "$CIUDADES") >"$LOGS/teselas_$script.log" 2>&1 &&
    tail -1 "$LOGS/teselas_$script.log" || { echo "FALLÓ teselas $script"; exit 1; }
done
echo "LISTO $(date '+%F %T')"
