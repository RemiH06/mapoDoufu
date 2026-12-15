# Accesibilidad a servicios

Desde la sesión 49 es la tabla del acetato "Servicios" de `/mapa` ("Ver como tabla"), su
segunda plantilla después de Riesgos (`vista-riesgos.md`); `/accesibilidad` redirige ahí. Desde la sesión 49 el
menú ya no trae "Riesgos" ni "Servicios": se llega por "Añadir capa" en `/mapa`. Lo que sigue sobre la pantalla vale para la tabla. Se elige una zona con el selector común
(municipios, metrópoli, colonia, CP o un dibujo; `zona.md`), cómo se llega (a pie,
en auto o en transporte público, desde la sesión 56) y a partir de cuántos minutos se cuenta como lejos, y se ve, servicio por
servicio, cuánta gente de su grupo vive a más de esos minutos del más cercano. Es lo que
un municipio necesita saber y no puede calcular sin un SIG. Nunca un índice: cada
servicio va por separado, con su grupo de población, su fuente y su método.

## Servicios

| Servicio | Destinos | Grupo | Modos |
|---|---|---|---|
| Centro de salud | CLUES: consulta externa en operación, fija, de Secretaría de Salud, IMSS-Bienestar (`IMB`, `IMO`), servicios estatales o municipales; sin UNEME | Personas (`POBTOT`) | pie, auto, transporte público |
| Clínica del IMSS | CLUES: consulta externa del IMSS ordinario (`IMS`) | Personas afiliadas al IMSS (`PDER_IMSS`) | pie, auto, transporte público |
| Hospital público | CLUES: hospitalización de las instituciones anteriores, IMSS e ISSSTE | Personas | pie, auto, transporte público |
| Preescolar, primaria, secundaria y bachillerato públicos | Catálogo de Centros de Trabajo de la SEP: escuelas y planteles públicos de cada nivel (`../fuentes/sep.md`) | Personas de 3 a 5, 6 a 11, 12 a 14 y 15 a 17 años | pie, auto, transporte público |
| Supermercado | DENUE: "Comercio al por menor en supermercados" | Personas | pie, auto, transporte público |
| Estación de transporte masivo | GTFS de la CDMX y OSM, en 13 sistemas de 6 estados (`transporte_masivo_mx.csv`; ver "Transporte masivo") | Personas | solo a pie |
| Parada de transporte público | GTFS: toda parada con rutas (sesión 27, `transporte.md`) | Personas | solo a pie; solo municipios con GTFS |
| Parada con paso cada 15 minutos o menos | GTFS: alguna ruta pasa 8 veces o más de 7 a 9 de un día hábil | Personas | solo a pie; solo municipios con GTFS |

La clínica del IMSS cuenta solo a sus afiliados porque solo a ellos atiende; el centro de
salud cuenta a todos porque atiende a quien llegue. Sedena, Marina, Pemex, forenses y la
consulta privada no entran (`docs/fuentes/clues.md`).

## Escuelas: del catálogo de la SEP, también en el campo

Hasta la sesión 31 las escuelas salían de DENUE, que trae casi todas las públicas de las
ciudades y casi ninguna del campo, y por eso solo se calculaban desde los AGEB urbanos.
Contra "Principales cifras" de la SEP (ciclo 2025-2026, escuelas públicas de básica,
escolarizada; `scripts/vivienda/sep_cifras.py`):

| Municipio | SEP | DENUE | Catálogo de la SEP, por turno |
|---|---|---|---|
| Guadalajara | 873 | 801 | 857 |
| Zapopan | 779 | 649 | 764 |
| Puerto Vallarta | 246 | 217 | 246 |
| Arandas | 171 | 46 | 171 |
| Bolaños | 80 | 3 | 79 |
| Mezquitic | 218 | 5 | 218 |

