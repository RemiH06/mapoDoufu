# Despliegue

Cómo se corre Mapo en producción. Lo de desarrollo está en
[desarrollo.md](desarrollo.md).

## Forma

`docker-compose.prod.yml` se monta encima de `docker-compose.yml`:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

| Servicio | Imagen | Puerto en el host | Red |
|---|---|---|---|
| `mapo` | release de Phoenix (`mapo/Dockerfile.prod`) | `127.0.0.1:1865` | `interna` y `default` |
| `mapo_core` | la de dev, sin `--reload`, sin montajes y sin root | ninguno | `interna` y `default` |
| `db` | `postgis/postgis:16-3.4-alpine` | ninguno | `interna` |
| `osrm` | `ghcr.io/project-osrm/osrm-backend:v26.7.3-debian` | ninguno | `interna` |

- `name: mapo-prod` separa contenedores, redes y volúmenes de los de
  dev: la base de producción es el volumen `mapo-prod_mapo_db_data`.
- La red `interna` no tiene salida a internet. `mapo_core` también está
  en `default` para refrescar fuentes con el CLI; `mapo`, porque Docker
  no publica puertos desde una red interna.
- El único puerto en el host escucha en `127.0.0.1` y no es el 1864 de
  dev: si alguien levanta dev en el servidor por error, lo que se
  publique hacia fuera no incluye `/dev/mailbox` ni el dashboard.
- Todo lleva `restart: unless-stopped`, logs rotados (3 × 10 MB) y
  `healthcheck` (salvo OSRM, que no trae cliente HTTP en la imagen).

Los archivos que sube un equipo pasan por `mapo` y `mapo_core` en memoria: un
archivo de 50 MB puede ocupar varias veces eso mientras se interpreta. No hay
volumen nuevo; las capas viven en la base y entran al respaldo
(`producto/datos-propios.md`).

## Secretos

En `.env` junto al compose, con `chmod 600`. Plantilla: `.env.example`.

| Variable | Cómo se genera |
|---|---|
| `POSTGRES_PASSWORD` | `openssl rand -hex 32` (solo hexadecimal: va dentro de `DATABASE_URL`) |
| `SECRET_KEY_BASE` | `openssl rand -base64 48` |
| `PHX_HOST` | el nombre con que se entra, sin `https://` |
| `PHX_PORT` | el puerto HTTPS con que se entra; vacío es 443 |
| `MAPO_CONTACTO` | el correo que sale en `/privacidad` |
| `MAPO_ADMINS` | opcional: correos separados por coma de quien administra la instalación; ven y atienden los reportes de datos en `/reportes` (`producto/configuracion.md`). Vacío, nadie |
| `MAPO_AVISOS_CORREO` | opcional: a dónde va el resumen de la revisión diaria de fuentes (`producto/actualizacion.md`); vacío, a `MAPO_CONTACTO` |
| `MAPO_OSRM_DATOS` | carpeta con `mexico-latest.osrm.*` |
| `MAPO_OSRM_PIE_DATOS` | carpeta con `pie.osrm.*` (`scripts/osrm/pie.sh`); solo para `--profile calculo` |

El compose no arranca si falta alguna. `POSTGRES_PASSWORD` solo se
aplica la primera vez que se crea el volumen de la base; cambiarla
después es `ALTER USER mapo PASSWORD '...'` dentro de la base, además
del `.env`.

## Acceso

El nombre principal es `PHX_HOST`: con él se arman los enlaces de los
correos y a él quedan ligadas las passkeys (cambiarlo deja inservibles
las que existan; por los nombres extra no sirven). LiveView solo acepta el WebSocket si el origen es ese nombre o
uno de `PHX_ORIGENES_EXTRA` (opcional, con esquema y puerto, separados
por coma); por cualquier otro, la página carga pero se queda en "sin
conexión" (`/live/websocket` responde 403). Así la tailnet sirve de
puerta trasera si falla Cloudflare:
`PHX_ORIGENES_EXTRA=https://<máquina>.<tailnet>.ts.net:1865` junto con
el `tailscale serve --bg --https=1865 http://127.0.0.1:1865` de abajo.
Cambiar cualquiera de los tres es editar el `.env` y recrear `mapo`
(`up -d`).

