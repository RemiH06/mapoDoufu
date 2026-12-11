#!/usr/bin/env bash
# Accesibilidad en transporte público de varios estados (docs/producto/accesibilidad.md,
# "En transporte público"). Por estado: `cli accesibilidad-tp preparar` en mapo_core, r5 en
# su propio contenedor con tope de memoria y `cli accesibilidad-tp cargar`. Antes tiene que
# estar el cálculo a pie del estado (accesibilidad_estados.sh): de ahí salen los destinos,
# el grafo de la calle (su pie.osm.pbf) y el tiempo a pie que se compara.
#
# Uso, en el servidor: bash scripts/r5/accesibilidad_tp.sh 09 14 ...
#   MAPO_DIR     clon de producción (~/srv/mapo)
#   PIE_ESTADOS  carpeta con un grafo a pie por estado (~/srv/mapo-osrm-pie-estados)
#   TRABAJO      carpeta de trabajo, una por estado (~/srv/mapo-r5)
#   GTFS         carpeta con los zip ya bajados (clave.zip); si no se da, se bajan
#   R5_MEMORIA   tope del contenedor de r5 (6g; Java usa 1 GB menos)
#   COMPOSE      otro docker compose (pruebas: "bash ~/srv/mapo-pruebas/scripts/pruebas/dc.sh")
# Un estado que falla se anota y se sigue con el siguiente. Un estado sin GTFS se salta.
set -uo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
MAPO_DIR="${MAPO_DIR:-$HOME/srv/mapo}"
PIE_ESTADOS="${PIE_ESTADOS:-$HOME/srv/mapo-osrm-pie-estados}"
TRABAJO="${TRABAJO:-$HOME/srv/mapo-r5}"
R5_MEMORIA="${R5_MEMORIA:-6g}"
IMAGEN=mapo-r5
C="${COMPOSE:-docker compose -p mapo-prod -f $MAPO_DIR/docker-compose.yml -f $MAPO_DIR/docker-compose.prod.yml}"
fallos=()

docker build -q -t "$IMAGEN" "$AQUI" >/dev/null || { echo "No se pudo construir $IMAGEN" >&2; exit 1; }
mkdir -p "$TRABAJO/cache"

for e in "$@"; do
  [[ "$e" =~ ^[0-9]{2}$ ]] || { echo "Estado inválido: $e" >&2; exit 64; }
  echo "== $e $(date -Is)"
  pbf="$PIE_ESTADOS/$e/pie.osm.pbf"
  [ -f "$pbf" ] || { echo "falta $pbf (accesibilidad_estados.sh $e)"; fallos+=("$e:pbf"); continue; }
  dir="$TRABAJO/$e"
  rm -rf "$dir" && mkdir -p "$dir" && chmod 777 "$dir"  # mapo_core corre como nobody
  extra=()
  [ -n "${GTFS:-}" ] && extra=(-v "$GTFS:/gtfs:ro")
  if ! $C run --rm -T -v "$dir:/tp" "${extra[@]}" mapo_core python -u -m mapo_core.cli accesibilidad-tp preparar \
      --estado "$e" --carpeta /tp ${GTFS:+--gtfs /gtfs} </dev/null; then
    echo "$e: sin GTFS o sin destinos, se salta"; fallos+=("$e:preparar"); continue
  fi
  if ! docker run --rm --name "mapo-r5-$e" --memory "$R5_MEMORIA" --memory-swap "$R5_MEMORIA" \
      -e R5PY_MEM="$(( ${R5_MEMORIA%g} - 1 ))G" -v "$dir:/tp" -v "$(dirname "$pbf"):/red:ro" \
      -v "$TRABAJO/cache:/root/.cache" "$IMAGEN" python -u /app/calcular.py /tp /red/pie.osm.pbf </dev/null; then
    fallos+=("$e:r5"); continue
  fi
  $C run --rm -T -v "$dir:/tp" mapo_core python -u -m mapo_core.cli accesibilidad-tp cargar \
    --estado "$e" --carpeta /tp </dev/null || fallos+=("$e:cargar")
done

if [ ${#fallos[@]} -gt 0 ]; then
  echo "Fallaron: ${fallos[*]}" >&2
  exit 1
fi
echo "Listo: $*"