Desde la sesión 32 los destinos salen del Catálogo de Centros de Trabajo de la SEP, que
trae las del campo con su punto, y las escuelas se calculan desde todos los lugares,
también las localidades sin AGEB (`../fuentes/sep.md`).

## Cómo se calcula

Una vez por estado, con `cli accesibilidad` (minutos guardados en
`accesibilidad_minutos`, destinos en `accesibilidad_destinos`, una fila por servicio y
modo en `accesibilidad_cargas`). Consultar es leer la base.

- **Lugares:** los mismos de `/riesgos`. Cada AGEB urbano con censo cuenta en
  `ST_PointOnSurface` (cae siempre dentro); donde no hay AGEB, el punto de la localidad
  del ITER (sin las de población cero). Jalisco: 14,948 lugares (4,891 AGEB con censo y 10,057
  localidades).
- **Destinos por lugar:** los 10 más cercanos en línea recta (árbol k-d), y de esos el
  menor tiempo por calle con el `table` de OSRM, en lotes de 25 lugares. Es la misma
  función que las zonas candidatas del buscador (`zonas.minutos_por_calle`), que ahora
  también dice cuál destino fue y reintenta un lote que falla (3 veces).
- **Paradas, también a las frecuentes (sesión 57):** las paradas van tan juntas que las 10 más
  cercanas en línea recta pueden quedar todas del otro lado de una barranca o una autopista.
  En 332 de 16,302 lugares (siete estados) la parada frecuente salía a menos minutos que
  "cualquier parada", hasta 135 minutos menos. Por eso "cualquier parada" se mide a las 10
  más cercanas y a las 10 frecuentes más cercanas. Quedan 22, por 7 segundos
  o menos: redondeo del ruteo. El mismo límite de 10 puede dejar algún
  otro servicio con minutos de más, pero con destinos menos juntos es raro.
- **El tramo al camino:** OSRM mide desde el punto del camino más cercano a la
  coordenada. Ese tramo, de ida y de llegada, se suma a 5 km/h (`acercamiento_kmh` en
  `osrm_client.duraciones_matriz`): una ranchería a 2 km del camino no queda a cero
  minutos de él.
- **Red:** a pie, OSRM con `foot.lua` sobre la caja de cada estado con 0.15° de margen
  (OSM del 2026-11-20); en auto, el OSRM de producción con `car.lua` (OSM del 2026-08-01),
  sin tráfico. Detalle en
  `docs/fuentes/osrm.md`.
- **Sin ruta:** si ninguno de los 10 tiene ruta por calle, el lugar queda en `null`: no
  cuenta ni cerca ni lejos y se dice cuánta gente es. En Jalisco, a pie, son 21 a 42
  localidades según el servicio (Cihuatlán y La Huerta, en la costa: caminos que en OSM
  no se conectan con el resto); en auto, ninguna.
- **Nada a medias:** cada servicio y modo se guarda en su propia transacción; si OSRM no
  responde a un lote ni tras reintentar, el comando para y lo ya calculado antes se
  queda.
- **Destinos del estado vecino (sesión 55):** cuentan también los de otro estado que caen
  en la caja del estado con 0.15° de margen (unos 16 km), la misma del OSRM a pie, así que a
  pie tienen calles. En la orilla el más cercano puede estar del otro lado: una primaria de
  Nayarit para una ranchería de Jalisco, el Metro para Nezahualcóyotl. Cada vecino pasa por
  las mismas reglas con su propio estado (abajo). Solo si el estado tiene destinos propios
  del servicio: uno que el estado no registra (sin GTFS, sin un sistema de transporte masivo
  que entre) sigue sin calcularse, aunque el vecino lo tenga. "En el estado" cuenta solo los
  propios; los de la orilla se guardan con cada estado que los usa y el plano los da una vez.
  Con datos reales, Jalisco suma 889 centros de salud y 6,194 primarias vecinas como
  candidatos (la caja de un estado abarca mucho de los de alrededor; cada lugar se queda con
  sus 10 más cercanos).
