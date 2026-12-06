#!/usr/bin/env bash
# Accesibilidad de varios estados (docs/producto/accesibilidad.md). Por estado: su OSRM
# a pie con pie.sh (la caja del estado con 0.15 grados de margen), osrm_pie arriba con
# esos datos, `cli accesibilidad` a pie y en auto, y osrm_pie abajo. El país entero a pie
# no cabe en la memoria del WSL de Pixilate; un estado a la vez, sí.
#
# Uso, en el servidor: bash scripts/osrm/accesibilidad_estados.sh 01 02 ...
#   MAPO_DIR       clon de producción (~/srv/mapo)
#   PIE_ESTADOS    carpeta con un grafo por estado (~/srv/mapo-osrm-pie-estados)
#   PIE_PBF        pbf de México ya bajado (~/srv/mapo-osrm-pie/mexico-261120.osm.pbf)
#   ESTACIONES     estaciones de transporte masivo del país
#                  (~/srv/mapo-crudos/osm/transporte_masivo_mx.csv, de transporte_masivo_mx.py)
#   SERVICIOS      solo esos servicios, separados por espacio (todos si no se dice)
#   MODOS          solo esos modos (pie, auto; los dos si no se dice)
# Un estado que falla se anota y se sigue con el siguiente; el código final dice si hubo
# alguno. Volver a correrlo reusa los grafos ya hechos.
set -uo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
MAPO_DIR="${MAPO_DIR:-$HOME/srv/mapo}"
PIE_ESTADOS="${PIE_ESTADOS:-$HOME/srv/mapo-osrm-pie-estados}"
PIE_PBF="${PIE_PBF:-$HOME/srv/mapo-osrm-pie/mexico-261120.osm.pbf}"
ESTACIONES="${ESTACIONES:-$HOME/srv/mapo-crudos/osm/transporte_masivo_mx.csv}"
C="docker compose -p mapo-prod -f $MAPO_DIR/docker-compose.yml -f $MAPO_DIR/docker-compose.prod.yml"
fallos=()

caja() {  # oeste,sur,este,norte del estado con 0.15 grados de margen
  $C exec -T db psql -U mapo -d mapo_prod -Atc \
    "SELECT concat_ws(',', round(ST_XMin(b)::numeric - 0.15, 2), round(ST_YMin(b)::numeric - 0.15, 2),
                           round(ST_XMax(b)::numeric + 0.15, 2), round(ST_YMax(b)::numeric + 0.15, 2))
     FROM (SELECT ST_Extent(geom) AS b FROM entidades WHERE cve_ent = '$1') x" </dev/null
}

listo() {  # osrm-routed avisa cuando ya carga el grafo
  for _ in $(seq 90); do
    $C --profile calculo logs osrm_pie 2>/dev/null | grep -q "running and waiting for requests" && return 0
    sleep 2
  done
  return 1
}

for e in "$@"; do
  [[ "$e" =~ ^[0-9]{2}$ ]] || { echo "Estado inválido: $e" >&2; exit 64; }
  echo "== $e $(date -Is)"
  dir="$PIE_ESTADOS/$e"
  mkdir -p "$dir"
  # Liga dura: pie.sh lo encuentra y no vuelve a bajar 650 MB por estado.
  [ -e "$dir/$(basename "$PIE_PBF")" ] || ln "$PIE_PBF" "$dir/"
  b=$(caja "$e")
  echo "caja $b"
  if ! PBF_FECHA=$(basename "$PIE_PBF" | grep -o '[0-9]\{6\}') bash "$AQUI/pie.sh" "$dir" "$b"; then
    fallos+=("$e:grafo"); continue
  fi
  rm -f "$dir/$(basename "$PIE_PBF")"
  MAPO_OSRM_PIE_DATOS="$dir" $C --profile calculo up -d osrm_pie </dev/null
  if listo; then
    # shellcheck disable=SC2086  # SERVICIOS y MODOS son listas
    $C run --rm -T -v "$(dirname "$ESTACIONES"):/osm:ro" mapo_core python -u -m mapo_core.cli accesibilidad       --estado "$e" --estaciones "/osm/$(basename "$ESTACIONES")" ${SERVICIOS:+--servicios $SERVICIOS}       ${MODOS:+--modos $MODOS} </dev/null || fallos+=("$e:calculo")
  else
    fallos+=("$e:osrm_pie")
  fi
  $C --profile calculo stop osrm_pie </dev/null
  $C --profile calculo rm -f osrm_pie </dev/null
done

echo "== fin $(date -Is) fallos: ${fallos[*]:-ninguno}"
[ ${#fallos[@]} -eq 0 ]
