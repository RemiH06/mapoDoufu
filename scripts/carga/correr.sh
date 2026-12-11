#!/usr/bin/env bash
# Prueba de carga del buscador (docs/guias/carga.md), en el servidor: Gatling en un
# contenedor dentro de la red de producción, contra mapo_core. Mientras corre, anota memoria y
# CPU de los contenedores cada 5 s y, si la VM baja de MINIMO_MB disponibles, para la prueba
# (la VM de WSL se colgó dos veces con cargas pesadas).
#
# Uso: bash scripts/carga/correr.sh [SALIDA]
#   SALIDA            carpeta del informe (~/srv/mapo-estudios/carga-AAAAMMDD-HHMM)
#   CARGA_BASE, CARGA_PASO, CARGA_ESCALONES, CARGA_MINUTOS   escalones (BuscadorSimulation)
#   MINIMO_MB         memoria disponible mínima de la VM (800)
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
PREGUNTAS="${PREGUNTAS:-$AQUI/../../mapo_core/tests/buscador_modelo/preguntas.jsonl}"
SALIDA="${1:-$HOME/srv/mapo-estudios/carga-$(date +%Y%m%d-%H%M)}"
MINIMO_MB="${MINIMO_MB:-800}"
RED="${RED:-mapo-prod_interna}"
mkdir -p "$SALIDA" "$AQUI/src/test/resources" "$HOME/.m2-carga"

python3 - "$PREGUNTAS" "$AQUI/src/test/resources/preguntas.json" <<'PY'
import json, sys
filas = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8") if l.strip()]
json.dump([{"texto": f["texto"], "cve_ent": f["cve_ent"]} for f in filas], open(sys.argv[2], "w", encoding="utf-8"),
          ensure_ascii=False)
print(len(filas), "preguntas")
PY

vigilar() {
  echo "hora,contenedor,cpu,memoria,disponible_mb" > "$SALIDA/recursos.csv"
  while sleep 5; do
    local libre hora
    libre=$(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo)
    hora=$(date +%T)
    docker stats --no-stream --format '{{.Name}},{{.CPUPerc}},{{.MemUsage}}' |
      grep -E '^mapo-(prod|carga)' | sed "s|^|$hora,|; s|\$|,$libre|" >> "$SALIDA/recursos.csv"
    if [ "$libre" -lt "$MINIMO_MB" ]; then
      echo "$hora: quedan $libre MB, se para la prueba" | tee -a "$SALIDA/parada.txt"
      docker stop mapo-carga >/dev/null 2>&1 || true
    fi
  done
}
vigilar &
VIGIA=$!
trap 'kill $VIGIA 2>/dev/null || true' EXIT

# En la red normal (Maven baja Gatling) y también en la de producción, que no sale a internet.
docker rm -f mapo-carga >/dev/null 2>&1 || true
docker create --name mapo-carga --memory 1500m \
  -e CARGA_BASE -e CARGA_PASO -e CARGA_ESCALONES -e CARGA_MINUTOS \
  -v "$AQUI":/carga -v "$HOME/.m2-carga":/root/.m2 -w /carga \
  maven:3.9-eclipse-temurin-21 \
  mvn -q -B io.gatling:gatling-maven-plugin:4.22.4:test -Dgatling.simulationClass=mapo.BuscadorSimulation >/dev/null
docker network connect "$RED" mapo-carga
docker start -a mapo-carga || echo "Gatling salió con error"
docker rm mapo-carga >/dev/null

ultimo=$(ls -td "$AQUI"/target/gatling/*/ 2>/dev/null | head -1)
[ -n "$ultimo" ] && cp -r "$ultimo" "$SALIDA/informe"
echo "Informe en $SALIDA"