### Con dominio: Cloudflare Tunnel

Es como corre hoy. `cloudflared` vive en el mismo host pero en otro
compose, con red del host, y abre una conexión de salida hacia
Cloudflare: no se abre ningún puerto en el router ni en el firewall.
El hostname público y su destino se configuran en el panel de
Cloudflare (Zero Trust, Networks, Tunnels), no en archivos:

| Hostname público | Servicio |
|---|---|
| `mapo.<dominio>` | `http://localhost:1865` |

El token del túnel va en un archivo con `chmod 600` fuera de cualquier
repo, y el compose lo lee con `env_file`. En `.env`:
`PHX_HOST=mapo.<dominio>` y `PHX_PORT=443`.

Cloudflare termina el TLS: ve todo lo que pasa por el túnel, incluidos
los enlaces de acceso y las contraseñas al iniciar sesión. Para lo que
no debe salir de casa sigue Tailscale. Apagar el acceso público es
`docker compose down` en el compose del túnel; Mapo sigue corriendo.

### Límite de intentos del login

Son dos capas, porque cada una ve cosas distintas:

- **En la app (`Mapo.Limite`), la barrera real.** Por correo, exista o no
  la cuenta: 10 intentos de contraseña cada 15 minutos y 5 enlaces por
  hora. Cubre el enlace mágico, que va por el WebSocket, y la entrada por
  la tailnet. Vive en memoria: un reinicio pone los contadores en cero.
- **En Cloudflare, contra barridos desde una IP.** Regla de rate limiting
  en el panel (Security rules, Create rule, Rate limiting rules):
  - Campo URI Path, operador equals, valor `/users/log-in`.
  - Misma característica: IP.
  - Más de 10 peticiones en 10 segundos.
  - Acción Block, duración 10 segundos.

El plan gratis solo da una regla, con ventana y bloqueo de 10 s, y no
deja filtrar por método: también cuenta los `GET` de la página, por eso
el umbral no puede ser más bajo. Limita a unas 30 peticiones por minuto
por IP.

Un tercero que conozca un correo puede agotar sus intentos de contraseña
y dejarlo fuera 15 minutos. Se acepta: es molesto, no da acceso, y con
correo real queda el enlace.

Ni el enlace mágico ni el registro dicen si un correo tiene cuenta: responden
lo mismo, y el correo sale en otro proceso para que la respuesta tarde igual
(`Accounts.deliver_login_instructions_aparte/2`). Registrarse con un correo que
ya tiene cuenta le manda a esa cuenta un enlace para entrar, con el mismo tope
de 5 por hora (sesión 30b).

### Topes de memoria y de tiempo

Mapo comparte la VM de WSL de Pixilate con otros proyectos. El 2026-12-01 una
petición sin tope (en pruebas) la llenó y tumbó todo, producción incluida, así
que cada pieza lleva uno (sesión 30b):

- **Memoria:** la base 4 GB y `mapo` 2 GB (`mem_limit`). `mapo_core` no lleva
  `mem_limit` porque las cargas del CLI corren con `run` sobre el mismo servicio;
  el tope va al proceso del servidor (`MAPO_CORE_MEMORIA_GB`, 6 GB de memoria
  virtual): una petición que se pasa recibe `MemoryError` y el servidor sigue.
  OSRM ocupa sus 5 GB fijos y no lleva.
- **Tiempo:** el servidor de `mapo_core` corta cada consulta a los 150 s (lo más
  que `mapo` espera, `vrp_zona`) y responde 504. La distancia entre capas de
  `mapo` corta a los 120 s. Postgres revisa cada 10 s si el cliente sigue ahí
  (`client_connection_check_interval`, en `docker-compose.yml`): una consulta
  que nadie va a leer ya no sigue hasta terminar.
