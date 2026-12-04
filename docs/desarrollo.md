# Desarrollo local

Todo corre en Docker; no hace falta Elixir ni Python instalados en la
máquina.

Desde el 2026-11-29 las pruebas, las capturas y la revisión en navegador
corren en Pixilate ([Pruebas en Pixilate](#pruebas-en-pixilate)): dev en
la laptop ocupaba unos 40 GB (la base, las imágenes, el mapa base y los
crudos) y la dejaba sin disco. En la laptop se edita; lo de abajo sigue
sirviendo para levantar dev en cualquier máquina.

## Pruebas en Pixilate

Un proyecto de Compose aparte, `mapo-pruebas`, en `~/srv/mapo-pruebas` del
WSL de Pixilate: es dev (`mix phx.server`, code reloader, `/dev/mailbox`),
con su propia base y sin tocar nada de `mapo-prod`
(`docker-compose.pruebas.yml`).

- **Código:** `scripts/pruebas/sincronizar.sh` (desde la laptop, en Git Bash)
  manda el árbol de trabajo tal cual, con cambios sin commit y archivos
  nuevos no ignorados, y del otro lado copia solo lo que cambió y borra lo
  que ya no está. No hay rsync en ninguna de las dos máquinas: sale de un
  índice temporal y `git archive`, así que llega con LF. Tarda unos 10 s.
  El código queda en el disco de WSL, no montado desde Windows: inotify
  funciona y las páginas no tardan los segundos del montaje 9p.
- **Base:** `scripts/pruebas/base.sh` rehace `mapo_dev` desde el último
  respaldo de producción (`~/srv/mapo-respaldos`, unos 20 minutos) y le
  quita usuarios, equipos y todo lo que cuelga de ellos. Las cuentas de
  producción nunca llegan a pruebas. `mapo_test` la crean `mix test` y
  `conftest.py` como en dev.
- **Tablas nuevas de producción:** lo que se cargó en producción después del último
  respaldo se trae con `scripts/pruebas/tablas.sh fuente_x ...` (solo tablas de fuentes).
- **OSRM:** el de producción, por un reenvío (`osrm`, socat) que es el único
  contenedor en las dos redes; los de pruebas no entran a la red de
  producción. Así hay cuotas, casetas y matrices grandes sin cargar otro
  OSRM (5 GB de RAM).
- **Mapa base y crudos:** `~/srv/mapo-plano` y `~/srv/mapo-crudos` (este,
  en `/crudos` de `mapo_core`, de lectura).
- **Puerto:** `127.0.0.1:1866` del WSL; la base y `mapo_core` no salen al
  host. Para verlo desde la laptop, `ssh -N -L 1866:127.0.0.1:1866 pixilate`
  y `http://127.0.0.1:1866`.

Pixilate tiene unos 4 GB de RAM libres con producción, Bakers y lo demás
arriba: conviene apagar pruebas al terminar.

```bash
# laptop
scripts/pruebas/sincronizar.sh

# Pixilate (ssh pixilate, wsl -d Debian), en ~/srv/mapo-pruebas.
# dc.sh es docker compose con los dos archivos, desde cualquier carpeta.
bash scripts/pruebas/base.sh                # la primera vez (construye y compila), o para refrescar la base
bash scripts/pruebas/dc.sh up -d
bash scripts/pruebas/dc.sh exec mapo mix precommit        # ~40 s
bash scripts/pruebas/dc.sh exec mapo_core pytest          # ~2 min
MAPO_CORREO=... MAPO_CLAVE=... bash scripts/pruebas/cuenta.sh       # cuenta con equipo para capturas
MAPO_CORREO=... MAPO_CLAVE=... bash scripts/pruebas/capturas.sh logistica29i.js antes
bash scripts/pruebas/dc.sh stop             # al terminar
```

Desde la laptop, sin entrar: `ssh pixilate "wsl -d Debian --cd ~ -- bash
srv/mapo-pruebas/scripts/pruebas/dc.sh exec -T mapo mix precommit"` (las
variables se pasan con `-- env MAPO_CORREO=... bash ...`). Sin `--cd ~`, `wsl`
arranca en la carpeta de Windows.

Las pruebas de `mapo` corren de cuatro en cuatro (`test/test_helper.exs`; `MAX_CASES`
lo cambia): comparten la VM de WSL con producción, y con una por núcleo la VM se trabó
el 2026-12-02 (producción dio 530 hasta `wsl --shutdown` y `schtasks /run /tn
bakery-wsl-debian`). Si se va a correr algo pesado, mirar antes `free -g` en WSL.

`capturas.sh` corre los scripts de `scripts/capturas/` en la imagen de
Playwright de la misma versión que `package.json` (trae Chromium; no hace
falta Node en WSL), en la red del contenedor de `mapo` y por
`http://127.0.0.1:4000`: la cookie de sesión es `secure` y Chromium solo la
acepta por http en localhost (con `http://mapo:4000` el inicio de sesión
regresa al formulario). No hay GPU: Chromium usa WebGL por software y `comun.js` se
lo pide explícito (`--use-angle=swiftshader`); sin eso, en celular el plano sale sin
pintar salvo las orillas. Las
capturas quedan en `~/srv/mapo-pruebas/scripts/capturas/salida/`; para
verlas en la laptop, desde `scripts/capturas/salida`:
`ssh pixilate "wsl -d Debian -- tar c -C ~/srv/mapo-pruebas/scripts/capturas/salida <corrida>" | tar x`.

## Levantar

```bash
docker compose up -d
```

| Servicio | Puerto en el host | Qué es |
|---|---|---|
| `mapo` | 1864 (contenedor: 4000) | Phoenix LiveView, `http://localhost:1864` |
| `mapo_core` | 8010 | FastAPI |
| `db` | 5432 | Postgres 16 + PostGIS, bases `mapo_dev` y `mapo_test` |

Los tres escuchan solo en `127.0.0.1`: dev trae `/dev/mailbox`, el
dashboard y la base con `postgres/postgres`, y nada de eso debe verse
desde la red local. Para entrar desde otra máquina propia, usar
`tailscale serve --bg 1864` en vez de abrir el puerto: lo ve solo la
tailnet, y se apaga con `tailscale serve reset` al terminar.

Mapo corre en el 1864 porque el 4000 estaba ocupado en la máquina de
desarrollo. Por eso `config.exs` trae `url: [port: 1864]`: sin eso, los
links de los correos (confirmación, magic link, invitaciones) salen con
el puerto interno 4000.

Correos en desarrollo: `http://localhost:1864/dev/mailbox` (no hay
adapter de correo real todavía, ver `producto/requisitos.md`).

## Mapa base en dev

El plano de todas las vistas lee `plano/mexico.pmtiles` (en la raíz del
repo, gitignorada; `MAPO_PLANO_DATOS` la cambia). Sin el archivo el
plano sale vacío, pero las capas encima funcionan. Para tenerlo (1.2 GB,
unos minutos):

```bash
scripts/plano/extraer.sh plano
```

En Windows, `pmtiles.exe` se baja a mano de las releases de go-pmtiles y
se pone en el PATH. Detalle y licencias en `docs/fuentes/plano.md`.

## OSRM en dev

El compose de dev no trae OSRM y `mapo_core` usa el demo público, que sirve para
una ruta o una isócrona, pero no se probó con las matrices de las zonas
candidatas: sin un OSRM propio, espera ver la línea recta con su aviso. Para
probarlas de verdad, con el mapa ya preprocesado (`fuentes/osrm.md`):

```bash
docker run -d --name mapo-osrm-dev --network mapodoufu_default \
  -v /ruta/a/osrm-data:/data:ro \
  ghcr.io/project-osrm/osrm-backend:v26.7.3-debian \
  osrm-routed --algorithm mld /data/mexico-latest.osrm
```

Tarda unos 5 minutos en cargar y ocupa 5 GB de RAM. Luego,
`MAPO_OSRM_URL=http://mapo-osrm-dev:5000` en `mapo_core/.env` y
`docker compose up -d mapo_core`.

Al medir contra el servidor desde Windows, usa `127.0.0.1`: `localhost` intenta
primero IPv6 y le suma 2 segundos a cada petición.

## Probar

```bash
docker compose exec mapo mix precommit          # formato, compilación, Credo (aviso) y tests de mapo
docker compose exec mapo_core pytest            # tests de mapo_core, contra mapo_test
```

Los tests de `mapo_core` usan una base real (`mapo_test`), cada uno en
su propia transacción que se revierte al final. `conftest.py` fuerza
`DATABASE_NAME=mapo_test` aunque el compose traiga `mapo_dev`. El
compose monta `mapo_core/tests`, así que no hace falta reconstruir la
imagen después de cambiar un test.

`mapo_core` instala las versiones exactas de `uv.lock`, con hashes (sesión 30b).
Para subir una dependencia: `uv lock --upgrade-package X` en la laptop,
`--build` de `mapo_core`, `pytest` y `pip-audit` sobre `uv export --frozen`.

**Basura en todas las rutas** (sesión 30b), dos arneses que toman las rutas del
código y no de una lista a mano, así que una ruta nueva entra sola:

- `mapo_core/tests/test_basura.py`: cada ruta del esquema de FastAPI con valores
  raros en cada campo (`²`, 40 cifras, `1e308`, NaN, NUL, listas, bytes sueltos);
  ninguna puede responder 500.
- `mapo/test/mapo_web/basura_test.exs`: cada pantalla GET del router con un
  marcador (`zqa"zqb'<zqx>`) y valores raros en cada parámetro que se lee de la
  URL; no puede tronar ni pintar el marcador sin escapar. También, ids de la ruta
  que no caben en `bigint` (404).

Los dos se comprobaron rompiendo a propósito la defensa (un manejador de
errores, un `raw` en el buscador) y viendo que fallan.

La cuota del equipo con subidas simultáneas no se puede probar en el sandbox de
Ecto (comparte una sola conexión): `scripts/pruebas/carrera_cuota.exs` lo hace
con conexiones de verdad en `mapo-pruebas` (8 subidas a la vez, pasa una).

Los contenedores de pruebas llevan tope de memoria (`docker-compose.pruebas.yml`):
comparten la VM de WSL con producción y una corrida sin tope la colgó entera el
2026-12-01. Si alguna vez hay que reiniciar WSL (`wsl --shutdown`), después hay
que relanzar la tarea `bakery-wsl-debian`, que la mantiene viva; sin ella WSL se
apaga solo al quedar inactivo y producción con él.

### Avisos de tamaño y complejidad

Desde la 30a, para que los archivos no crezcan sin que nadie lo note. Se
parte por responsabilidad, no por número de líneas: el aviso obliga a mirar.

| Chequeo | Dónde | Umbral | Si se pasa |
|---|---|---|---|
| Tamaño de archivo | `mapo/test/tamano_test.exs`, `mapo_core/tests/test_tamano.py` | 500 líneas | la prueba falla |
| Plantilla `~H` | `mapo/test/tamano_test.exs` | 150 líneas | la prueba falla |
| Complejidad, anidamiento, aridad, `quote` largo | Credo en `mix precommit` (`mapo/.credo.exs`) | complejidad 12, anidamiento 3, aridad 6, `quote` 150 | aviso, no detiene |
| Complejidad, ramas, sentencias | ruff (`[tool.ruff]` en `mapo_core/pyproject.toml`) | 12, 12, 50 | aviso, se corre a mano |

Los archivos que ya pasaban el umbral al poner el aviso están en
`tamano_excepciones.txt` (uno por lado) con su tamaño de ese día: no pueden
crecer, y la lista solo se achica. Al partir uno se baja su número o se borra
su renglón; si queda listado un archivo que ya está bajo el umbral, la prueba
pide borrarlo. Lo de `scripts/` no entra: son scripts de una entrega.

ruff no está en la imagen de producción ni lee el `pyproject.toml` del árbol
(el compose no lo monta); en pruebas:

```bash
dc.sh exec -T mapo_core sh -c 'cat > /app/pyproject.toml' < mapo_core/pyproject.toml
dc.sh exec -T mapo_core ruff check src tests   # pip install ruff si la imagen es vieja
```

Credo y ruff están en modo aviso hasta fijar los umbrales definitivos.

## Integración continua

`.github/workflows/ci.yml` (2026-12-04) corre en GitHub Actions, en cada push a `master` y
en cada PR, tres jobs; los dos de pruebas llevan su propio PostGIS
(`postgis/postgis:16-3.4-alpine`, la imagen de producción):

- **mapo:** en `elixir:1.17-slim`, `mix precommit` y `mix format --check-formatted`
  (`precommit` formatea en vez de fallar).
- **mapo_core:** Python 3.12 con las versiones de `uv.lock` (como la imagen), `pytest` y
  `ruff check` en modo aviso.
- **verde:** solo en un push a `master` y con los dos anteriores en verde, adelanta la
  rama `verde` a ese commit (sin `--force` y sin correr código del proyecto). Producción
  despliega lo que hay ahí ([despliegue.md](despliegue.md), "Despliegue por la rama
  `verde`").

No lleva secretos: el único permiso de escritura es el del job `verde` sobre el repo. Las
acciones son solo de GitHub, fijadas por SHA. Se trabaja en `master`, sin ramas.

Montarlo destapó una dependencia escondida: `mapo_core` usaba `unaccent`, que solo creaba
una migración de mapo; en una base limpia no existía. Ahora la crea `esquema/01_geo.sql`.
Las pruebas siguen corriéndose en Pixilate antes de cada commit: el CI es la red, no el
primer aviso.

## Revisar el diseño con capturas

Tests verdes no bastan para pantallas con plano. `scripts/capturas/` recorre
Mapo en dev con Playwright, en 1280×800, 390×844 y 844×390 y en los dos modos,
y deja las capturas en `scripts/capturas/salida/<corrida>/` (gitignorada).

```bash
cd scripts/capturas
npm install                     # Playwright; la primera vez, también
npx playwright install chromium
export MAPO_CORREO=... MAPO_CLAVE=...   # una cuenta de dev con equipo
node subir.js                   # opcional: tres capas inventadas al primer equipo
node pantallas.js antes         # todas las pantallas; reporte.json con scroll lateral y errores
node estados.js antes           # capas propias, coropleta, charola abierta, consulta resuelta
```

Con la máquina cargada, el montaje de Windows hace que cada página de dev tarde
decenas de segundos. Para capturas, una copia dentro del disco de Docker responde en
menos de uno (no ve los cambios del repo: `docker cp` del archivo a `/tmp/m/...`):

```bash
docker compose run --rm -d -p 127.0.0.1:1866:4000 --name mapo-rapido mapo   sh -c "mkdir -p /tmp/m && cp -r /app/. /tmp/m/ && cd /tmp/m && exec mix phx.server"
export MAPO_URL=http://127.0.0.1:1866      # al terminar: docker rm -f mapo-rapido
```

Hay scripts por sesión (`zona.js`, `buscador.js`, ...) que recorren una
sola función con su texto en `textos.md`. `TAM=celular,acostado` y
`MODO=dark` recortan la corrida; `NAVEGAR_MS` sube la espera de cada página
(180 s por omisión, para cuando el montaje de Docker va lento); un segundo argumento
filtra por nombre (`node pantallas.js antes buscador`). El equipo, la sesión y
las capas se leen de los enlaces de la cuenta: no hay ids que ajustar. Dev
compila cada página la primera vez, así que una corrida completa tarda varios
minutos. El reporte solo mide scroll lateral y errores de consola: los
defectos de acomodo salen de mirar las capturas.

## Cargar datos

```bash
docker compose exec mapo_core python -m mapo_core.cli estados
docker compose exec mapo_core python -m mapo_core.cli municipios --estado 14
docker compose exec mapo_core python -m mapo_core.cli agebs --estado 14
docker compose exec mapo_core python -m mapo_core.cli censo_poblacion --estado 14
docker compose exec mapo_core python -m mapo_core.cli denue --estado 14      # descarga masiva; reemplaza el estado (~5 min)
docker compose exec mapo_core python -m mapo_core.cli enigh
docker compose exec mapo_core python -m mapo_core.cli enoe --anio 2025 --trimestre trim3
docker compose exec mapo_core python -m mapo_core.cli sesnsp --archivo data/sesnsp/<archivo>.csv
docker compose exec mapo_core python -m mapo_core.cli shf       # índice de precios de vivienda (~12 s)
docker compose exec mapo_core python -m mapo_core.cli sniiv     # financiamientos, los 32 estados (~2 min)
docker compose exec mapo_core python -m mapo_core.cli eic2025   # Intercensal 2025, vivienda por municipio
docker compose exec mapo_core python -m mapo_core.cli envi      # renta y valor por estado (ENVI 2020)
docker compose exec mapo_core python -m mapo_core.cli imss data/imss   # empleo formal, archivos asg-*.csv(.gz) bajados a mano (~3 min por mes)
docker compose exec mapo_core python -m mapo_core.cli precio_estimado --archivo /app/data/precio_estimado/precio_ageb_v1.csv   # valor de suelo por AGEB (estudios/precio_estimado)
docker compose exec mapo_core python -m mapo_core.cli transporte --carpeta /app/data/transporte   # los GTFS de transporte.FEEDS (~4 min); en Git Bash, MSYS_NO_PATHCONV=1
docker compose exec mapo_core python -m mapo_core.cli transporte_osm /app/data/transporte/rutas-261120.opl   # rutas de OSM (scripts/transporte/rutas_osm.sh)
docker compose exec mapo_core python -m mapo_core.cli censos_economicos --estados 14 --carpeta /app/data/fuentes28   # Censos Económicos 2024 (baja el zip del estado)
docker compose exec mapo_core python -m mapo_core.cli efipem /app/data/fuentes28/efipem_municipal_csv.zip      # finanzas municipales (zip de INEGI bajado a mano, 109 MB)
docker compose exec mapo_core python -m mapo_core.cli rezago_social /app/data/fuentes28/GRS_AGEB_urbana_2020.xlsx   # CONEVAL
docker compose exec mapo_core python -m mapo_core.cli cngmd /app/data/fuentes28/conjunto_de_datos_ins_plan_ord_jur_cngmd2025_csv.zip
docker compose exec mapo_core python -m mapo_core.cli ambiental --crudos /app/data/crudos-ambiental [--fuente acuiferos,...]   # fuentes ambientales desde los crudos (docs/fuentes/ambientales.md)
docker compose exec mapo_core python -m mapo_core.cli metropolis          # Metrópolis de México 2020 (CSV del paquete), zona común
docker compose exec mapo_core python -m mapo_core.cli colonias /app/data/colonias/imc2020_shp.zip   # colonias de CONAPO, todo el país (~3 min)
docker compose exec mapo_core python -m mapo_core.cli codigos_postales /app/data/colonias/CP_Jal.zip  # polígonos de CP de SEPOMEX, bajados a mano (CP_14.zip o CP_Jal.zip)
docker compose exec mapo_core python -m mapo_core.cli similares --estado 14   # variables de municipios y colonias para /perfil (2.5 min); después de recargar censo, DENUE, accesibilidad, CE, IMSS, SESNSP o EFIPEM
docker compose exec mapo_core python -m mapo_core.cli status
```

Detalle y particularidades de cada fuente en `fuentes/`. Los archivos
que se descargan a mano (SESNSP) van en `mapo_core/data/`, gitignorado
y montado en el contenedor.

## Estudios en notebook

`estudios/` tiene análisis que no son parte de la app, cada uno con su propio
entorno de `uv` (no comparten dependencias con `mapo_core`):

```bash
cd estudios/sobrevivencia && uv sync && uv run jupyter lab   # docs/producto/sobrevivencia.md
cd estudios/precio_estimado && uv sync && uv run jupyter nbconvert --to notebook --execute --inplace precio_estimado.ipynb   # ~15 min; docs/producto/precio-estimado.md
```

El de precio estimado escribe `mapo_core/data/precio_estimado/precio_ageb_v1.csv`,
que se carga con:

```bash
docker compose exec mapo_core python -m mapo_core.cli precio_estimado --archivo /app/data/precio_estimado/precio_ageb_v1.csv
```

La taxonomía de rubros que usa sale de `mapo_core`:

```bash
docker compose exec mapo_core python -m mapo_core.cli taxonomia --estado 14   --municipios 039,120,098,101,097,070,051,044,124,002 --zona "Zona metropolitana de Guadalajara"   # ~12 min
```

## Troubleshooting ya resuelto

**Notas reales de troubleshooting en `mapo/Dockerfile`** (imagen base
`elixir:1.17-slim`, ambas ya corregidas):

- No trae `ca-certificates`, así que `mix local.hex` truena con
  `no_cacerts_found` al intentar hablar con Hex por HTTPS. Se
  corrigió instalando `ca-certificates` (y `git`, que también usa
  Phoenix) antes de cualquier comando `mix`.
- No trae `inotify-tools`, así que el live-reload (refrescar el
  navegador solo con guardar) no arranca dentro del contenedor: avisa
  con `warning`, no truena, pero se pierde la comodidad. Se corrigió
  agregando `inotify-tools` al mismo paso de `apt-get install`.
- El bind mount `./mapo:/app` en `docker-compose.yml` tapa el
  `mix.lock` que `mix deps.get` genera **dentro** de la imagen al
  construirla (nunca llega al disco real). Hay que correr `mix
  deps.get` una vez ya con el volumen montado
  (`docker compose run --rm mapo mix deps.get`) para que `mix.lock`
  quede en el host. Los directorios `_build/` y `deps/` sí tienen
  volúmenes nombrados propios en el compose, por eso no se pierden
  entre reinicios.
- No trae herramientas de compilación (`make`, gcc). `bcrypt_elixir`
  (dependencia que agrega `mix phx.gen.auth`) compila un NIF en C y
  truena con `"make" not found in the path`. Se corrigió agregando
  `build-essential` al mismo paso de `apt-get install`.
- `config/dev.exs` y `config/test.exs` traen `hostname: "localhost"`
  a fuerza para el `Repo`, que dentro de un contenedor apunta al
  propio contenedor, no al servicio `db`. Se corrigió cambiando ambos
  a `System.get_env("DATABASE_HOST", "localhost")`, con `DATABASE_HOST:
  db` puesto en `docker-compose.yml`. Aplica a cualquier config nueva
  que agregue conexión a la base.
- **Tailwind se recompila por sondeo, no con `--watch`.** Docker
  Desktop monta el código con 9p, que no entrega eventos de inotify, y
  el binario de Tailwind 4 no tiene opción de sondeo. En dev, el watcher
  es `MapoWeb.TailwindSondeo` (`config/dev.exs`): revisa cada segundo
  el mtime de lo que Tailwind lee (`assets/` y `lib/mapo_web`) y
  recompila completo si algo cambió. Tarda de 3 a 5 segundos en
  reflejarse; recargar el navegador después. `docker compose exec mapo
  mix tailwind mapo` sigue sirviendo para forzarlo.
  El code reloader de Phoenix (`.ex`/`.heex`) y el watcher de esbuild
  (JS) no dependen de inotify y funcionan normal.
- **En dev cada página tarda 1 a 2.5 s en responder.** El code reloader
  corre `mix compile` en cada petición HTTP, y revisar el código por
  9p cuesta unos 4 ms por archivo (`compile.elixir` sin cambios: 0.6 s
  aislado, más con el sondeo de Tailwind compitiendo). Prod responde en
  30 ms. El socket `/live` no corre el reloader (`code_reloader: false`
  en `endpoint.ex`): si lo corre, el join pasa de los 2.5 s de
  `longPollFallbackMs`, LiveView cae a longpoll y sale el aviso de "No
  encontramos conexión a internet". La cura de fondo sería tener el
  código en el sistema de archivos de WSL en vez de montarlo desde
  Windows. Con la máquina cargada llega a 20 s o más por página; para
  revisar en navegador conviene una copia fuera del montaje, en otro
  puerto, que responde en 0.3 s (y `docker cp mapo/assets/. mapo-copia:/tmp/app/assets`
  después de cada cambio):

  ```bash
  docker compose run -d --no-deps --name mapo-copia -p 127.0.0.1:1899:4000 mapo sh -c     "mkdir /tmp/app && cd /app && cp -r lib assets config priv mix.exs mix.lock test .formatter.exs deps _build /tmp/app/ && cd /tmp/app && exec mix phx.server"
  docker rm -f mapo-copia   # al terminar
  ```
- **`mix phx.gen.context` en Phoenix 1.8 agrega "scope" automático si
  el nombre de un campo `:references` coincide con el patrón de
  dueño único** (ej. un `user_id` en un recurso nuevo): mete una
  columna `user_id` con `on_delete: :delete_all` y un changeset de
  3 argumentos que asume "este recurso le pertenece a un solo
  usuario". Pasó al generar `Team` (se me olvidó `--no-scope`, y para
  un equipo compartido por varias personas esa semántica es
  exactamente la incorrecta: si se borra el usuario dueño, se borraría
  el equipo entero). Se corrigió a mano: `teams` sin `user_id`, la
  propiedad sale de `team_memberships` (rol `owner`). Lección: antes de
  generar un recurso que NO es propiedad exclusiva de un solo usuario
  (equipos, cualquier cosa compartida), pasar `--no-scope` desde el
  principio, o revisar la migración/changeset generados antes de
  migrar. Para `Membership` sí hizo falta `--no-scope` explícito,
  porque el generador detecta el choque de nombre con `user_id` y
  truena pidiéndolo (`Reference :user_id has the same name as the
  scope schema key`).
- **Generadores de Phoenix con salida "You are generating into an
  existing context" o el resumen final de `phx.gen.auth` esperan
  confirmación `[Yn]` por stdin.** Sin TTY (como al correrlos vía
  `docker compose exec -T`), el prompt no se ve y el generador no
  crea nada, sin marcar error (exit code 0). Hay que anteponer `yes |`
  al comando para que no se quede esperando en silencio.
- **`geo_postgis`: el `types: Mapo.PostgresTypes` va en
  `config :mapo, Mapo.Repo, types: ...` (config/config.exs), NO como
  argumento de `use Ecto.Repo` en `repo.ex`.** Ponerlo ahí no truena
  ni avisa nada raro al compilar; el error real solo aparece hasta
  que se intenta leer/escribir una columna `geometry`
  (`Postgrex.QueryError: type 'geometry' can not be handled by the
  types module Postgrex.DefaultTypes`), que además pasa por el pool
  de conexiones y desconecta la conexión activa. Costó una vuelta
  completa de tests fallando para diagnosticarlo.
- **Autorización de un solo recurso (ej. `get_sesion!`) en dos pasos
  separados (buscar, luego autorizar) revela más de lo necesario**:
  alguien sin acceso puede distinguir "no existe" (`Ecto.NoResultsError`
  del primer paso) de "existe pero no es tuyo" (`MatchError` del
  segundo). La corrección es una sola consulta con join contra la
  membresía (mismo patrón que ya usaba `Teams.get_team!`), para que
  ambos casos regresen exactamente el mismo error. Vale la pena
  revisar esto en cualquier `get_*!` nuevo que dependa de una relación
  indirecta (a través de otra tabla) para la autorización, no solo de
  una columna directa en el propio registro.
- **`mix deps.get` avisó de una vulnerabilidad real y no relacionada**
  (`mix hex.audit`, no solo `deps.get`, da el detalle completo): dos
  CVEs en `bandit` (el servidor HTTP), una de severidad alta
  (agotamiento de recursos vía ventana de HTTP/2, deja procesos Plug
  atorados indefinidamente). Se corrigió con `mix deps.update bandit`
  (había una version parchada, publicada el mismo dia). Vale la pena
  correr `mix hex.audit` de cuando en cuando, no solo cuando `deps.get`
  lo menciona de pasada.