- **Destinos mal ubicados:** un destino fuera de su estado se descarta. En el CLUES,
  además, uno a más de 1 km del municipio que declara, salvo que caiga en un municipio
  cuyo nombre lleve la unidad (ver `docs/fuentes/clues.md`). El comando lista los
  descartados.

## Qué manda mapo_core

`GET /accesibilidad/zona?zona=<clave>&modo=pie|auto|tp` (siguen valiendo `cve_ent` y
`cve_mun`). Un lugar es de la zona si su punto (el de dentro del AGEB, o el de la
localidad) cae en ella; hasta 5,000 km². Por servicio: `total` (personas del grupo),
`sin_ruta`, `reservados` (lugares con `*` de INEGI, no se cuentan como cero),
`sin_calcular` y `sin_calcular_lugares` (escuelas fuera de AGEB, o lugares de un estado
que no se ha calculado: `estados_sin_calcular`) y
`dentro`, la gente a m minutos o menos para cada m de 0 a 120. La pantalla resta: mover
el umbral no vuelve a consultar. También el plano (AGEB simplificados a 0.0001° y
localidades como punto, con los minutos a cada servicio; con más de 5,000 km², a
0.0004°) y los destinos dentro de la zona o que quedaron como el más cercano de algún
lugar. Por municipio de la zona va la misma curva
(`municipios`, con `lugares` en 0 donde no se calcula y su `sin_calcular`), y la zona trae
`limites` y la gente de cada municipio. La ZMG entera: 2,455 lugares, 5.6 MB, 7 a 10 s en
Aerilate.

## La tabla en `/mapa`

- "Ver como tabla" en la cinta de Servicios pone el acetato (si no estaba) y abre lista,
  matriz o mapas chicos en el papel de la cinta, que en escritorio se ensancha como la de
  Riesgos. No consulta aparte: lee lo que trajo el acetato, que ya pide todos los servicios
  de la zona; el modo y los minutos son los del acetato, y "Actualizar" vuelve a pedir. Elegir
  un servicio (en la lista, la matriz o un mapa chico) lo pone en el acetato y el plano grande
  lo pinta sin volver a consultar (sesión 50): con la tabla abierta, los minutos de todos los
  servicios llegan una vez al navegador (los mapas chicos) y el plano grande los toma de
  ahí; el servidor guarda solo las cifras de cada servicio, sin geometría, para rehacer la
  escala, y las suelta al cerrar la tabla. Lo mismo con otro servicio en la cinta y el mismo
  modo y minutos. Sin la tabla, al plano va solo el servicio pintado y otro vuelve a pedir.
- Hay una tabla abierta a la vez: abrir la de Riesgos cierra la de Servicios y al revés
  (`MapaLive.Tablas`; comparten eventos e ids).
- Los municipios de la matriz se eligen y se ocultan, en ella o en el plano (`tablas.md`).
- La celda dice qué parte del grupo vive a más de los minutos elegidos, con los mismos
  cortes fijos que Riesgos (0, 5, 20 y 50 %) y cuánta gente es. Las fijas van en el enlace
  (`fijas=`) y se consultan al abrirlo; con otro modo se sueltan.
- **Cifra parcial:** si lo calculado es menos de la mitad del grupo, la celda dice "parcial" y
  va rayada. En Mezquitic, "0 % lejos de la primaria" eran 337 de 3,909 niñas y niños, porque
  las localidades no se calculan. Un municipio sin nada calculado dice "sin calc.".
- El detalle: "733,854 personas, el 49.7 % de 1,476,462 con ruta, viven a más de 15
  minutos a pie" (Zapopan, centro de salud). El porcentaje es sobre la gente con ruta.
- El plano pinta un servicio a la vez, con la escala del acetato (por omisión, cuatro clases
  relativas al umbral: hasta la mitad, hasta el umbral, hasta el doble y más).
