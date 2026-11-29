#!/usr/bin/env bash
# docker compose de mapo-pruebas, desde cualquier carpeta. En Pixilate:
#   bash ~/srv/mapo-pruebas/scripts/pruebas/dc.sh exec mapo mix precommit
# Desde la laptop:
#   ssh pixilate "wsl -d Debian --cd ~ -- bash srv/mapo-pruebas/scripts/pruebas/dc.sh exec -T mapo_core pytest"
set -euo pipefail
cd "$HOME/srv/mapo-pruebas"
exec docker compose -f docker-compose.yml -f docker-compose.pruebas.yml "$@"
