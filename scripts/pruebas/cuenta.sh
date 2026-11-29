#!/usr/bin/env bash
# Crea o pone al día la cuenta de las capturas en mapo-pruebas (ver cuenta.exs).
# Corre en Pixilate: MAPO_CORREO=... MAPO_CLAVE=... bash scripts/pruebas/cuenta.sh
set -euo pipefail
cd "$HOME/srv/mapo-pruebas"
: "${MAPO_CORREO:?falta MAPO_CORREO}" "${MAPO_CLAVE:?falta MAPO_CLAVE}"
docker compose -f docker-compose.yml -f docker-compose.pruebas.yml exec -T \
  -e MAPO_CORREO -e MAPO_CLAVE mapo mix run -e "$(cat scripts/pruebas/cuenta.exs)"