- Enlace: los del acetato (`zona`, `servicio`, `modo`, `umbral`) más `stabla` (`1`, `lista`,
  `matriz` o `mapas`), `fijas` y `ocultos` (`tablas.md`). `/accesibilidad` redirige traduciendo los suyos, también
  `ent` y `mun` de antes de la 29b; un modo o umbral raro cae al valor inicial (a pie, 15) y
  un servicio que no va en ese modo se deja al acetato (el primero). Las fijas de un enlace
  cuentan contra 60 consultas por hora por cuenta.
- "Descargar" con la tabla abierta saca lo que bajaba `/accesibilidad` (sesión 50): las AGEB
  y localidades con `tipo`, `clave`, `poblacion` y `minutos_<servicio>` de cada servicio
  calculado, en vez de la tabla del acetato con claves cortas, más los destinos de todos los
  servicios (`descargas.md`).
- "Cómo citar" en cada servicio: la fuente de los destinos (CLUES, DENUE u OSM), el
  censo y OSM como red, con la fecha del cálculo (`citar.md`).

## Cifras de Jalisco (2026-11-22)

Zapopan, 15 minutos, parte de la gente con ruta que vive a más:

| Servicio | A pie | En auto |
|---|---|---|
| Centro de salud | 49.7 % | 0.7 % |
| Clínica del IMSS (afiliados) | 92.5 % | 6.9 % |
| Hospital público | 92.4 % | 13.6 % |
| Primaria pública (6 a 11 años, en AGEB) | 15.6 % | 0.3 % |
| Bachillerato público (15 a 17, en AGEB) | 70.0 % | 0.4 % |
| Supermercado | 60.5 % | 0.6 % |
| Estación de transporte masivo | 78.3 % | no aplica |

Mezquitic, 30 minutos a pie: centro de salud 51.8 %, hospital público 100 %. Dev y
producción dan a pie las mismas cifras, al dígito.

Revisión con datos reales: ningún tiempo a pie es menor que la línea recta al más
cercano a 5 km/h (cinco casos quedan por debajo menos de 0.5 %, por el redondeo de los
minutos y la proyección plana del árbol); el rodeo mediano por calle es 1.33 a 1.40
veces la línea recta según el servicio.

## Los 32 estados (2026-12-04)

`scripts/osrm/accesibilidad_estados.sh 01 02 ...` corre en el servidor, un estado a la vez:
arma su OSRM a pie con `pie.sh` (la caja del estado con 0.15° de margen), levanta
`osrm_pie` con esos datos, corre `cli accesibilidad` a pie y en auto, y lo baja. Los 30
estados que faltaban tardaron una hora (de 1 a 6 minutos cada uno); el pico de
`osrm-extract` fue de 548 MiB. Los grafos se quedan en `~/srv/mapo-osrm-pie-estados/`
para recalcular sin rehacerlos: 17 GB, de 121 MB (Aguascalientes) a 1.4 GB (Puebla). `accesibilidad_minutos` pesa 701 MB.

- Lugares sin ruta a pie: a lo más 2.9 % (Quintana Roo, las islas); en auto, 0.3 %.
- Las paradas como servicio se calculan en los 11 estados con paradas de un GTFS.
- La estación de transporte masivo se calcula en los seis estados con un sistema que entra
  (abajo); en los demás la pantalla dice que no se calcula.
- Juárez, 15 minutos a pie: 85.3 % de la gente con ruta vive más lejos de un centro de
  salud (1,289,689 de 1,512,389).

## Transporte masivo

`scripts/vivienda/transporte_masivo_mx.py` arma `mapo_core/data/osm/transporte_masivo_mx.csv`
(en el servidor, `~/srv/mapo-crudos/osm/`) con solo biblioteca estándar. Es un archivo del
país: cada estado toma las estaciones que caen en él, más las del vecino cerca de la orilla si
tiene alguna propia (el Estado de México, las del Metro de la Ciudad de México).
`accesibilidad_estados.sh` lo pasa solo (`SERVICIOS=transporte_masivo MODOS=pie` para
recalcular nada más eso).

