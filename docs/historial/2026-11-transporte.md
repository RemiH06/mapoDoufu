# Transporte público (noviembre 2026, sesión 27)

Rutas, paradas y cada cuánto pasan, de los GTFS abiertos de México y de OSM donde no hay
GTFS. Fuente en `../fuentes/gtfs.md`; producto en `../producto/transporte.md`.

## Qué se hizo

- **Inventario:** Mobility Database y el Hub de Datos de Transporte Público de Codeando
  México; 17 feeds útiles en 9 estados, cada uno con su productor y su licencia tal como
  la declara. Google Maps y Moovit se descartaron: sus términos no dejan guardar ni
  redistribuir sus rutas. Monterrey, Puebla, León, Tijuana y Juárez quedan pendientes
  (decisión de Remi: con lo que hay).
- **Cargador:** `mapo_core/transporte.py` y `cli transporte`; tablas `transporte_feeds`,
  `transporte_rutas` y `transporte_paradas`.
- **OSM:** `scripts/transporte/rutas_osm.sh` (osmium en un contenedor de paso, sobre el
  pbf que ya bajaba el OSRM a pie), `mapo_core/transporte_osm.py` y `cli transporte_osm`.
- **Consulta:** `GET /transporte/zona` y el acetato "Transporte público" en `/mapa`, con
  enlace permanente (`transporte=1`) y "Cómo citar" por productor (`Cita.gtfs/2`, que
  arma una referencia fuera del catálogo cerrado).
- **Accesibilidad:** servicios `parada_transporte` y `parada_frecuente`, solo en los
  municipios con GTFS (`solo_cobertura`), con la cita de cada feed.
- Pruebas: `test_transporte.py` (9), dos más en `test_accesibilidad.py`, tres de LiveView
  y una de `Cita.gtfs`. Capturas: `scripts/capturas/transporte.js`.

## Por qué así

- **Frecuencia por ruta y sentido, no por poste.** El de Jalisco da una parada por ruta
  (14,508 paradas para 403 rutas): sumar pasadas por poste no dice nada. Se cuenta en la
  parada más servida de cada ruta y, en las paradas, cuenta la ruta que más pasa.
- **Un miércoles con servicio completo**, el de más viajes de la vigencia: el primer
  intento (el miércoles más cercano a hoy) dio cero viajes en el de SEMOVI, cuyo servicio
  principal acabó en 2025 aunque el calendario diga 2026.
- **Frecuencia de relleno detectada, no corregida.** Toluca, Uruapan y Oaxaca ponen 24
  pasadas en casi todas sus rutas; Cabo San Lucas lo admite. Se muestra el trazo y se dice
  que su frecuencia no sirve, en vez de pintar "cada 5 minutos" en toda la ciudad.
- **OSM no se mezcla con GTFS** ni entra a la accesibilidad: no dice si una ruta opera.
- **Licencias:** ocho feeds (Jalisco entre ellos) no declaran licencia. Mapo no
  redistribuye los feeds, los muestra y calcula citando a su productor con "sin licencia
  declarada". Es la opción que Remi tenía para decidir; si alguien pide quitar uno, se
  quita de `FEEDS`.

## Bugs reales

- **Circuitos contados dos veces:** al validar contra `headway_secs` del de SEMOVI, rutas
  de RTP salían con 25 pasadas donde el feed decía 15; el viaje toca la misma parada dos
  veces. Ahora cada viaje cuenta una vez por parada (296 de 300 rutas iguales).
- **El encuadre desde la URL:** al abrir `/mapa` con un acetato en la URL, el encuadre del
  estado (animado) llegaba justo antes que el de la capa, y Leaflet ignora un encuadre
  animado mientras otro sigue: el plano se quedaba en el estado. Ya pasaba con todos los
  acetatos; el del estado va sin animación.
- **Rutas de Git Bash:** `--carpeta /app/data/transporte` se volvió
  `C:/Program Files/Git/app/...` dentro del contenedor y los zips quedaron en una carpeta
  rara de su sistema de archivos. Con `MSYS_NO_PATHCONV=1` (anotado en `desarrollo.md`).
- **OPL sin coordenadas:** `osmium cat` a OPL no escribe la ubicación de los nodos de cada
  vía si no se pide `locations_on_ways=true`; sin ella, ninguna ruta tenía trazo.

## Despliegue

Producción en `6c7cf21` el 2026-11-22 (revertir: `deploy-20261122b`; sin migración, las
tablas las crea `mapo_core`; respaldo previo `mapo_prod-20261122-0342.dump`). Los 17 GTFS,
las rutas de OSM del 2026-11-20 y los dos servicios de paradas de Jalisco, cargados el mismo
día con las mismas cifras que en dev (14,003 paradas y 11,848 frecuentes en Jalisco).
Comprobado contra el endpoint de producción en Cuauhtémoc (170 rutas, 136 cada 15 minutos o
menos), Toluca (515, frecuencia de relleno), Monterrey (20 de OSM), Mérida (163) y
Guadalajara (251).

## Sesión 29k: auditoría de la ZMG (2026-11-29)

Remi usaba rutasgdl.com porque el transporte de la ZMG en Mapo parecía incompleto (pedido
del 2026-11-22: auditar contra la lista oficial, sin lista suya). Cifras y método en
`../fuentes/gtfs.md`, "Auditoría de la ZMG contra el padrón de SETRAN".

- [x] **Lista oficial encontrada:** el padrón de rutas concesionadas de SETRAN (PDF,
      septiembre de 2025), una fila por ruta con vehículos y estado.
- [x] **`scripts/transporte/auditoria_zmg.py`:** padrón contra GTFS contra OSM, con
      claves normalizadas y 22 equivalencias a mano con su razón.
- [x] **Resultado:** 203 de 221 claves del padrón están en el GTFS; faltan 18 (374
      vehículos, 6.3 %). OSM no ayuda: 236 de sus 264 relaciones de la ZMG son solo
      paradas importadas de un GTFS viejo del gobierno.
- [x] **En `/mapa`:** la cinta del acetato dice las 18 cuando la zona toca la ZMG
      (`transporte_padron_zmg.csv` y `PADRON_ZMG` en `mapo_core`).

### Lo que salió en el camino

- El sitio de SETRAN no tiene nada en el HTML (Angular); sus páginas salen de una API de
  Wagtail en `/api/rest/v1/pages/`, y de ahí el PDF.
- Primera versión del cruce: la troncal T01 de Mi Macro Aeropuerto caía en la T01 de
  camión del padrón. Lo que no es concesión ya no se empareja por código.
- El "251 rutas" de la cinta es del municipio de Guadalajara; la ZMG entera en el GTFS son
  334 (sin Lagos, Tepatitlán ni Vallarta).

### Pruebas

`pytest` 571 y `mix precommit` 561 en `mapo-pruebas`; capturas de
`scripts/capturas/transporte.js` en los tres tamaños y los dos modos (corrida
`transporte29k`): la línea sale en Guadalajara y no en Vallarta ni en Autlán.
