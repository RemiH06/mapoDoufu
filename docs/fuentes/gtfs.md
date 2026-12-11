# Transporte público: GTFS abiertos y rutas de OSM

No hay una fuente nacional de rutas de transporte público: ni INEGI ni SEDATU las
publican, y cada ciudad publica su GTFS (horarios en el formato de Google) o no. Mapo junta
los GTFS abiertos que encontró y, donde no hay ninguno, las rutas de OpenStreetMap, dichas
como tales: sin horarios ni frecuencias. Lo usan el acetato "Transporte público" de `/mapa`
y dos servicios de `/accesibilidad` (`../producto/transporte.md`).

## Dónde se buscó (2026-11-22)

- **Mobility Database** (MobilityData): catálogo mundial, con CSV en
  https://files.mobilitydatabase.org/feeds_v2.csv. Trae 18 entradas de México, la
  mayoría viejas o inactivas.
- **Hub de Datos de Transporte Público en México** (Codeando México): 21 feeds de 8
  estados, con catálogo DCAT en https://hdtp.codeandomexico.org/datos/catalogo.json
  (licencia, productor, vigencia, SHA-256 y copia alojada de cada uno).
- Monterrey (Regio Ruta), Puebla, León, Tijuana y Juárez no publican GTFS abierto. Según
  ITDP, Monterrey publicó sus datos a través de Google Maps. Ni Google ni Moovit permiten
  guardar o redistribuir sus rutas: no son fuente. Quedan pendientes en `steps.md`.

## Los feeds

`FEEDS` en `mapo_core/transporte.py` es el catálogo curado: clave, productor, URL (la
original primero y la copia del hub después), página de origen y licencia tal como la
declara el feed (`None` si no declara ninguna). Al 2026-11-22:

| Feed | Ciudad | Productor | Licencia | Rutas | Frecuencia |
|---|---|---|---|---|---|
| `jal-setran` | ZMG, Puerto Vallarta, Tepatitlán, Lagos de Moreno, Zapotlanejo | SETRAN, publicado por Ualabee | no declara | 403 | sí (mayo a dic. 2026) |
| `cdmx-semovi` | Ciudad de México: Metro, RTP, Trolebús, Tren Ligero, Cablebús, corredores | SEMOVI | CC BY 4.0 | 292 | sí, de 2025 |
| `cdmx-metrobus` | Metrobús | Metrobús CDMX | ODC-BY 1.0 | 89 | sí |
| `cdmx-insurgente` | Tren El Insurgente | Codeando México (titular Banobras) | ODC-BY 1.0 | 1 | sí |
| `mex-toluca` | Toluca | SEMOV del Estado de México | no declara | 622 | relleno |
| `mex-jilotepec` | Jilotepec | Ayuntamiento de Jilotepec | CC BY 4.0 | 37 | sí |
| `yuc-vayven` | Mérida, Va y Ven | Agencia de Transporte de Yucatán | no declara | 175 | sí |
| `qro-qrobus` | Querétaro, Qrobús | AMEQ | no declara | 117 | sí, vencido el 2026-10-17 |
| `ags-concesionado` | Aguascalientes | Gobierno del Estado | CC BY-SA 4.0 | 48 | sí, vencido el 2025-12-31 |
| `mich-uruapan` | Uruapan | Codeando México | no declara | 70 | relleno |
| `mich-zamora` | Zamora | Ayuntamiento de Zamora | CC BY-SA 4.0 | 43 | sí |
| `mich-zitacuaro` | Zitácuaro | Codeando México | no declara | 148 | sí |
| `oax-oaxaca` | Oaxaca de Juárez | Codeando México | no declara | 110 | relleno |
| `oax-huatulco` | Huatulco | SEMOVI Oaxaca | ODC-BY 1.0 | 3 | sí |
| `oax-puertoescondido` | Puerto Escondido | Codeando México | no declara | 29 | sí |
| `oax-salinacruz` | Salina Cruz | SEMOVI Oaxaca | ODC-BY 1.0 | 22 | relleno |
| `bcs-cabo` | Cabo San Lucas | Codeando México con datos del IMPLAN | ODC-BY 1.0 | 22 | relleno |