Un sistema entra completo y con su conteo cotejado contra uno publicado, o no entra: uno a
medias haría parecer lejos a quien vive junto a una estación que falta. Riel, cable y
autobús con carril confinado y estaciones; no las rutas alimentadoras ni el trolebús.

| Sistema | De dónde | Estaciones |
|---|---|---|
| Metro, Tren Ligero, Cablebús y Suburbano (CDMX) | GTFS de SEMOVI, paradas de las rutas de cada agencia | 195, 18, 19 y 7, como las oficiales |
| Metrobús | GTFS de Metrobús | 380 andenes por sentido; 283 estaciones oficiales |
| El Insurgente | Su GTFS | 7 por sentido |
| Suburbano, ramal al AIFA (abierto el 2026-04-26) | OSM, red "Ferrocarril Felipe Ángeles" | 7 |
| Mexicable | OSM, estaciones de las líneas 1 y 2 (la "Línea 3" de OSM no opera) | 7 y 7 |
| Metrorrey | OSM, paradas de las relaciones de las líneas 1 a 3 | 41 (las líneas 4 y 6 no abren antes de 2027) |
| Ecovía (Monterrey) | OSM, estaciones | 39 (39 o 40 según la fuente) |
| Tuzobús (Pachuca) | OSM, paradas de las relaciones troncales | 32 |
| Tren Ligero de Campeche | OSM, andenes | 14 |
| Mi Tren y Mi Macro (ZMG) | Las filas de `transporte_masivo_zmg.csv` | Las de siempre |

Fuera, revisado el 2026-12-05: Mexibús (OSM trae 97 de unas 160 estaciones, casi nada de
las líneas 3 y 4), RUTA de Puebla (OSM incompleto y con rutas comunes bajo la misma red),
JuárezBús (sin conteo publicado contra qué cotejar), SITT y Acabús (OSM no cuadra y su
operación es irregular), Optibús y ViveBús (OSM casi vacío).

A pie, 15 minutos, gente que vive más lejos de una estación: Ciudad de México 46.8 %
(4,312,325 de 9,209,808), Monterrey 67.5 %, Pachuca 66.5 %, Campeche 85.9 %, Guadalajara
45.4 % (igual que antes). Cada estado tardó de 1 a 6 s. En Campeche 398 localidades quedan
sin ruta: están a más de 140 km en línea recta, como pasa con el supermercado.

## En transporte público (sesión 56)

Tercer modo de la tabla y del acetato ("En transporte público", `modo=tp`), para los
servicios a los que se va en camión o tren: salud, escuelas y supermercado. No para las
paradas ni las estaciones: a ellas se llega a pie.

**Con qué.** R5 de Conveyal (MIT) por r5py (MIT o GPL-3.0; se usa como MIT), en su propio
contenedor con Java (`scripts/r5/`), no en la imagen de mapo_core. Se midió antes en
Pixilate (2026-12-10), con tope de 6 GB al contenedor y 5 GB a Java:

| Estado | Lugares | Feeds | Red | Matriz en transporte | Pico |
|---|---|---|---|---|---|
| Jalisco (todo el estado) | 14,948 | SETRAN | 94 s (5 s desde caché) | 24 min | 4.8 GiB |
| Ciudad de México | 3,031 | SEMOVI, Metrobús, El Insurgente | 36 s | 35 min | 4.5 GiB |

Cabe un estado a la vez. OpenTripPlanner no se midió: arma un viaje a la vez como servidor
que se queda arriba (4 GB de montón solo para servir, según su documentación); aquí lo que
hace falta son matrices de muchos lugares a muchos destinos, una vez por estado, que es para
lo que está hecho R5.

