# OSRM (ruteo por carretera)

No es una fuente de datos, es un servicio que `mapo_core` consulta
para distancias y tiempos reales por carretera. Lo usan el VRP
(`/vrp/calcular`, `/logistica`), las isócronas (capa de `/mapa`) y las
zonas candidatas del buscador.

- Cliente: `mapo_core/src/mapo_core/osrm_client.py`, adaptado de
  `gaiarda/src/gaiarda/ruteo_osrm.py` (async con `httpx`).
- URL: variable `MAPO_OSRM_URL`. Sin ella usa el servidor demo
  público (`https://router.project-osrm.org`).
- Servicios que usa: `table` (matriz de distancias y duraciones, una
  sola llamada para todos los pares) y `route` (geometría real de una
  ruta ya ordenada).
- Nunca truena: si el servicio no responde o algún par no es
  alcanzable, regresa `None` y quien llama cae a línea recta
  (haversine). El resultado siempre trae `metodo` (`carretera_real` /
  `linea_recta_aproximada` en VRP y zonas candidatas, `osrm_real` /
  `circulo_aproximado` en isócronas).
- Límites de `osrm-routed` sin configurar, medidos con v26.7.3: 10,000 celdas
  por llamada a `table` (`TooBig`) y unos 25 KB de URL. La matriz de las zonas
  candidatas y la isócrona (97 coordenadas) caben sin cambiarlos.
- En Docker sobre una laptop de 4 núcleos da unas 90 AGEB por segundo con 10 destinos cada una
  (Zapopan en 3 a 7 s, zona metropolitana en unos 25 s). En producción, con los
  datos en el disco de WSL y no en un montaje de Windows, la zona metropolitana
  tarda 3.3 s.

Las muestras de una isócrona van en escala geométrica: suponen 90 km/h y en
ciudad se llega a una fracción, así que con pasos iguales casi ninguna dirección
alcanzaba la primera muestra en 5 minutos. Una dirección sin nada alcanzable se
pega al origen: la isócrona de un punto dentro de un coto sale con forma de
araña porque de verdad casi no sale de ahí.

## Servidor propio

El demo público sirve para desarrollar, pero tiene límites de uso y no
garantiza disponibilidad: para hostear Mapo hace falta un OSRM propio.
En producción es el servicio `osrm` de `docker-compose.prod.yml`
([despliegue.md](../despliegue.md)), y `MAPO_OSRM_URL` apunta a él en
`mapo_core` y en `mapo` (que con eso cambia la línea de OSRM en
`/privacidad`). Una `MAPO_OSRM_URL` vacía cuenta como no definida.

**Los datos se reusan de Gaiarda.** Gaiarda ya preprocesó el mapa de
México completo (Geofabrik, 2026-08-01) con el algoritmo MLD: 8 GB en
su carpeta `osrm-data/`. Preprocesarlo de nuevo no hace falta, y es lo
caro: `osrm-extract` llega a un pico de ~14.8 GB de RAM, así que
Docker/WSL2 necesita 16 GB asignados (con menos, muere sin avisar a
medio preprocesar). Servirlo es mucho menos: 5.1 GB de RAM medidos.

**La versión de la imagen tiene que ser la misma con que se
prepararon los datos.** El archivo `.osrm.timestamp` (y cualquier
`.osrm.*`) lleva una huella en los bytes 512 a 519: `OSRO` seguido de
la versión (`1a 07 03` = 26.7.3). Por eso la imagen va fija en
`v26.7.3-debian`. Ensayo del 2026-10-30 con esos datos: una ruta dentro
de Guadalajara dio 7.9 km y 9 minutos por carretera.

Para actualizar el mapa: bajar `mexico-latest.osm.pbf` de Geofabrik y
correr con la misma imagen `osrm-extract -p /opt/car.lua`,
`osrm-partition` y `osrm-customize` sobre la carpeta, en una máquina
con 16 GB para Docker.

## Perfil a pie (sesión 26)

La accesibilidad a servicios (`../producto/accesibilidad.md`) necesita minutos a pie, y
el OSRM de producción solo tiene `car.lua`. El demo público tampoco sirve: no hace
rutas a pie y son cientos de miles de rutas por estado.

`scripts/osrm/pie.sh` baja el pbf de México de Geofabrik con fecha fija (la ruta pasó a
`north-america/mexico/mexico-AAMMDD.osm.pbf`; `mexico-latest` redirige al archivo del
día aunque todavía no exista y da 404), recorta una caja con `osmium extract` en un
contenedor de paso (por omisión Jalisco con 0.15° de margen, 86 MB) y prepara
`foot.lua` con la misma imagen 26.7.3. Mide tiempo y pico de memoria de cada paso.

| Paso | Jalisco |
|---|---|
| `osrm-extract` | 34 s, 2.4 GB |
| `osrm-partition` | 21 s, 689 MB |
| `osrm-customize` | 7 s, 528 MB |
| Servir (`osrm-routed`) | 934 MB |

Con datos del 2026-11-20 (el de auto es del 2026-08-01). El perfil camina a 5 km/h:
2.27 km por calle en Guadalajara dieron 27.7 min. Para todo México, al ritmo de
Jalisco (13 % del pbf), `osrm-extract` pediría unos 18 GB: no cabe en los 16 GB del
WSL de Pixilate. Por estado sí.

Para todos los estados, un grafo por estado: `scripts/osrm/accesibilidad_estados.sh`
(`../producto/accesibilidad.md`, "Los 32 estados"). El más grande pidió 548 MiB en
`osrm-extract`.

En producción es el servicio `osrm_pie` de `docker-compose.prod.yml`, con perfil
`calculo`: no corre siempre, solo mientras `cli accesibilidad` calcula
(`../despliegue.md`). `osrm-routed` no mira el perfil de la URL (`/table/v1/foot/` y
`/driving/` dan lo mismo): manda el de los datos.

## Cuotas (sesión 29i)

El perfil `car.lua` de la imagen marca las vías `toll=yes` de OSM con la clase `toll`.
Con eso:

- `exclude=toll` en `route` y `table` da la ruta y la matriz sin cuotas.
- Cada intersección de `route` con `steps=true` trae las clases del camino que sale de
  ella; `OSRMClient.ruta` mide los km de cuota tramo a tramo entre intersecciones (la
  clase cambia dentro de un mismo paso, así que medir por paso daba 0).

El demo público no da clases y rechaza `exclude` ("Exclude flag combination is not
supported"): ahí los km de cuota salen `null`. Probado el 2026-11-26.

`osrm-routed` acepta hasta 10,000 celdas por `table` (`--max-table-size` de 100 puntos):
`matriz_carretera` pide por bloques de filas con `sources` cuando hay más puntos.
