#!/usr/bin/env bash
# Corre un script de scripts/capturas contra mapo-pruebas, en el contenedor de
# Playwright (trae Chromium y sus librerías; no hay que instalar Node en WSL).
# Corre en Pixilate:
#
#   MAPO_CORREO=... MAPO_CLAVE=... bash scripts/pruebas/capturas.sh pantallas.js antes
#
# Pasa TAM, MODO, NAVEGAR_MS, CIUDADES, HORAS, ESPERA, ACERCAR, SIN_ACETATO y ZONA si están puestas. Las capturas quedan en
# ~/srv/mapo-pruebas/scripts/capturas/salida/.
set -euo pipefail
cd "$HOME/srv/mapo-pruebas/scripts/capturas"
# La imagen tiene que ser de la misma versión que el paquete
version=$(grep -o '"playwright": "[0-9.]*"' package.json | grep -o '[0-9][0-9.]*')

# En la red del contenedor de mapo y por 127.0.0.1: la cookie de sesión es
# `secure` y Chromium solo la acepta por http en localhost. Con http://mapo:4000
# el inicio de sesión regresa al formulario. Las passkeys piden MAPO_URL con
# localhost (WebAuthn no acepta una IP).
docker run --rm --init --ipc=host --network container:mapo-pruebas-mapo-1 \
  --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -e MAPO_URL="${MAPO_URL:-http://127.0.0.1:4000}" -e MAPO_CORE_URL -e MAPO_CORREO -e MAPO_CLAVE -e MAPO_CORREO2 -e MAPO_CLAVE2 -e SESION -e TAM -e MODO -e NAVEGAR_MS -e CIUDADES -e HORAS -e ESPERA -e ACERCAR -e SIN_ACETATO -e ZONA \
  -v "$PWD":/capturas -w /capturas \
  "mcr.microsoft.com/playwright:v$version-noble" \
  sh -c '[ -d node_modules ] || npm ci --no-audit --no-fund; node "$@"' capturas "$@"