**Cómo se calcula.** `scripts/r5/accesibilidad_tp.sh 09 14 ...` en el servidor, después del
cálculo a pie de cada estado, en tres pasos:

1. `cli accesibilidad-tp preparar`: los lugares de los municipios con paradas de un GTFS
   (como las paradas; fuera de ellos hay camiones que ningún feed publica), los destinos ya
   guardados de cada servicio (con los del estado vecino) y cada feed con paradas en la caja
   del estado con su margen (el de Aguascalientes entra en la de Jalisco). Solo feeds con
   frecuencias de verdad: los de relleno (Toluca, Uruapan, Oaxaca de Juárez, Salina Cruz y
   Cabo San Lucas; `../fuentes/gtfs.md`) no entran, como no entran al plano ni a las
   paradas frecuentes. Con ellos r5 calcularía una espera inventada: en Oaxaca la primaria
   salía "en transporte" en el 38 % de los lugares, contra 2 a 11 % en los demás estados. Un
   municipio cuyo único feed es de relleno queda sin cobertura, y lo dice.
2. r5 en su contenedor: de cada lugar a cada destino, la mediana de las salidas de 7:00 a
   9:00 (la hora pico de las frecuencias), con la espera y los transbordos; a pie a 5 km/h
   sobre el mismo `pie.osm.pbf` del OSRM a pie, hasta 120 minutos. También a pie con el mismo
   r5, y solo se guarda lo que en transporte gana a eso: con transporte, r5 considera también
   caminar todo el camino, y su calle sale cerca de un minuto más rápida que la del OSRM
   (abajo). Sin esa comparación, en Aguascalientes el 95 % de los lugares salía "en
   transporte" hasta para la primaria, por la pura diferencia entre los dos modelos.
3. `cli accesibilidad-tp cargar`: por lugar y servicio, el menor entre lo de r5 y el tiempo
   a pie ya guardado. Ir a pie también es ir en transporte público: el modo nunca sale peor
   que a pie, y donde el transporte no gana queda el mismo tiempo que en el modo a pie; un
   lugar que r5 no alcanza en 120 minutos se queda con su tiempo a pie (que puede pasar de
   120 o no tener ruta).

**Un día común.** r5 calcula en una fecha y los feeds de un estado no comparten ninguna: el
de SEMOVI acaba casi todo el 2025-12-31 (solo sigue el Trolebús 13) y los de Metrobús y El
Insurgente empiezan en mayo y junio de 2026. Cada feed se reduce a su día de referencia
(el miércoles con más viajes, el mismo de las frecuencias, `../fuentes/gtfs.md`) y ese día se
pone en un miércoles común (`transporte_r5.un_dia`). El método lo dice: son los horarios
de ese día de cada feed, no los de hoy.

**Lo que r5 rechaza y Mapo corrige** (en la copia de un día, sin tocar el feed): enteros
escritos `0.0` (`direction_id` y `exact_times` de SEMOVI), una ruta de la agencia `SEMOVI`
que no está en su `agency.txt` (se agrega) y una tabla vacía (`calendar_dates.txt` de
Metrobús). Paradas, viajes y horarios van como vienen.

**Validación.** A pie, r5 a 5 km/h contra el OSRM a pie de producción, mismos lugares y
destinos: mediana de -0.4 a -1.1 minutos y más de 5 minutos de diferencia en 1 a 1.6 % de
los AGEB de la ZMG y de la CDMX (2 a 6 % en todo Jalisco, por las rancherías). Con la
velocidad de r5 por omisión (3.6 km/h) salía 36 % más lento: por eso los 5 km/h.

Lo que cambia, con los cuatro servicios medidos (2026-12-10, salidas de 8 a 9; AGEB de los
siete municipios de la ZMG):

