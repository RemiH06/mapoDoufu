#!/usr/bin/env bash
# Copia tablas de mapo_prod a mapo_dev de pruebas, para lo que se cargó en
# producción después del último respaldo. Solo tablas de fuentes: nunca users,
# teams ni nada que cuelgue de ellos. Corre en Pixilate:
#
#   bash ~/srv/mapo-pruebas/scripts/pruebas/tablas.sh fuente_casetas_osm fuente_casetas_tarifas
set -euo pipefail
[ $# -gt 0 ] || { echo "uso: tablas.sh tabla..." >&2; exit 1; }

args=()
for t in "$@"; do
  case $t in
    fuente_*|entidades|municipios|agebs|colonias*|codigos_postales*) args+=(-t "$t") ;;
    *) echo "no se copia $t: solo tablas de fuentes" >&2; exit 1 ;;
  esac
done

cd "$HOME/srv/mapo"
docker compose -p mapo-prod exec -T db pg_dump -U mapo -d mapo_prod -Fc "${args[@]}" |
  docker exec -i mapo-pruebas-db-1 pg_restore -U postgres -d mapo_dev \
    --no-owner --no-privileges --clean --if-exists
echo "copiadas: $*"