- **Consultas pesadas por cuenta** (`Mapo.Limite.pesada/4`): 60 por hora por
  tipo en metas, logística, zona de reparto, Voronoi y el patrón del buscador;
  300 en las zonas candidatas, que se vuelven a pedir al mover un criterio.

### Sin dominio: Tailscale

`tailscale serve --bg 1865` publica `https://<máquina>.<tailnet>.ts.net`
a la tailnet, con certificado, y `PHX_HOST` es ese nombre. Si la
máquina ya publica otro servicio en el 443, ese comando lo
reemplazaría: Mapo va entonces en su propio puerto
(`tailscale serve --bg --https=1865 http://127.0.0.1:1865`) con
`PHX_PORT=1865`. Con `PHX_HOST` en el dominio, este camino sirve solo
si su nombre está en `PHX_ORIGENES_EXTRA` (ver arriba).

### Comprobar

Phoenix en prod redirige a HTTPS (`force_ssl`) y confía en
`X-Forwarded-Proto` para saber que la petición ya llegó cifrada; tanto
`cloudflared` como `tailscale serve` lo mandan. Al publicar:

```bash
curl -sI https://<nombre>/   # 200 con strict-transport-security, sin bucle
curl -s -o /dev/null -w "%{http_code}\n" --max-time 5 \
  -H "Connection: Upgrade" -H "Upgrade: websocket" \
  -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
  -H "Origin: https://<nombre>" "https://<nombre>/live/websocket?vsn=2.0.0"   # 101
```

Con el 101 la conexión queda abierta y `curl` sale por el tiempo
límite (código 28): es lo esperado.

## Correo

Sale de `no-reply@mail.mapo.remlam.dev` por AhaSend
(`Swoosh.Adapters.AhaSend`, API v2) cuando el `.env` trae
`MAPO_AHASEND_ACCOUNT_ID` y `MAPO_AHASEND_API_KEY`. La llave tiene el
alcance `messages:send:mail.mapo.remlam.dev`: envía desde ese dominio
y nada más (no administra la cuenta ni envía como Tabularium). El
dominio y sus registros DNS se configuran desde Bakery
(`publicacion/correo.md`). Nadie lee las respuestas a un no-reply.

Para comprobarlo después de desplegar, pide un enlace de acceso con tu
correo y revisa en el original del mensaje que SPF, DKIM y DMARC digan
`pass`.

Sin esas dos variables, el mailer es `Swoosh.Adapters.Logger`: cada
correo (enlace de acceso, invitación) se escribe completo en el log, y
quien administra lo reenvía a mano:

```bash
docker compose -p mapo-prod logs mapo | grep -A20 "Instrucciones"
```

Para crear una cuenta a mano y mandarle su enlace desde la terminal,
el proceso tiene que escribir en la salida del nodo y no en la de
`rpc` (si no, el correo aparece en la consola del `rpc` y no en el log):

```bash
docker compose -p mapo-prod exec mapo bin/mapo rpc '
  {:group_leader, gl} = Process.info(Process.whereis(Mapo.Repo), :group_leader)
  spawn(fn ->
    Process.group_leader(self(), gl)
    {:ok, u} = Mapo.Accounts.register_user(%{email: "alguien@correo.mx"})
    Mapo.Accounts.deliver_login_instructions(u, &MapoWeb.Endpoint.url() <> "/users/log-in/#{&1}")
  end)'
```

Los enlaces de acceso caducan en 15 minutos. El log los contiene
vigentes, así que solo lo lee quien opera el servidor.

## Migraciones

No corren solas al arrancar, para sacar un respaldo antes:

```bash
docker compose -p mapo-prod exec db pg_dump -U mapo -Fc mapo_prod > respaldo.dump
docker compose -f docker-compose.yml -f docker-compose.prod.yml run --rm mapo bin/migrate
```

`run` levanta antes `db` y `mapo_core` por el `depends_on` de `mapo`.

## Primera carga de datos

Las tablas de fuentes (`entidades`, `municipios`, `agebs`, `fuente_*`,
`descargas_checkpoint`) las crea `mapo_core`; las de cuentas, las
migraciones. En vez de volver a descargar todo (SESNSP son 30 millones
de filas), se copian de otra instalación que ya las tenga:

```bash
# en la instalación de origen (dev: usuario postgres, base mapo_dev)
pg_dump -U postgres -d mapo_dev -Fc -t entidades -t municipios -t agebs   -t 'fuente_*' -t descargas_checkpoint > fuentes.dump

# en el servidor, con solo db y osrm arriba (antes que mapo_core cree
# las tablas vacías)
docker compose -p mapo-prod exec -T db pg_restore -U mapo -d mapo_prod   --no-owner --role=mapo --exit-on-error < fuentes.dump
```

Después, `bin/migrate` y el `up -d` normal. Las cuentas de la
instalación de origen no se copian. Comparar `count(*)` de cada tabla
en los dos lados antes de dar la carga por buena.

## Fuentes ambientales en producción

Los crudos viven en `~/srv/mapo-crudos/ambiental/` (`scripts/crudos-ambientales.sh`). Se
montan solo para la carga, en un contenedor aparte que sobrevive al cierre de SSH:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml run -d --name mapo-carga-ambiental   -v "$HOME/srv/mapo-crudos/ambiental:/crudos:ro" mapo_core python -m mapo_core.cli ambiental --crudos /crudos
docker logs -f mapo-carga-ambiental
```

En Pixilate las diez tardan unos 7 minutos (2026-11-19).

Las de caminabilidad (sesión 36, `producto/caminabilidad.md`) piden antes sus archivos
derivados en `ambiental/caminabilidad/`: `nodos_red.csv.gz` (`scripts/caminabilidad/nodos_red.py`)
y `ambiente_manzanas.csv` (`scripts/caminabilidad/ambiente_manzanas.py`). `caminabilidad` va
después de DENUE. Con `--fuente entorno,caminabilidad,ambiente_manzana` tardan unos cinco
minutos. Antes de cargarlas, la imagen nueva ya crea las tablas vacías: el documento "Calle a
pie" dice "sin dato" hasta la carga, sin error.

Las de la sesión 37: `--fuente sombra` pide `caminabilidad/sombra_manzanas.csv`
(`scripts/caminabilidad/edificios.py --paso sombra`, las metrópolis juntas) y
`--fuente viento`, `viento/MEX_wind-speed_10m.tif` (bajado a mano del Global Wind Atlas,
`scripts/crudos-ambientales.tsv`). Los edificios en 3D piden `edificios.pmtiles` (`--paso
teselas`) en la carpeta del plano, junto a `mexico.pmtiles`; sin él, el botón no dibuja nada.
Los árboles en 3D (sesión 52), `arboles.pmtiles` en la misma carpeta
(`scripts/caminabilidad/arboles_relieve.py --paso arboles` y `--paso teselas`); sin él, el 3D
sale sin árboles.

## Respaldos

`scripts/respaldo.sh` saca un `pg_dump -Fc` completo a
`~/srv/mapo-respaldos/` (o a la carpeta que reciba): lo escribe a
`.tmp` y lo renombra al terminar, con permisos solo del dueño (trae
correos y tokens), y guarda los últimos 7. Cada uno pesa unos 1.4 GB
(diciembre de 2026; eran 250 MB antes del transporte y la accesibilidad).
Se programa con el cron del usuario que opera Docker, con una segunda
línea `@reboot` por si la máquina estaba apagada a las 4:00:
`--si-falta` no hace nada si ya hay un respaldo de hoy, y la espera de 10
minutos deja arrancar a Docker.

```
0 4 * * * bash $HOME/srv/mapo/scripts/respaldo.sh >> $HOME/srv/mapo-respaldos/respaldo.log 2>&1
@reboot sleep 600; bash $HOME/srv/mapo/scripts/respaldo.sh --si-falta >> $HOME/srv/mapo-respaldos/respaldo.log 2>&1
```

Es cron y no un timer de systemd con `Persistent=true` porque en el WSL
de Pixilate el usuario no tiene linger (sin sesión abierta no corre un
timer de usuario) y uno de sistema pide sudo; `@reboot` da lo mismo. La
revisión diaria de fuentes va a las 5:00, después de éste
(`producto/actualizacion.md`).

Con `MAPO_RESPALDO_SSH=<host>` en la línea de cron, el script además
manda cada respaldo a otra máquina y compara el sha256 que ésta
responde con el local; si no coinciden, termina con error. Del otro
lado, la llave autorizada lleva `restrict,command="<receptor>"`: el
receptor guarda stdin con un nombre que pone él, con tope de tamaño,
conserva los últimos 7 y responde el sha256. Así, quien tome el
servidor y su llave no obtiene una terminal en la otra máquina ni
puede leer o borrar respaldos anteriores. El `ssh` va con `-T`: sin
terminal no hay nada que pedir, y así el log no lleva el aviso de
"Pseudo-terminal will not be allocated". El receptor de la Pi tiene tope
de 6 GiB por respaldo desde el 2026-12-04, por la ampliación a todo el país (antes 4 GiB
y 2 GiB; las versiones anteriores quedaron en `recibir-respaldo-mapo.antes-6gib` y
`.antes-4gib`). Con los 7 que conserva son hasta 42 GiB, de 88 GB libres en la microSD;
cada respaldo pesaba 1.8 GB con 10 estados.

Restaurar en un contenedor aparte para comprobar un respaldo (probado
el 2026-10-31: mismos conteos en las nueve tablas de fuentes y las
ocho migraciones):

```bash
docker run -d --rm --name restaura --network none   -e POSTGRES_PASSWORD=prueba postgis/postgis:16-3.4-alpine
docker exec restaura createdb -U postgres prueba
docker exec -i restaura pg_restore -U postgres -d prueba --no-owner < respaldo.dump
docker stop restaura
```

Para volver la base real a un respaldo: `docker compose -p mapo-prod
stop mapo mapo_core` y luego `pg_restore --clean --if-exists
--no-owner --role=mapo -d mapo_prod` contra el servicio `db`.

## Mapa base

`mapo` sirve el mapa base desde la carpeta de `MAPO_PLANO_DATOS`
(montada de lectura en `/plano`; sin ella el compose no arranca). En
Pixilate, una vez y luego cuando se quiera refrescar (no es urgente):

```bash
scripts/plano/extraer.sh ~/srv/mapo-plano
```

El script escribe a un `.parcial` y renombra al final, así que se puede
correr con Mapo arriba. Detalle en `docs/fuentes/plano.md`.

## OSRM

Sirve el mapa de México ya preprocesado (algoritmo MLD). Ocupa unos
8 GB en disco y 5.1 GB de RAM al cargar. Con los datos en un disco
ext4 (el de WSL) responde a los 13 segundos de arrancar; desde una
carpeta de Windows montada tardó 3.5 minutos. Mientras tanto,
`mapo_core` cae a línea recta y lo dice en `metodo`. Detalle en [fuentes/osrm.md](fuentes/osrm.md).

`osrm_pie` (a pie, Jalisco) va con perfil `calculo`: no sube con el `up` de siempre.
Para recalcular la accesibilidad (`producto/accesibilidad.md`):

```bash
C="docker compose -p mapo-prod -f docker-compose.yml -f docker-compose.prod.yml"
$C run --rm -v "$HOME/srv/mapo-crudos/clues:/crudos:ro" mapo_core   python -m mapo_core.cli clues /crudos/ESTABLECIMIENTO_SALUD_202610.xlsx
$C --profile calculo up -d osrm_pie
$C run --rm -v "$HOME/srv/mapo-crudos/osm:/osm:ro" mapo_core   python -u -m mapo_core.cli accesibilidad --estado 14 --estaciones /osm/transporte_masivo_mx.csv
$C --profile calculo stop osrm_pie && $C --profile calculo rm -f osrm_pie
```

Así quedó en `~/srv/calcular-accesibilidad.sh` (trabajo `mapo-accesibilidad` de
`job.ps1`), que es solo de Jalisco. Los demás estados, cada uno con su grafo a pie:

```bash
bash scripts/osrm/accesibilidad_estados.sh 01 02 03   # una hora los 30 que no son Jalisco
SERVICIOS=transporte_masivo MODOS=pie bash scripts/osrm/accesibilidad_estados.sh 09 15 19 13 04
```

El archivo de estaciones del país (`producto/accesibilidad.md`, "Transporte masivo") va en
`~/srv/mapo-crudos/osm/transporte_masivo_mx.csv`; el script lo monta solo.

Transporte público (`fuentes/gtfs.md`): los GTFS se bajan desde el contenedor (necesita la
red `default`) a `~/srv/mapo-crudos/transporte/`, donde también queda el OPL de OSM. Las
paradas como servicio de accesibilidad se calculan después, con `osrm_pie` arriba:

```bash
bash scripts/transporte/rutas_osm.sh     # ~/srv/mapo-crudos/transporte/rutas-AAMMDD.opl
$C run --rm -v "$HOME/srv/mapo-crudos/transporte:/crudos" mapo_core python -u -m mapo_core.cli transporte --carpeta /crudos
$C run --rm -v "$HOME/srv/mapo-crudos/transporte:/crudos:ro" mapo_core python -m mapo_core.cli transporte_osm /crudos/rutas-261120.opl
$C run --rm mapo_core python -u -m mapo_core.cli accesibilidad --estado 14 --modos pie --servicios parada_transporte parada_frecuente
```

## Fuentes municipales (sesión 28)

Los archivos van en `~/srv/mapo-crudos/municipales/` (`fuentes/efipem.md`,
`rezago-social.md`, `cngmd.md`); los Censos Económicos se bajan desde el contenedor:

```bash
$C run --rm -v "$HOME/srv/mapo-crudos/municipales:/crudos" mapo_core python -u -m mapo_core.cli censos_economicos --carpeta /crudos/ce2024
$C run --rm -v "$HOME/srv/mapo-crudos/municipales:/crudos:ro" mapo_core python -m mapo_core.cli efipem /crudos/efipem_municipal_csv.zip
$C run --rm -v "$HOME/srv/mapo-crudos/municipales:/crudos:ro" mapo_core python -m mapo_core.cli rezago_social /crudos/GRS_AGEB_urbana_2020.xlsx
$C run --rm -v "$HOME/srv/mapo-crudos/municipales:/crudos:ro" mapo_core python -m mapo_core.cli cngmd /crudos/conjunto_de_datos_ins_plan_ord_jur_cngmd2025_csv.zip
```

## Zona común (sesión 29b)

Las tablas las crea `mapo_core`; la cuenta (`users.zona_operacion`) es migración. El
shapefile de colonias de CONAPO va en `~/srv/mapo-crudos/zonas/` (`fuentes/zonas.md`):

```bash
$C run --rm mapo_core python -m mapo_core.cli metropolis
$C run --rm -v "$HOME/srv/mapo-crudos/zonas:/crudos:ro" mapo_core python -m mapo_core.cli colonias /crudos/imc2020_shp.zip
# los polígonos de SEPOMEX, bajados a mano cada semestre (los 32 estados):
$C run --rm -v "$HOME/srv/mapo-crudos/zonas/sepomex-2026-10:/crudos:ro" mapo_core sh -c 'python -m mapo_core.cli codigos_postales /crudos/*.zip'
```

## Dibujo sin huecos (sesión 29e)

La columna `geom_mapa` la crea `mapo_core` al arrancar. Para llenarla con los estados
que ya estaban cargados (`fuentes/geo-censo.md`):

```bash
$C run --rm mapo_core python -m mapo_core.cli cobertura
```

Sin ella todo sigue funcionando: la lectura cae a `ST_Simplify`.

## Logística (sesión 29i)

Las dos fuentes de costos, una vez (y cuando cambien las tarifas o el mes):

```bash
# en Aerilate o Pixilate, con uv: tarifas del PDF de CAPUFE y casetas del pbf
uv run scripts/casetas/tarifas_pdf.py Tarifas-vigentes-2026.pdf tarifas_capufe.json
uv run scripts/casetas/extraer.py mexico-AAMMDD.osm.pbf casetas_osm.json
# copiar los dos JSON y el TSV de claves al contenedor y cargar
# los tres archivos viven en ~/srv/mapo-crudos/casetas/ (copia de mapo_core/data/casetas/)
docker compose -f docker-compose.yml -f docker-compose.prod.yml run --rm -v $HOME/srv/mapo-crudos/casetas:/crudos:ro mapo_core   python -m mapo_core.cli casetas /crudos/tarifas_capufe_vigentes_2026.json /crudos/tarifas_capufe_2026-08-03.tsv /crudos/casetas_osm_2026-11-20.json --fecha-osm 2026-11-20
docker compose -p mapo-prod exec mapo_core python -m mapo_core.cli combustible
```

Sin ellas, `/logistica` calcula las rutas pero sin costo de casetas ni de combustible.

## Operación

```bash
docker compose -p mapo-prod ps                       # estado y salud
docker compose -p mapo-prod logs -f --tail 100 mapo  # logs
docker compose -p mapo-prod stop mapo                # cortar el acceso
```

No cambies el `umask` en la sesión que toca el clon de producción: `mapo_core` corre
sin privilegios y necesita leer los archivos que se copian a la imagen.

### Despliegue por la rama `verde`

Desde el 2026-12-04 se trabaja en `master`, sin ramas, y producción solo jala la rama
`verde`. La adelanta el job `verde` del CI ([desarrollo.md](desarrollo.md), "Integración
continua") cuando las pruebas de `mapo` y `mapo_core` pasan en ese commit exacto, sin
`--force`. En Pixilate, `cd.sh` de Bakery corre cada 5 minutos con su configuración en
`~/.config/bakery-cd/mapo.conf` (fuera del repo):

1. `git fetch` de `verde`; si no hay commit nuevo, nada.
2. **Freno:** si el cambio toca `mapo/priv/repo/migrations/` o `mapo_core/src/mapo_core/db.py`,
   espera el visto bueno aun en modo automático. El modo por defecto es manual: todo commit
   nuevo espera «Desplegar ya» en el panel de Bakery (o `cd.sh mapo --aprobar` en la VM).
3. **Respaldo** local con `scripts/respaldo.sh` si el cambio trae migraciones.
4. `checkout --detach` del commit, `build`, `bin/migrate` y `up -d`.
5. **Salud:** la portada responde 200 en el 1865 y `db`, `mapo` y `mapo_core` están
   `healthy` en menos de 3 minutos.
6. Si el despliegue o la salud fallan, regresa al commit anterior, lo vuelve a levantar y
   no reintenta el commit malo hasta que llegue otro.

La reversa no deshace una migración: el código anterior tiene que convivir con el esquema
nuevo, así que las migraciones agregan y no quitan. Una fuente con tabla nueva se carga
antes de aprobar el commit que la lee (si no, el papel da error hasta la carga). El clon
de producción queda en `HEAD` suelto: ahí no se hace `git pull` ni se edita nada, porque
`cd.sh` no despliega sobre cambios sin commit. Log en `latidos/cd/mapo.log` de Bakery.

Los tags `deploy-AAAAMMDD` de antes siguen sirviendo para regresar a mano a una versión
vieja: `git checkout <tag>` y el mismo `DESPLEGAR` de `mapo.conf`.

## Revisión de seguridad

Hecha el 2026-10-30 antes del primer despliegue
([historial/2026-10-hosteo.md](historial/2026-10-hosteo.md)): sin
hallazgos críticos ni altos. La segunda, el 2026-11-17
([historial/2026-11-seguridad.md](historial/2026-11-seguridad.md)),
cerró lo que quedó abierto en octubre y un SSRF en la lectura de
proyecciones. La tercera, el 2026-12-01
([historial/2026-12-seguridad.md](historial/2026-12-seguridad.md)), puso
topes de memoria, tiempo y consultas por cuenta, y dejó dos arneses de
basura como regresión; lo pendiente está al final de ese documento.