| Servicio | Mediana a pie | En transporte | A más de 30 min a pie | En transporte |
|---|---|---|---|---|
| Centro de salud | 17 | 15 | 20.9 % | 6.8 % |
| Hospital público | 48 | 29 | 74.4 % | 47.3 % |
| Primaria pública | 8 | 7 | 3.4 % | 1.8 % |
| Supermercado | 20 | 15 | 27.4 % | 10.6 % |

En la CDMX el hospital pasa de 26 a 21 minutos de mediana y de 42.5 % a 31.4 % a más de
media hora. Gana menos que en Guadalajara porque el GTFS de SEMOVI no trae los microbuses
concesionados fuera de los corredores: el método lo dice ("solo cuentan las rutas de un
GTFS").

**En producción** (cargado el 2026-12-11, salidas de 7 a 9). Todos los lugares, urbanos y
rurales, de los municipios con paradas, sin pesar por población; hospital público:

| Estado | Lugares | r5 | El transporte gana a pie | Mediana a pie | En transporte | A más de 30 min a pie | En transporte |
|---|---|---|---|---|---|---|---|
| Aguascalientes | 1,240 | 3 min | 64 % | 88 | 54 | 85.2 % | 76.3 % |
| Ciudad de México | 3,031 | 81 min | 51 % | 28 | 22 | 45.5 % | 31.6 % |
| Jalisco | 4,161 | 65 min | 68 % | 81 | 44 | 83.8 % | 66.0 % |
| Estado de México | 2,225 | 35 min | 17 % | 39 | 35 | 64.7 % | 60.0 % |
| Michoacán | 835 | 6 min | 60 % | 126 | 55 | 88.6 % | 70.1 % |
| Oaxaca | 302 | 1 min | 38 % | 107 | 66 | 79.9 % | 68.9 % |
| Querétaro | 1,241 | 4 min | 60 % | 154 | 73 | 94.5 % | 87.3 % |
| Yucatán | 1,643 | 3 min | 51 % | 95 | 66 | 87.1 % | 81.9 % |

El Estado de México gana poco porque ahí los feeds son sobre todo los de la CDMX, que apenas
entran en sus municipios: las combis y los camiones concesionados no están en ningún GTFS.
Su cifra es un techo del tiempo, no lo que tarda la gente. Baja California Sur no tiene el
modo: su único feed es de relleno.

Los lotes son de 100 lugares (`R5_LOTE`) y el contenedor, de 5 GB (`R5_MEMORIA=5g`): con
lotes de 500 Jalisco se quedaba sin memoria.

**Qué se ve.** El mismo acetato y la misma tabla. En un municipio sin GTFS el servicio dice
por qué no se calcula, como las paradas; la gente de esos lugares va en "sin calcular", no
en "sin ruta" (desde esta sesión también en las paradas, que antes la contaban sin ruta).
"Cómo citar" da la fuente de los destinos, cada GTFS como red (con su día de referencia),
el censo y OSM.

## Costo

Jalisco completo (14,948 lugares; 4,891 para escuelas), en producción: los 9 servicios
a pie y los 8 en auto en 102 s, de 2 a 10 s cada uno. Desde Aerilate por túnel, solo a
pie, 2 min 34 s. Cargar el CLUES: 30 s en Pixilate. Preparar el OSRM a pie de
Jalisco: 34 s y 2.4 GB de pico en `osrm-extract`; servirlo, 934 MB. El país entero a pie
pediría unos 18 GB en `osrm-extract` (el pbf de Jalisco con margen es el 13 % del de
México), más de los 16 GB del WSL de Pixilate: por estado sí cabe, nacional no.

## Pendiente

- Los sistemas de transporte masivo que quedaron fuera, cuando OSM o un GTFS los traiga
  completos; las líneas 4 y 6 de Metrorrey cuando abran.
- Transporte: las paradas del GTFS ya entran (sesión 27, `transporte.md`), solo donde
  hay GTFS; las de OSM no, porque OSM no dice si la ruta opera.
