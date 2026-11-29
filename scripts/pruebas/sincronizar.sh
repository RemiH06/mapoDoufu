#!/usr/bin/env bash
# Manda el árbol de trabajo a ~/srv/mapo-pruebas en Pixilate: lo que tiene commit,
# los cambios sin commit y los archivos nuevos que no estén ignorados.
#
#   scripts/pruebas/sincronizar.sh [host]      # host de ssh, pixilate por omisión
#
# Sale de un índice temporal para no tocar el de verdad, y de `git archive` para
# que los archivos lleguen con LF aunque Windows los tenga con CRLF.
set -euo pipefail

host=${1:-pixilate}
cd "$(git rev-parse --show-toplevel)"

indice=$(mktemp)
trap 'rm -f "$indice"' EXIT
cp "$(git rev-parse --git-path index)" "$indice"
GIT_INDEX_FILE=$indice git add -A
arbol=$(GIT_INDEX_FILE=$indice git write-tree)

git -c core.autocrlf=false archive --format=tar "$arbol" | gzip -1 |
  ssh "$host" "wsl -d Debian -- bash -c 'rm -rf ~/srv/mapo-pruebas/.entrada && mkdir -p ~/srv/mapo-pruebas/.entrada && tar xzf - -C ~/srv/mapo-pruebas/.entrada && bash ~/srv/mapo-pruebas/.entrada/scripts/pruebas/recibir.sh'"