Fuera a propósito: los GTFS de 2020 a 2024 del portal de Jalisco y del hub (Macrobús, Tren
Ligero, Mi Macro de Nubenautas, Vallarta de Busmaps), que el de SETRAN reemplaza; y Ecobici
y MiBici (GBFS, bicicletas, no rutas). El de SEMOVI trae Metrobús y El Insurgente viejos:
se excluyen esas agencias (`excluir_agencias`) porque tienen feed propio más nuevo.

El hub renombró el de Oaxaca de Juárez en diciembre de 2026: `mex-oax-oaxaca` dio 404 desde
el 5 y ahora es `mex-oax-oaxaca-transporteconcesionado` (el mismo archivo, misma huella). El
hub publica además `mex-oax-oaxaca-binnibus` (79 rutas, con BinniBus y las mismas empresas
concesionadas): no se agregó porque repetiría rutas.

**Licencias.** Ocho feeds no declaran licencia, entre ellos el de Jalisco. Mapo no
redistribuye ningún feed (no hay descarga del GTFS): muestra las rutas en el plano y
calcula sobre ellas, citando a su productor con la leyenda "sin licencia declarada".
Si un productor pide quitarlo, se quita su clave de `FEEDS` y se recarga.

## Cómo se lee

`python -m mapo_core.cli transporte [--feeds ...] [--carpeta data/transporte]` baja cada
feed, lo lee y lo reemplaza entero en una transacción (si falla, queda el anterior y los
demás siguen). `--archivo` carga un zip local para un solo feed. Tablas
`transporte_feeds`, `transporte_rutas` y `transporte_paradas`.

- **Día de referencia:** el miércoles con más viajes de la vigencia del feed (en los
  últimos tres años y el próximo), y entre empates el más cercano a hoy. Así no cae en
  un feriado (`calendar_dates`) ni en el resto de un feed cuyo servicio principal ya
  terminó: el de SEMOVI dice "hasta 2026-12-31", pero casi todo acaba el 2025-12-31 y
  solo el Trolebús 13 sigue. Si el día es de hace más de medio año, se avisa.
- **Hora pico:** de 7:00 a 9:00 de ese día. Por ruta y sentido se cuenta cuántas veces
  pasa por su parada más servida; la ruta se queda con el sentido más servido. El
  intervalo es 120 minutos entre esas pasadas. "Frecuente" es cada 15 minutos o menos (8
  pasadas).
- **Viajes por frecuencia** (`frequencies.txt`): cada salida de `start_time` a
  `end_time` cada `headway_secs`, con el desfase de cada parada sacado de su plantilla.
  Si `exact_times` no es 1, la ruta queda con `frecuencia_estimada`: el feed da un
  intervalo, no un horario.
- **Paradas sin hora** (permitido entre dos con hora): hora proporcional por orden.
- **Circuitos:** un viaje que toca la misma parada dos veces cuenta una (con las dos,
  rutas de RTP salían el doble de frecuentes que su `headway_secs`).
- **Trazo:** por sentido, la forma (`shapes.txt`) que más viajes usan; sin forma, las
  paradas en orden. Rutas sin viajes ni trazo no se guardan (Qrobús lista 100 así).
- **Paradas:** solo `location_type` 0 dentro de la caja de México; cada una guarda las
  pasadas de la ruta que más pasa (`pasadas_ruta_max`), las de todas y cuántas rutas la
  tocan. Al cargar se les pone municipio con el marco geoestadístico.
- **Frecuencia de relleno:** si 80 % o más de las rutas de un feed (de 10 rutas en
  adelante) tienen la misma cantidad de pasadas, el feed la puso a mano y no dice nada:
  `frecuencia_util` falso, y ni el plano ni la accesibilidad la usan. Pasa en Toluca,
  Uruapan y Oaxaca (24 pasadas, cada 5 minutos, en casi todas), en Salina Cruz y en Cabo
  San Lucas, cuyo autor avisa que le faltan las frecuencias.
- **Archivos de terceros:** tope de 300 MB al bajar, 3 GB descomprimido y proporción de
  compresión sospechosa en archivos grandes; se leen por nombre sin extraer nada a disco
  (no hay rutas dentro del zip que puedan salirse); tope de 25 millones de horarios.
- **Memoria:** los horarios se guardan en arreglos compactos y solo de los viajes del
  día. El de Jalisco (52 MB, 358 MB de `stop_times.txt`) tarda 97 s en Aerilate.

