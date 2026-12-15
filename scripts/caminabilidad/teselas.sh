#!/usr/bin/env bash
# Los tres mosaicos del 3D de /mapa (edificios, copas y alumbrado), por partes: uno por lugar y
# luego todos unidos (docs/producto/caminabilidad.md, "Agregar lugares"). Rehacerlos enteros tardaba
# 26 minutos con 23 metrópolis; unirlos, unos pocos.
#
#   bash scripts/caminabilidad/teselas.sh lugar NOMBRE    # TESELAS/CAPA/NOMBRE.pmtiles
#   bash scripts/caminabilidad/teselas.sh unir            # TESELAS/CAPA.pmtiles, de todos los que haya
#
# Cada lugar sale de EDIFICIOS/NOMBRE/{edificios,arboles}.geojsonl y NOCHE/NOMBRE/alumbrado.geojsonl.
# Sin nada que pintar (sin copa, por ejemplo) queda un archivo vacío, que no se une.
set -euo pipefail

estudios="${ESTUDIOS:-$HOME/srv/mapo-estudios}"
EDIFICIOS="${EDIFICIOS:-$estudios/edificios36}"
NOCHE="${NOCHE:-$estudios/noche53}"
TESELAS="${TESELAS:-$estudios/metropolis/teselas}"
imagen=mapo-tippecanoe
mkdir -p "$TESELAS"/{edificios,arboles,alumbrado}

docker image inspect "$imagen" >/dev/null 2>&1 || docker build -q -t "$imagen" - >/dev/null <<'FIN'
FROM debian:trixie-slim
RUN apt-get update -qq && apt-get install -y -qq tippecanoe >/dev/null && rm -rf /var/lib/apt/lists/*
FIN

# Con tope de memoria: la VM de WSL es la misma de producción y un exceso la cuelga entera.
correr() {
  docker run --rm --network none --memory 3g --user "$(id -u):$(id -g)" \
    -v "$EDIFICIOS:/e:ro" -v "$NOCHE:/n:ro" -v "$TESELAS:/t" "$imagen" "$@" </dev/null
}

case "${1:-}" in
lugar)
  c="${2:?falta el lugar}"
  for capa in edificios arboles alumbrado; do
    salida="$TESELAS/$capa/$c.pmtiles"
    [ -e "$salida" ] && continue
    if [ $capa = alumbrado ]; then origen="n/$c/$capa.geojsonl" real="$NOCHE/$c/$capa.geojsonl"
    else origen="e/$c/$capa.geojsonl" real="$EDIFICIOS/$c/$capa.geojsonl"; fi
    [ -e "$real" ] || { echo "falta $real"; exit 1; }
    if [ ! -s "$real" ]; then : >"$salida"; continue; fi
    correr tippecanoe -q -o "/t/$capa/$c.parcial.pmtiles" --force -l "$capa" -Z14 -z16 \
      --no-tile-size-limit --no-feature-limit --simplification=2 -P "/$origen"
    mv "$TESELAS/$capa/$c.parcial.pmtiles" "$salida"
  done
  ;;
unir)
  for capa in edificios arboles alumbrado; do
    partes=()
    for f in "$TESELAS/$capa"/*.pmtiles; do
      case "$f" in *.parcial.pmtiles) continue ;; esac
      [ -s "$f" ] && partes+=("/t/$capa/$(basename "$f")")
    done
    correr tile-join -q -o "/t/$capa.parcial.pmtiles" --force --no-tile-size-limit "${partes[@]}"
    mv "$TESELAS/$capa.parcial.pmtiles" "$TESELAS/$capa.pmtiles"
    echo "$capa.pmtiles: ${#partes[@]} lugares, $(($(stat -c %s "$TESELAS/$capa.pmtiles") / 1000000)) MB"
  done
  ;;
*) echo "uso: teselas.sh lugar NOMBRE | unir"; exit 1 ;;
esac
