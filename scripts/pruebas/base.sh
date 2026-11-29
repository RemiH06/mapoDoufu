#!/usr/bin/env bash
# Rehace mapo_dev de mapo-pruebas desde el último respaldo de producción y le
# quita las cuentas: usuarios, equipos y todo lo que cuelga de ellos (sesiones,
# capas, anotaciones, invitaciones). Quedan las fuentes. Corre en Pixilate:
#
#   bash ~/srv/mapo-pruebas/scripts/pruebas/base.sh [respaldo.dump]
#
# Tarda unos 20 minutos. Después, `mix ecto.migrate` por si dev trae migraciones
# que producción aún no.
set -euo pipefail

cd "$HOME/srv/mapo-pruebas"
dc() { docker compose -f docker-compose.yml -f docker-compose.pruebas.yml "$@"; }

respaldo=${1:-$(ls -1 "$HOME"/srv/mapo-respaldos/mapo_prod-*.dump | sort | tail -1)}
echo "respaldo: $respaldo"

dc up -d db
# Por TCP: la primera vez, la imagen arranca un servidor temporal solo por socket
# mientras carga PostGIS, y tocar la base en ese momento la rompe.
until dc exec -T db pg_isready -h 127.0.0.1 -U postgres -q; do sleep 2; done

dc stop mapo mapo_core 2>/dev/null || true
dc exec -T db dropdb -U postgres --if-exists mapo_dev
dc exec -T db createdb -U postgres mapo_dev
# En paralelo (-j) pg_restore necesita el archivo, no stdin
dc cp "$respaldo" db:/tmp/respaldo.dump
dc exec -T db pg_restore -U postgres -d mapo_dev --no-owner --no-privileges -j 4 \
  /tmp/respaldo.dump || echo "pg_restore terminó con avisos (revisar arriba)"
dc exec -T db rm -f /tmp/respaldo.dump

dc exec -T db psql -U postgres -d mapo_dev -v ON_ERROR_STOP=1 \
  -c "TRUNCATE users, teams RESTART IDENTITY CASCADE"

# Antes de levantar mapo: si el servidor y la migración compilan a la vez en el
# mismo _build, chocan. La primera vez el volumen de deps está vacío. mapo_test
# también: pytest de mapo_core la usa con las extensiones que crean las
# migraciones (unaccent), y en dev la dejaba lista el primer `mix test`.
dc stop mapo
dc run --rm -T mapo sh -c "mix deps.get && mix ecto.migrate &&
  MIX_ENV=test mix ecto.create --quiet && MIX_ENV=test mix ecto.migrate --quiet"
dc up -d
echo "listo: mapo_dev de $(basename "$respaldo"), sin cuentas"