## Validación

- **Contra el propio feed, rutas por frecuencia:** en las 300 rutas de SEMOVI con
  `frequencies.txt`, las pasadas de 7 a 9 de Mapo son las de `headway_secs` en 296 (±1).
  Las 4 que difieren tienen variantes que sirven paradas distintas: el conteo directo
  las suma y Mapo cuenta en cada parada. En Jalisco, las 4 rutas por frecuencia coinciden.
- **Contra el propio feed, rutas por horario:** salidas de 7 a 9 desde la primera parada,
  contadas aparte en `stop_times.txt`, contra Mapo: C01 20 y 20, C105 14 y 14, T14B 24 y
  24, Mi Tren L1 20 y 20, L3 34 y 35 (un tren que sale a las 6:5x pasa por media línea
  dentro de la ventana).
- **Contra lo que se conoce:** Mi Tren L1 cada 6 min, L3 cada 3.4 y L4 cada 2.5; Mi Macro
  Calzada cada 4 a 5 min; Metro de la CDMX cada 3 a 4 min según el feed (estimado).

## Rutas de OpenStreetMap

`scripts/transporte/rutas_osm.sh` (en Pixilate, sobre el pbf de México de Geofabrik que ya
baja `scripts/osrm/pie.sh`) saca las relaciones `route=bus|share_taxi|trolleybus|tram|
light_rail|subway|train|monorail|aerialway|ferry|funicular` con sus vías y les pone
coordenadas (`osmium tags-filter`, `add-locations-to-ways`, OPL con
`locations_on_ways`). 19 s y 27 MB. `python -m mapo_core.cli transporte_osm
rutas-AAMMDD.opl` las carga como el feed `osm` (`mapo_core/transporte_osm.py`): la fecha
del nombre es la del pbf y va a la cita.

Del 2026-11-20: 2,656 relaciones; 2,288 con vías (337 con sus vías fuera del extracto,
rutas que cruzan a Estados Unidos o incompletas). 2,146 de camión, 39 colectivos, 32 de
metro, 25 de trolebús, 16 de tren, 16 de ferri, 8 de tren ligero, 5 de cable y 1
monorriel; 8,429 paradas. Las paradas son los nodos con rol `stop` o `platform` que traen
alguna etiqueta. Autlán de Navarro, por ejemplo, no tiene ninguna ruta en OSM.

## Auditoría de la ZMG contra el padrón de SETRAN (2026-11-29)

¿Le faltan rutas al GTFS de SETRAN en la ZMG? Se cruzó contra la lista oficial y contra OSM
con `scripts/transporte/auditoria_zmg.py` (uv, `pypdf`), que deja `padron_zmg.csv`,
`auditoria.csv`, `solo_gtfs.csv` y `solo_osm.csv`.

- **Lista oficial:** "Padrón de Empresas Concesionarias de Transporte Público en sus
  modalidades de Colectivo y Masivo (actualizadas a septiembre 2025)", PDF de 3 páginas en
  https://setran.jalisco.gob.mx/transporte-publico/padron-de-transporte-publico (el sitio
  arma la página con JavaScript; el PDF sale de su API, `/api/rest/v1/pages/2756/`). Una
  fila por ruta: código, modo, concesionaria, inicio y años de la concesión, vehículos y
  estado. 310 filas; 293 de la ZMG (las demás son de Lagos, Tepatitlán, Vallarta y Ciudad
  Guzmán), 5,890 vehículos. No trae municipio ni trazo.
- **Cómo se empareja:** los códigos no se escriben igual (`T04B-01` y `T04B-1`, `AMC03` y
  `MC-A03`, "Troncal 15 / Complementaria 1/2-3" en la descripción del GTFS). Todo se lleva
  a una clave base (`C111`, `T04B`, `MC-A03`, `T15-C01`) y la variante (V1, Vía 2, nombre de
  colonia) queda aparte: 221 claves en el padrón. Una ruta del GTFS que agrupa varias
  ("Complementaria 81-82") cubre todas. Lo que solo se empareja por nombre o por troncal
  (22 rutas: el padrón agrupa complementarias en su troncal, según su nota 1; la troncal 18
  es A y B en uno y 1 y 2 en el otro) está en `A_MANO`, con su razón.
