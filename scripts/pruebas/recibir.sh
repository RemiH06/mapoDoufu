#!/usr/bin/env bash
# Lado de Pixilate de sincronizar.sh. Pasa de .entrada al árbol de pruebas solo
# lo que cambió, para no mover la fecha de lo demás (Mix y el sondeo de Tailwind
# recompilan por fecha), y borra lo que ya no está en el repo.
#
# El árbol de pruebas es un repo de git sin commits: solo sirve para que
# `git ls-files -o --exclude-standard` respete el .gitignore y no borre lo que
# genera el entorno (priv/static/assets, node_modules, capturas, cachés).
set -euo pipefail

destino=$HOME/srv/mapo-pruebas
entrada=$destino/.entrada
lista=$(mktemp)
trap 'rm -f "$lista"' EXIT

if [ ! -d "$destino/.git" ]; then
  git -C "$destino" init -q
  printf '.entrada/\n' >> "$destino/.git/info/exclude"
fi

(cd "$entrada" && find . -type f -printf '%P\n' | LC_ALL=C sort) > "$lista"

cambiados=0
while IFS= read -r f; do
  if ! cmp -s "$entrada/$f" "$destino/$f"; then
    mkdir -p "$destino/$(dirname "$f")"
    cp -p "$entrada/$f" "$destino/$f"
    cambiados=$((cambiados + 1))
  fi
done < "$lista"

borrados=0
while IFS= read -r f; do
  rm -f "$destino/$f"
  echo "borrado: $f"
  borrados=$((borrados + 1))
done < <(git -C "$destino" ls-files -o --exclude-standard | LC_ALL=C sort | LC_ALL=C comm -23 - "$lista")

rm -rf "$entrada"
echo "mapo-pruebas: $cambiados archivos nuevos o cambiados, $borrados borrados"