- **Resultado:** 203 de 221 claves tienen ruta en el GTFS (199 por código). **Faltan 18**,
  con 374 vehículos (6.3 %): C05 (y C05-1), C11, C117, C127A, C137 (Panteón y Tetlán), C24,
  C59, C91, MP-A08, T06-C01, T06-C02, T13D, T14A, T14A-C01, T14A-C05, T15-C04, T16A-C01 y
  T16B-C02. Dos están en "transmisión de derechos" (C127A y C59).
- **Al revés:** 48 de las 334 rutas del GTFS de la ZMG no tienen clave en el padrón. 21 no
  son concesiones (Mi Tren, las rutas de SiTren de SITEUR, la Línea 5 de Mi Macro Aeropuerto
  de 2026 y dos de Zapopan) y no se emparejan por código: la T01 de la Línea 5 no es la T01
  de camión. Las otras 27 operan todo el periodo del feed y el padrón no las lista: la
  familia `LM` (8), C25, C26, C53, C112, C121-B, C122, C134, C98 (eléctrica), T22 (2),
  T13C-C01 Central de Autobuses, tres alimentadoras de Mi Macro Calzada (A08, A10, A14),
  cuatro de Mi Macro Periférico (A09 a A13) y su troncal 04. El padrón es de septiembre de 2025 y el feed de mayo a
  diciembre de 2026: parte puede ser lo nuevo.
- **OSM no llena huecos:** 264 relaciones de transporte en la caja de la ZMG; 236 solo
  traen paradas, sin vías, con `source=https://datos.jalisco.gob.mx` y etiquetas `gtfs:*`:
  se importaron de un GTFS viejo del gobierno. No son evidencia aparte y no tienen trazo
  (por eso el cargador de OSM no las guarda). De las 18 que faltan, solo C11 está en OSM, y
  sin trazo.
- **rutasgdl.com** no se usó: sin datos abiertos ni licencia.
- **Repetida el 2026-12-01** con el feed nuevo de SETRAN (misma vigencia, hasta el
  2026-12-31) y el mismo padrón: mismo resultado, 18 claves y 374 vehículos;
  `padron_zmg.csv` no cambió.

En `/mapa`, la cinta del acetato dice las que faltan cuando la zona toca un municipio de la
ZMG (`../producto/transporte.md`). La tabla va en `mapo_core`
(`transporte_padron_zmg.csv`, `PADRON_ZMG` en `transporte.py`): **al refrescar el feed
`jal-setran` o al salir un padrón nuevo, volver a correr el script y copiar su
`padron_zmg.csv`.**

## Pendiente

- Monterrey, Puebla, León, Tijuana, Juárez: sin GTFS abierto.
- ZMG: las 18 rutas del padrón sin GTFS solo se pueden pedir a SETRAN (por transparencia,
  a la Coordinación General Estratégica de Gestión del Territorio).
- Desde la sesión 31 cada feed se revisa solo cada mañana y se recarga si cambió
  (`../producto/actualizacion.md`); el correo avisa del que vence en 30 días o ya
  venció. Al 2026-12-01: Jalisco publicó otro feed, pero con la misma vigencia (hasta
  el 2026-12-31); Querétaro (2026-10-17) y Aguascalientes (2025-12-31) siguen
  vencidos, sin feed nuevo en su URL original ni en el hub.
- Paradas de OSM en la accesibilidad (hoy solo GTFS: OSM no dice si la ruta opera).

## En transporte público, con r5 (sesión 56)

La accesibilidad en transporte público (`../producto/accesibilidad.md`) le pasa a R5 una copia
de cada feed reducida a su día de referencia y puesta en un miércoles común
(`transporte_r5.un_dia`), porque los feeds de un estado no comparten fecha. En la copia se
corrige lo que R5 rechaza y la lectura de Mapo tolera: enteros escritos `0.0`, rutas de una
agencia que no está en `agency.txt` y tablas vacías. El feed cargado no cambia.

Silla de ruedas (`wheelchair_boarding`, `wheelchair_accessible`), revisado el 2026-12-10: solo
SEMOVI lo da parada por parada; Va y Ven, Zamora, Huatulco y Salina Cruz ponen el mismo valor
en todo el feed. No se carga.

