# Caminabilidad y ambiente por manzana

Estudio de la sesión 35 (2026-12-06), medido en la ZMG con datos reales antes de construir
nada: qué componente de caminabilidad y de ambiente llega a manzana, cuál solo a AGEB y cuál
no llega. La sesión 36 (2026-12-06) llevó a Mapo los tres primeros puntos y la 37, la altura
de edificios, su sombra y el viento (secciones "En Mapo", al final). Regla de siempre: cada componente por separado,
con su método; si algún día hay un "índice", es una referencia con pesos visibles y los
componentes al lado, nunca un número solo.

Los scripts están en `scripts/caminabilidad/` y corren en Pixilate (la carpeta de trabajo fue
`~/srv/mapo-estudios/caminabilidad35`):

```bash
E="uv run --script scripts/caminabilidad/estudio.py --base BASE --ciudades CIUDADES"
$E --paso manzanas; $E --paso ceu; $E --paso raster; $E --paso red; $E --paso mezcla
S="uv run --script scripts/caminabilidad/sombra.py --base BASE"
$S --paso mosaicos; $S --paso overture; $S --paso alturas; $S --paso sombra --zona centro
```

`CIUDADES` es la salida de `scripts/ambiental/ciudades.sh` (AGEB, dosel y temperatura de la
ZMG, `comparacion-ciudades.md`). `red` necesita la red a pie de OSM como `BASE/pie.osm.pbf`
(`scripts/osrm/pie.sh`). La ZMG aquí son los siete municipios de `ciudad.json` (Guadalajara,
Zapopan, Tlaquepaque, Tonalá, Tlajomulco, El Salto e Ixtlahuacán de los Membrillos):
61,499 manzanas del Marco Geoestadístico de la API de INEGI, 1,987 AGEB. Cada paso tarda
segundos; `alturas`, poco más de un minuto; `red`, dos.

## Resumen

| Tema | Fuente | Llega a | Notas |
|---|---|---|---|
| Banqueta, rampa, paso peatonal, árboles, alumbrado, restricción de paso, puestos | Entorno Urbano 2020 (INEGI), por frente | Manzana | Localidades de 2,500 habitantes y más y cabeceras: 83 % de la gente de Jalisco |
| Conectividad (cruces por km², calles sin salida, tamaño de manzana) | OSM, red a pie | AGEB (o círculo alrededor de la manzana) | Los cruces de una avenida de dos cuerpos se juntan |
| Mezcla de usos | DENUE | Manzana (presencia) y AGEB (mezcla) | El punto suele caer en la calle: manzana más cercana a 30 m |
| Densidad | Censo 2020 por manzana | Manzana | Ya cargado en Mapo |
| Calor de superficie | Landsat, 30 m | Manzana, con aviso | 4.6 % de las manzanas no tiene ni un píxel |
| Sombra de árboles | Dosel de Meta y WRI, 10 m | Manzana (franja de 15 m) | Cuadra con lo que vio el censo |
| Altura de edificios | Open Buildings 2.5D Temporal (Google), 4 m | Manzana | Cubre México; subestima los de 12 a 30 m |
| Sombra de edificios | Esa altura más la posición del sol | Manzana (banqueta) | Barato: lo caro es leer las alturas |
| Viento | Global Wind Atlas, 270 m | AGEB | A manzana haría falta CFD: no llega |
| Vistas y ruido | | No medido | Ver abajo |

## Infraestructura peatonal: Entorno Urbano 2020

**Qué es.** El censo 2020 recorrió cada frente de manzana de las localidades amanzanadas de
2,500 habitantes y más y de las cabeceras municipales (levantamiento del 3 al 14 de febrero
de 2020) y anotó si en ese lado hay banqueta, guarnición, rampa para silla de ruedas, paso
peatonal, semáforo peatonal, alumbrado, árboles o palmeras, letrero, puesto semifijo o
ambulante, transporte colectivo, parada, ciclovía, restricción del paso, y el recubrimiento.
Metadatos en la Red Nacional de Metadatos de INEGI, catálogo 941.

**Dónde se baja.** No está en "Datos abiertos": son los microdatos de "Resultados sobre
características del entorno urbano", un zip por estado con abreviatura de tres letras,
`https://www.inegi.org.mx/contenidos/programas/ccpv/2020/microdatos/ceu/Censo2020_CEU_{abr}_csv.zip`
(`jal`, `cdmx`, `mex`, `nl`...; `eum` es el nacional), y el diccionario en
`.../ccpv/2020/doc/Censo2020_CEU_descriptor_bd.xlsx`. La página del censo arma esos enlaces
con JavaScript; la lista sale de la API de descarga masiva de INEGI
(`app/api/descarga/componente/descargamasiva/lista/archivoscompaginacion?...&idBiinegi=3001`).
El zip de Jalisco pesa 7.5 MB.

**Qué trae.** Dos tablas, sin geometría:

- `TR_VIALIDAD_EU_14.csv`: un renglón por frente (487,437 en Jalisco), con `ENT`, `MUN`,
  `LOC`, `AGEB`, `MZA` y `CVEFT` (número de frente). Cada elemento vale 1 (sí), 3 (no), 8 (no
  aplica: el frente es un rasgo, como barda, baldío o arroyo) o 9 (no especificado). La clave
  de manzana de 16 dígitos se arma juntando las cinco primeras.
- `TI_MANZANA_EU_14.csv`: INEGI ya resumido por manzana (95,850 en Jalisco): para cada
  elemento, 1 todas las vialidades, 2 alguna, 3 ninguna, y los conteos de vialidades con y sin.

**Lo medido en la ZMG.** 261,012 frentes, 243,264 de ellos calle, en 50,327 manzanas. 4.65 %
de los frentes de calle viene completo como no especificado (todas sus preguntas a la vez).
Por manzana, la parte de sus frentes de calle con cada elemento:

| Elemento | Mediana | Manzanas con todos sus frentes | Con ninguno |
|---|---|---|---|
| Banqueta | 100 % | 54.5 % | 12.6 % |
| Guarnición | 100 % | 50.8 % | 16.3 % |
| Recubrimiento (pavimento, concreto, empedrado o adoquín) | 100 % | 73.2 % | 11.3 % |
| Árboles o palmeras | 75 % | 35.7 % | 11.4 % |
| Alumbrado público | 50 % | 18.0 % | 12.2 % |
| Rampa para silla de ruedas | 14 % | 20.4 % | 47.4 % |
| Paso peatonal | 0 % | 27.3 % | 50.6 % |
| Transporte colectivo | 0 % | 0.9 % | 65.6 % |
| Semáforo peatonal | 0 % | 0.2 % | 93.2 % |
| Restricción del paso a peatones | 0 % | 2.3 % | 87.0 % |

- **Cotejado contra INEGI:** el resumen propio por frente da lo mismo que `TI_MANZANA` (todas,
  alguna, ninguna) con diferencias de un punto o dos, que salen de quitar del denominador los
  frentes 8 y 9. Banqueta en todas las vialidades: 53.4 % según INEGI, 56.1 % el propio.
- **El alumbrado se lee al revés.** La pregunta es si hay alumbrado "en este lado de la
  manzana": un poste en la acera de enfrente cuenta para la otra manzana. Por eso solo 18 %
  tiene alumbrado en todos sus lados; lo que dice algo es "ninguno" (12 %). Desde la sesión 43
  hay alumbrado de la calle, con los dos lados juntos ("Calles en metros").
- **Empate con las manzanas de Mapo:** 49,811 de las 61,499 manzanas del marco de 2025
  (81.0 %), con 92.3 % de la gente. Las que faltan son posteriores a 2020 o de localidades
  menores sin recorrido. 94 claves del entorno no existen en el marco de 2025.
- **Cobertura del país:** en Jalisco, 6.93 de 8.35 millones de personas (83 %) viven en
  manzanas con entorno urbano. Lo rural no tiene; ahí `null`, no cero.
- **Edad:** febrero de 2020. Es la única fuente nacional por frente; INEGI no la ha repetido.

## Conectividad: red a pie de OSM

`paso red` cuenta, por AGEB, los nodos de la red donde se juntan tres tramos o más (cruces) y
los de un solo tramo (calles sin salida). Dos redes: todo lo que se camina y solo calles (sin
servicio, andadores, senderos, escaleras ni ciclovías). Una avenida de dos cuerpos o una
glorieta dan varios nodos por cruce; se juntan los que quedan a 12 m o menos.

| Por AGEB (1,987) | p10 | Mediana | p90 |
|---|---|---|---|
| Cruces por km², calles, juntos | 59 | 155 | 282 |
| Cruces por km², calles, sin juntar | 66 | 171 | 318 |
| Cruces por km², todo lo que se camina, juntos | 87 | 184 | 309 |
| Calles sin salida (% de los nodos que no son de paso) | 0 | 14 | 33 |
| Perímetro mediano de manzana (m) | 210 | 312 | 490 |

Juntar los nodos baja la mediana 9 %. La medida es por AGEB porque una manzana sola tiene
dos a cuatro cruces; para una manzana, lo justo sería un círculo de 400 m alrededor.

## Mezcla de usos: DENUE

227,535 negocios de DENUE (la descarga masiva vigente de Jalisco) en los siete municipios. Solo la
mitad cae dentro de un polígono de manzana: el punto suele quedar en la banqueta o la calle.
Asignados a la manzana más cercana a 30 m o menos quedan 99.9 %. 57.1 % de las manzanas tiene
al menos un negocio. La mezcla por AGEB es la entropía de los sectores SCIAN (dos dígitos) de
sus negocios, de 0 (un solo sector) a 1: mediana 0.53, p10 0.20, p90 0.68.

## Calor y sombra de árboles

- **Temperatura de superficie** (Landsat, mediana de la temporada seca de 2025, la de
  `comparacion-ciudades.md`): la manzana mediana tiene 5 píxeles de 30 m; 2,853 manzanas
  (4.6 %) no tienen ninguno con el centro dentro. A manzana se puede, con el número de
  píxeles al lado y `null` donde no hay.
- **Dosel** (10 m, árboles de 3 m o más): en la franja de 15 m alrededor de cada manzana
  (banqueta y media calle; cada píxel va a la manzana más cercana). Contra lo que vio el
  censo en esa banqueta, en las 48,007 manzanas con tres frentes de calle o más: Spearman
  0.23, y la franja tiene mediana de 0.2 % de dosel donde el censo no vio árboles en ningún
  lado, 1.9 % donde vio en algunos y 3.4 % donde vio en todos. Van en el mismo sentido pero
  no miden lo mismo: el censo cuenta un árbol o una palmera, el dosel su copa vista desde
  arriba. Los dos sirven, por separado.
- Temperatura contra dosel de la franja: Spearman -0.21.

## Altura de edificios: Open Buildings 2.5D Temporal

Overture solo trae altura en 0.36 % de los edificios fuera de Baja California
(`../fuentes/edificios.md`). **Open Buildings 2.5D Temporal de Google sí cubre México**:
ráster anual de 2016 a 2023 con presencia de edificio, altura sobre el terreno (hasta 100 m)
y conteo fraccional, resolución efectiva de 4 m (se publica a 0.5 m), sacado de Sentinel-2.
Licencia CC BY 4.0 u ODbL, a elegir. Google avisa que validó la altura solo en Norteamérica,
Europa y Japón y que en el sur global puede fallar en edificios altos.

- **Dónde está.** Bucket público `open-buildings-temporal-data` (sin cuenta de Earth Engine).
  Manifiestos por celda S2 y zona UTM en `v1/manifests/` (para la ZMG, `85_EPSG_32613` y
  `87_EPSG_32613` de 2023); mosaicos de 12.5 km en `v1/geotiffs/`, GeoTIFF de tres bandas con
  reducciones internas. La ZMG son 29 mosaicos, 10.5 GB a 0.5 m; `paso alturas` lee solo la
  reducción de 4 m de cada uno por HTTP, sin bajarlos (73 s en total).
- **Por manzana:** mediana de 36.5 % del área con edificio, altura media 4.6 m, p99 12.2 m.
- **Validado** contra los 11,916 edificios de OSM con altura o pisos dentro de la caja
  (vía Overture; 3 m por piso si solo trae pisos). Google ve edificio en la mitad o más de la
  huella de 83.6 % de ellos; en esos 8,572:

  | Altura en OSM | Edificios | Google (mediana) | OSM (mediana) | Error absoluto mediano |
  |---|---|---|---|---|
  | Menos de 6 m | 3,263 | 4.6 m | 4.0 m | 0.9 m |
  | 6 a 12 m | 4,482 | 5.5 m | 6.0 m | 1.4 m |
  | 12 a 30 m | 758 | 8.9 m | 12.0 m | 4.2 m |
  | 30 m o más | 69 | 39.7 m | 40.0 m | 7.9 m |

  En total, error medio -0.8 m y absoluto mediano 1.2 m; Spearman 0.47. Subestima los
  edificios medianos y la media por huella baja por los bordes (píxeles mezclados con calle).
  La altura de OSM tampoco es verdad de campo.
- **Sirve también para los edificios en 3D** que la sesión 34 dejó sin fuente: la altura
  mediana de Google dentro de cada huella de Overture, con la advertencia de la tabla.

## Sombra de edificios sobre la banqueta

`paso sombra` lee las alturas a 2 m en un cuadro de 2 km, calcula la posición del sol con
pvlib y marca en sombra cada píxel que tiene, en dirección del sol, uno más alto que la
línea de la sombra (suelo plano, solo edificios). La banqueta es la franja de 4 m alrededor
de cada manzana. A las 9, 12 y 15 h de los solsticios de 2025:

| Zona (2 km de lado) | Edificio | 21 jun 9 h | 21 jun 12 h | 21 jun 15 h | 21 dic 9 h | 21 dic 12 h | 21 dic 15 h |
|---|---|---|---|---|---|---|---|
| Andares y Puerta de Hierro (torres hasta 100 m) | 23 % | 14.0 % | 0.7 % | 1.7 % | 31.6 % | 8.2 % | 7.5 % |
| Centro de Guadalajara | 53 % | 17.4 % | 1.3 % | 1.3 % | 45.1 % | 20.7 % | 20.6 % |
| Oblatos | 43 % | 10.7 % | 0.1 % | 0.7 % | 32.4 % | 3.6 % | 4.1 % |

(porcentaje de la banqueta en sombra). En junio, a mediodía el sol está a 77° y los edificios
casi no dan sombra; en diciembre a las 9 h, con el sol a 18°, la mitad de las manzanas del
centro tiene más de la mitad de su banqueta a la sombra. Revisado a ojo en las imágenes
(`sombra_{zona}.png`): en diciembre a las 9 h la sombra cae al noroeste y a mediodía al
norte.

- **Costo:** el cálculo tarda menos de medio segundo por hora y cuadro de 4 km²; leer las
  alturas a 2 m por HTTP, unos 25 s por cuadro. Para la ZMG entera se leerían los 29 mosaicos
  con un margen de 300 m (la sombra de una torre de 100 m con el sol a 18°): del orden de
  media hora por ciudad. El país entero no de una vez, sino ciudad por ciudad.
- **Lo que falta para que sea sombra de verdad:** los árboles (el dosel de 1 m de Meta trae
  altura de copa y se podría sumar como obstáculo), el relieve (suelo plano; en la ZMG casi
  no importa, en ciudades de ladera sí) y validar contra una foto o una visita.

## Viento

Global Wind Atlas, velocidad media a 10 m, GeoTIFF de México de 228 MB a 0.0025° (unos
270 m), en `https://gwa.cdn.nazkamapps.com/country_tifs_v4/MEX_wind-speed_10m.tif` (a donde
redirige `globalwindatlas.info/api/gis/country/MEX/wind-speed/10`). Por AGEB de la ZMG:
mediana de 10 píxeles; p10 1.6 m/s, mediana 1.85, p90 2.37. Llega a AGEB. A manzana no: un
píxel cubre varias manzanas y el modelo no ve los edificios; haría falta CFD por zona.

Licencia, leída en sus términos de uso (`globalwindatlas.info/en/about/TermsOfUse`, una
aplicación de JavaScript, abierta con un navegador): **CC BY 4.0**. Piden citar a Davis et al.
(2023), *The Global Wind Atlas: A high-resolution dataset of climatologies and associated
web-based application*, BAMS 104(8), E1507-E1525, doi 10.1175/BAMS-D-21-0075.1, y este texto:

> Data obtained from the Global Wind Atlas version 4.0, a free, web-based application
> developed, owned and operated by the Technical University of Denmark (DTU). The Global Wind
> Atlas version 4.0 is released in partnership with the World Bank Group, utilizing data
> provided by Vortex, using funding provided by the Energy Sector Management Assistance
> Program (ESMAP). For additional information: https://globalwindatlas.info

No se puede dar a entender respaldo ni relación con el DTU, ni usar sus logos, y la
aplicación no admite robots: el GeoTIFF se baja una vez, a mano.

## Lo que no se midió

- **Global Solar Atlas:** su página de descarga es JavaScript y no se confirmó la URL ni la
  licencia. Dentro de una ciudad la radiación de 250 m a 1 km cambia poco; lo que cambia
  calle por calle es la sombra, que ya está arriba.
- **Vistas (cielo visible, cuenca visual):** con las alturas de Google es el mismo cálculo de
  la sombra repetido en 16 a 32 direcciones: segundos por cuadro de 4 km². Se puede por zona o
  bajo pedido; para todo el país no hace falta.
- **Ruido:** México no tiene mapa nacional. Lo posible es un modelo de emisión por tipo de vía
  con los aforos de Datos Viales de la SICT en carreteras, más aeropuertos y vías de tren,
  marcado como estimado; en calles sin aforo, `null`. No se probó.
- **Atropellamientos:** ATUS es municipal; solo algunas ciudades los publican con ubicación.
- **Piso táctil (OSM):** revisado el 2026-12-10. Jalisco trae 134 elementos con
  `tactile_paving` contra unos 10,300 cruces y la CDMX 1,318 contra unos 13,600: con esa
  cobertura un cruce sin etiqueta no dice nada.
- **Ciclovías de OSM:** el censo ya da la ciclovía de cada frente de manzana (arriba); no se
  agregó otra fuente.

## Los componentes no se repiten

Spearman por AGEB (1,926 con todo): el par más parecido es banqueta con árboles (0.59);
banqueta con rampa, 0.55; cruces por km² con perímetro de manzana, -0.58 (lo esperado: las
manzanas chicas dan más cruces). Calor contra cualquier otro, de -0.27 a 0.10. Cada uno dice
algo que los demás no, que es la razón de mostrarlos por separado.

## En Mapo (sesión 36)

Tres tablas (`mapo_core/src/mapo_core/esquema/10_caminabilidad.sql`), un acetato de `/mapa`
y un documento de `/perfil`. Cada indicador va solo; ninguno se junta con otro.

### Cargas

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente entorno
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente caminabilidad      # después de DENUE
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente ambiente_manzana
```

- **`entorno`** (`entorno_urbano.py`): los 32 zips de `entorno/` (`scripts/crudos-ambientales.tsv`)
  a `fuente_entorno_manzana`, una fila por manzana con frentes que son calle. Cada elemento es
  el % de esos frentes que lo tienen, entre los que traen sí o no; si ninguno trae dato,
  `null`. El recubrimiento es pavimento, concreto, empedrado o adoquín. Sin los 32 zips o con
  menos de un millón de manzanas no carga. 1,505,184 manzanas en un minuto. Contra el resumen
  por manzana de INEGI (`TI_MANZANA`), banqueta en todos los frentes y en ninguno: Ciudad de
  México 60.4 y 9.6 % (INEGI 59.8 y 9.6), Jalisco 48.0 y 16.7 (47.4 y 16.7), Oaxaca 8.4 y 64.9
  (8.2 y 64.9). Coinciden a menos de un punto.
- **`caminabilidad`** (`caminabilidad.py`): primero `scripts/caminabilidad/nodos_red.py` lee las
  redes a pie por estado de OSRM (`~/srv/mapo-osrm-pie-estados/NN/pie.osm.pbf` y la de
  Jalisco) con DuckDB y deja en `caminabilidad/nodos_red.csv.gz` los nodos de calle que no son
  de paso (5.3 millones, un minuto). La carga los junta a 12 m (`ST_ClusterDBSCAN` en
  EPSG:6372) y cuenta por AGEB los cruces (tres tramos o más) y las puntas (un tramo), más el
  perímetro mediano de sus manzanas y la mezcla de DENUE: la entropía de los 21 sectores de
  Mapo (`rubros/sectores.csv`) entre ln 21, solo en AGEB con 10 negocios o más. Tres minutos,
  64,808 AGEB. En la ZMG: cruces por km² p10, mediana y p90 de 60, 158 y 284 (estudio: 59, 155
  y 282) y perímetro mediano de 312 m, igual. La mezcla sale más alta que en el estudio (0.57,
  0.76 y 0.84 contra 0.20, 0.53 y 0.68): el estudio usaba los sectores SCIAN, donde el
  comercio al por menor (la mitad de los negocios) es uno solo; Mapo lo parte en abarrotes,
  ropa, hogar, autos y otros. Las dos son entropía; los números no se comparan entre sí.
- **`ambiente_manzana`**: `scripts/caminabilidad/ambiente_manzanas.py` calcula la temperatura
  de superficie (con el número de píxeles) y el dosel de la franja de 15 m y de dentro de cada
  manzana en las siete metrópolis que tienen sus rásteres de `scripts/ambiental/ciudades.sh`:
  Guadalajara, Monterrey, Valle de México, Puebla, León, Mérida y Hermosillo. Lee el dosel por
  ventanas para que el Valle de México quepa en memoria; en la ZMG da lo mismo que el estudio
  (diferencia máxima 0.005). 429,739 manzanas en unos 40 minutos; la carga, tres segundos.
  Fuera de esas metrópolis no hay renglón y la pantalla dice dónde sí hay. La sesión 38 sumó
  seis más (sección "Seis metrópolis más") la 57 nueve y la 59 Campeche: 754,965 manzanas en 23.

| Metrópoli | Manzanas | Sin píxel de temperatura | Temperatura mediana | Dosel de franja mediano |
|---|---|---|---|---|
| Guadalajara | 61,499 | 2,853 | 42.5 °C | 1.9 % |
| Monterrey | 74,839 | 3,309 | 39.3 °C | 3.6 % |
| Valle de México | 188,572 | 21,965 | 40.1 °C | 0.8 % |
| Puebla | 34,342 | 1,257 | 39.6 °C | 0.1 % |
| León | 25,515 | 2,030 | 40.6 °C | 0.7 % |
| Mérida | 24,527 | 1,041 | 41.9 °C | 6.6 % |
| Hermosillo | 20,445 | 1,967 | 43.8 °C | 2.7 % |
| Querétaro | 25,965 | 1,505 | 41.0 °C | 0.0 % |
| Tijuana | 31,300 | 3,396 | 35.2 °C | 0.2 % |
| Juárez | 24,860 | 651 | 37.4 °C | 1.3 % |
| San Luis Potosí | 16,874 | 2,093 | 39.0 °C | 0.0 % |
| Toluca | 22,102 | 990 | 39.4 °C | 0.2 % |
| Aguascalientes | 16,935 | 1,654 | 41.5 °C | 0.2 % |
| La Laguna | 29,347 | 3,020 | 39.1 °C | 0.8 % |
| Mexicali | 19,207 | 332 | 46.3 °C | 2.5 % |
| Saltillo | 20,674 | 3,541 | 38.3 °C | 0.0 % |
| Chihuahua | 25,836 | 1,873 | 40.2 °C | 0.0 % |
| Culiacán | 20,974 | 2,469 | 41.4 °C | 6.0 % |
| Cuernavaca | 22,586 | 3,240 | 40.9 °C | 2.0 % |
| Morelia | 20,050 | 1,675 | 42.3 °C | 0.0 % |
| Villahermosa | 8,183 | 843 | 40.3 °C | 3.3 % |
| Cancún | 14,861 | 3,909 | 38.8 °C | 6.6 % |
| Campeche | 5,472 | 583 | 40.9 °C | 3.0 % |

Casi siempre, la manzana sin píxel es más chica que uno de Landsat (30 m). En Cancún (2,524) y
Culiacán (1,896) además caen en huecos del compuesto: ahí no hubo lectura útil de marzo a mayo
de 2025, y se quedan sin dato.

### API

`GET /caminabilidad?indicador=&zona=`: el GeoJSON de un indicador por manzana (`banqueta`,
`rampa`, `paso_peatonal`, `arboles`, `alumbrado`, `restriccion_peatones`, `recubrimiento`,
`temperatura`, `dosel`) o por AGEB urbana (`cruces` por km², `puntas` en %, `perimetro` en
m, `mezcla` de 0 a 1), con `valor_choropleth` (`null` sin dato), `nivel` y `pobtot`. Por
manzana, una zona de más de 30,000 manzanas regresa 422 con el motivo. El perfil de cualquier
zona trae `calle` (`perfil.py`).

### Acetato "Calle a pie" de `/mapa`

Un indicador a la vez (`MapoWeb.MapaLive.Calle`). Lo de los frentes va en tres clases fijas
(ningún frente, algunos, todos), con cortes en 0.5 y 99.5 y la misma paleta en todo el país;
la temperatura en cuantiles de naranja a rojo, el dosel en cuantiles de amarillo a azul y lo
de AGEB en cuantiles de cividis. La leyenda dice cuántas manzanas o AGEB y, por manzana,
cuánta gente hay en cada clase; lo que no trae dato va aparte con borde punteado. La ficha da
la manzana o la AGEB, el valor con su unidad y la gente. En el enlace, `calle=<indicador>`. La
cita es la de la fuente del indicador: el entorno urbano del censo, Landsat (USGS), el dosel
de Meta y WRI, OpenStreetMap o DENUE, con la fecha de la tabla.

**Qué ciudades están medidas:** "ver cuáles", en el texto de la cinta, abre la lista: las metrópolis
corridas y aparte, por estado, cuántas localidades hay fuera de ellas y, con nombre, las de 15 mil
habitantes o más (son más de 3 mil: nombrarlas todas no se lee)
(`MapoWeb.MapaLive.Medidas`, `GET /caminabilidad/metropolis`). Sale de `fuente_sombra_manzana`, así
que crece sola al cargar más lugares, y no pide cuenta, a diferencia de `/datos`.

**A dónde se acerca el plano** (`assets/js/donde_vive.js`): en una zona de más de unos 25 km, si una
sola mancha urbana junta a dos tercios de la gente y mide menos de la mitad que la zona, se encuadra
esa mancha; si no, la zona entera, como con varias ciudades. Los indicadores por AGEB no traen gente y
ahí cuentan las AGEB. Un estado elegido se ve completo. Lo que queda fuera de la vista sigue en el
plano y en las cifras de la leyenda: basta alejarse.

### Documento "Calle a pie" de `/perfil`

La libreta de levantamiento, con la piel de movilidad (`MapoWeb.PerfilDocumentos.Calle`), en
tres apartados:

- **Lo que vio el censo en cada frente:** para banqueta, rampa, paso peatonal, árboles,
  alumbrado y paso restringido, el % de la gente cuya manzana lo tiene en todos, algunos o
  ningún frente, entre la gente de las manzanas con ese dato; y cuánta gente de la zona vive
  en manzanas que el censo recorrió. Sin recorrido, lo dice.
- **Traza y negocios:** cruces por km², calles sin salida, perímetro mediano de manzana y la
  mezcla mediana, de las AGEB urbanas que toca la zona.
- **Calor y sombra:** la temperatura mediana de las manzanas, con el rango de 8 de cada 10, y
  el dosel mediano de la franja. Fuera de las siete metrópolis, dice cuáles las tienen.

La ficha A4 lleva la gente con banqueta en todos los frentes y los cruces por km². Sus citas
son solo las de lo que salió.

## En Mapo (sesión 37): edificios, sombra y viento

Dos tablas más (`esquema/11_sombra_viento.sql`), ocho indicadores más en el acetato, un
apartado más en el documento y los edificios en 3D.

### Cargas

```bash
uv run --script scripts/caminabilidad/edificios.py --ciudades CIUDADES --salida SALIDA --paso mosaicos
uv run --script scripts/caminabilidad/edificios.py --ciudades CIUDADES --salida SALIDA --paso sombra
uv run --script scripts/caminabilidad/edificios.py --ciudades CIUDADES --salida SALIDA --paso overture
bash scripts/caminabilidad/teselas.sh unir    # con un mosaico por lugar: "Agregar lugares"
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente sombra,viento
```

- **`mosaicos`:** los mosaicos de 2023 de Open Buildings que tocan la caja de cada metrópoli,
  leídos por HTTP en su reducción de 4 m y guardados como altura en decímetros. Unos 2 s por
  mosaico (de 29 en la ZMG a 89 en el Valle de México).
- **`sombra`:** por ventanas de 8.2 km con 400 m de margen (la sombra de una torre de 100 m
  con el sol a 14°), cada manzana con su % de área con edificio, altura media y máxima, y el %
  de su banqueta (el anillo de un píxel, 4 m, alrededor) a la sombra de los edificios el 21 de
  junio y el 21 de diciembre a las 9, 12 y 15 h, hora local (Hermosillo sin horario de
  verano, Mérida en la zona del sureste). Suelo plano, sin árboles. La ZMG, 90 s. Sale
  `SALIDA/CIUDAD/sombra_manzanas.csv`; todas juntas van a
  `caminabilidad/sombra_manzanas.csv` de los crudos y se cargan con `--fuente sombra` a
  `fuente_sombra_manzana` (`sombra.py`).
- **Validada contra el estudio a 2 m** (banqueta de los tres cuadros de 2 km, en %):

  | Cuadro | Jun 9 h | Jun 12 h | Jun 15 h | Dic 9 h | Dic 12 h | Dic 15 h |
  |---|---|---|---|---|---|---|
  | Andares, a 4 m | 12.7 | 0.5 | 1.2 | 29.7 | 5.7 | 7.1 |
  | Andares, estudio | 14.0 | 0.7 | 1.7 | 31.6 | 8.2 | 7.5 |
  | Centro, a 4 m | 17.6 | 0.3 | 0.6 | 44.1 | 16.1 | 19.9 |
  | Centro, estudio | 17.4 | 1.3 | 1.3 | 45.1 | 20.7 | 20.6 |
  | Oblatos, a 4 m | 8.2 | 0.0 | 0.4 | 31.9 | 2.5 | 5.7 |
  | Oblatos, estudio | 10.7 | 0.1 | 0.7 | 32.4 | 3.6 | 4.1 |

  A 4 m sale de 1 a 5 puntos más baja: una sombra más corta que un píxel no se ve. Por eso
  junio a mediodía, con el sol casi encima, da casi cero en todos lados.
- **`overture`:** cada edificio de Overture (edición 2026-11-18.0) en la caja, con la altura
  media de los píxeles de Google con edificio dentro de su huella si cubren al menos la mitad;
  en huellas de menos de un píxel, el del centro. Sin eso, sin altura (se dibuja plano y en
  gris). 11.5 millones de edificios en unos 40 minutos, 64 % con altura (de 61.5 % en Puebla a
  69.4 % en Hermosillo); a los demás Google no los ve en la mitad de su huella, casi siempre
  por chicos. `teselas.sh` junta todas en `edificios.pmtiles` con tippecanoe (zoom 14 a 16,
  en un contenedor de Debian con tope de 3 GB; 539 MB, unos 5 minutos), que va junto a
  `mexico.pmtiles` en la carpeta del plano (`MAPO_PLANO_DATOS`).

  | Metrópoli | Edificios | Con altura |
  |---|---|---|
  | Guadalajara | 1,547,938 | 67.3 % |
  | Monterrey | 1,592,614 | 67.9 % |
  | Valle de México | 5,369,993 | 63.8 % |
  | Puebla | 1,279,534 | 61.5 % |
  | León | 517,608 | 63.0 % |
  | Mérida | 771,455 | 62.5 % |
  | Hermosillo | 409,664 | 69.4 % |
- **`viento`** (`viento.py`): el GeoTIFF del Global Wind Atlas (`viento/` en
  `scripts/crudos-ambientales.tsv`, bajado a mano) leído estado por estado; cada AGEB urbana
  con la media de los píxeles cuyo centro cae dentro o, si ninguno cae, el de su punto
  interior. Pide 50,000 AGEB con dato. Carga 64,590 de 64,808 AGEB en 8 s; en la ZMG da p10,
  mediana y p90 de 1.59, 1.85 y 2.40 m/s (estudio: 1.6, 1.85 y 2.37). Las 218 sin dato son
  de Torreón: el GeoTIFF trae un hueco (sin valor) de unos 20 por 15 km sobre la ciudad, del
  lado de Coahuila; se quedan en "sin dato".

Las siete metrópolis, 429,739 manzanas en unos 10 minutos (sin contar los mosaicos). Medianas
de las manzanas; "sin franja" son las que no tienen ni un píxel de banqueta propio (pegadas a
otra, o tan chicas que el anillo se lo quedan las vecinas):

| Metrópoli | Sin altura | Sin franja | Área con edificio | Altura media | p99 | Sombra jun 9 h | Sombra dic 9 h | Sombra dic 15 h |
|---|---|---|---|---|---|---|---|---|
| Guadalajara | 2,910 | 633 | 45.6 % | 4.6 m | 12.2 m | 6.2 % | 24.7 % | 5.0 % |
| Monterrey | 5,054 | 315 | 48.0 % | 4.7 m | 12.4 m | 2.6 % | 27.1 % | 8.2 % |
| Valle de México | 12,186 | 16,388 | 47.1 % | 5.0 m | 16.2 m | 4.9 % | 23.2 % | 10.2 % |
| Puebla | 808 | 66 | 32.8 % | 4.6 m | 12.4 m | 3.5 % | 15.0 % | 5.8 % |
| León | 1,866 | 1,129 | 43.4 % | 4.4 m | 10.6 m | 4.4 % | 18.8 % | 4.5 % |
| Mérida | 962 | 35 | 30.1 % | 3.6 m | 8.8 m | 0.0 % | 4.9 % | 6.5 % |
| Hermosillo | 1,364 | 0 | 39.6 % | 3.8 m | 8.5 m | 0.0 % | 14.5 % | 3.3 % |

Mérida y Hermosillo, de casas de un piso y calles anchas, casi no tienen sombra de edificios
en la mañana; el Valle de México es el más alto y el que más manzanas pegadas tiene.

### Seis metrópolis más (sesión 38)

El 2026-12-07 se sumaron Querétaro, Tijuana, Juárez, San Luis Potosí, Toluca y
Aguascalientes, con los scripts de entonces (`ciudades.sh`, `ambiente_manzanas.py` y los pasos de
`edificios.py`), en Pixilate y con tope de 3 GB: una hora de rásteres (Landsat, Sentinel y
dosel), dos minutos de calor y dosel por manzana, cinco de sombra y unos 25 de Overture. Las
claves de las 138,036 manzanas casan al 100 % con las de Mapo. Tijuana y Juárez cambian de
horario en verano: la sombra del 21 de junio va a su hora de verano (`mapo_core/husos.py`). Con las
trece, `edificios.pmtiles` pesa 763 MB.

| Metrópoli | Edificios | Con altura | Sin franja | Área con edificio | Altura media | Sombra dic 9 h |
|---|---|---|---|---|---|---|
| Querétaro | 581,568 | 58.2 % | 374 | 39.1 % | 4.6 m | 20.4 % |
| Tijuana | 1,520,873 | 57.3 % | 2,127 | 29.5 % | 4.8 m | 9.2 % |
| Juárez | 789,473 | 67.9 % | 0 | 35.7 % | 3.7 m | 9.1 % |
| San Luis Potosí | 297,199 | 63.3 % | 348 | 49.0 % | 4.5 m | 25.0 % |
| Toluca | 1,210,278 | 57.3 % | 419 | 26.4 % | 4.4 m | 14.7 % |
| Aguascalientes | 493,269 | 65.0 % | 730 | 45.1 % | 4.5 m | 21.9 % |

(medianas por manzana). Tijuana y Juárez tienen poca sombra en diciembre a las 9: están más al
norte, pero su sol de las 9 de invierno ya va más alto que en el centro, por el huso
horario, y sus casas son bajas.

### Nueve metrópolis más (sesión 57)

El 2026-12-12 se sumaron La Laguna, Mexicali, Saltillo, Chihuahua, Culiacán, Cuernavaca,
Morelia, Villahermosa y Cancún con `metropolis.sh` ("Agregar lugares"), en Pixilate y con
tope de 3 GB: de 20 a 50 minutos por ciudad y otros 20 de teselas. Las claves de las 181,718
manzanas son las mismas en calor, sombra y copa. Mexicali va con el horario de verano de
Tijuana, Culiacán con la hora del Pacífico (`America/Mazatlan`) y Cancún con la suya. Con las
22, `edificios.pmtiles` pesa 967 MB (eran 763), `arboles.pmtiles` 436 (331) y
`alumbrado.pmtiles` 118 (93).

| Metrópoli | Edificios | Con altura | Sin franja | Área con edificio | Altura media | Sombra dic 9 h |
|---|---|---|---|---|---|---|
| La Laguna | 755,332 | 65.7 % | 45 | 35.9 % | 3.7 m | 20.0 % |
| Mexicali | 590,939 | 57.0 % | 31 | 29.2 % | 3.3 m | 5.3 % |
| Saltillo | 368,045 | 67.2 % | 26 | 34.2 % | 4.2 m | 16.7 % |
| Chihuahua | 455,484 | 64.0 % | 0 | 34.1 % | 4.0 m | 25.3 % |
| Culiacán | 462,977 | 60.3 % | 8 | 34.4 % | 4.0 m | 5.5 % |
| Cuernavaca | 820,162 | 58.5 % | 775 | 31.6 % | 4.2 m | 16.7 % |
| Morelia | 296,552 | 64.6 % | 17 | 34.2 % | 4.5 m | 16.7 % |
| Villahermosa | 393,230 | 63.8 % | 386 | 44.3 % | 4.5 m | 7.6 % |
| Cancún | 192,388 | 60.9 % | 1,356 | 35.9 % | 3.9 m | 6.8 % |

(medianas por manzana). El viento del Global Wind Atlas tiene un hueco sobre Torreón: 218 AGEB
de La Laguna no traen dato.

### Campeche (sesión 59)

El 2026-12-13, con el mismo `metropolis.sh`: 40 minutos de cálculo y 26 de teselas. 5,472
manzanas y 147,481 edificios, 58.9 % con altura; área con edificio 31.2 %, altura media 3.7 m,
sombra de diciembre a las 9 h 8.8 %; 18,598 líneas de frente, 67.2 % con alumbrado. Con las 23,
`edificios.pmtiles` pesa 973 MB, `arboles.pmtiles` 440 y `alumbrado.pmtiles` 119. No tiene
transporte público: no hay un GTFS abierto de la ciudad.

### Lo que la fuente no vio (sesión 59)

Dos huecos salían como cero en vez de "sin dato", y Campeche los hizo notar:

- **Copa de árboles:** cada mosaico de CHMv2 trae una máscara de lo que no da por bueno, y al
  leerlo esos píxeles quedaban en 0, "sin árboles". En Campeche tapa casi toda la ciudad. Debajo
  de la máscara hay valores que se ven razonables, pero la fuente los descarta y no se usan.
- **Localidades alejadas:** una manzana de la metrópoli puede quedar fuera del ráster de su ciudad.
  Ahí no había ni copa ni, en 8,889 manzanas, mosaico de edificios.

`arboles_relieve.py --paso mascara` deja en blanco la copa, la sombra de árboles y la de todo junto
donde la fuente tapa más de 10 % de la manzana y su banqueta, y los edificios donde no hay
mosaico. En las 23, 5 % de las manzanas se quedan sin dato de copa (cuántas por ciudad, en
"Sombra con árboles y relieve"). Las tablas de las sesiones 37, 38 y 57 son de antes de esto: la
sombra de edificios sube hasta 2 puntos, y 4 en Saltillo, que es la que más localidades
alejadas tiene.

### Las 69 que faltaban (sesión 62)

Con ellas son las 92 metrópolis, 1,203,587 manzanas (`docs/historial/2026-12-metropolis-92.md`, con la
tabla por metrópoli). En Minatitlán y Coatzacoalcos falta la temperatura en 48 y 24 % de las manzanas:
el USGS no la publica ahí ni en días despejados.

### Las localidades fuera de metrópoli (sesión 62c, etapas D y E)

Las 3,136 localidades con AGEB urbanas que no son parte de una metrópoli: 336,138 manzanas, 1,787,805
con las de las metrópolis, el 100 % de la gente que vive en AGEB urbanas. Primero las 311 de 15 mil
habitantes o más, el 2026-12-17 (`docs/historial/2026-12-localidades-311.md`); luego las otras 2,825,
el 2026-12-21 (`docs/historial/2026-12-localidades-2825.md`). Donde una fuente no ve (por ejemplo, la
temperatura de Sombrerete y Progreso, por el hueco del USGS), la manzana dice "sin dato".

### API, acetato y documento

`GET /caminabilidad` acepta además `altura` (m), `sombra_jun_09` a `sombra_dic_15` (% de la
banqueta) por manzana y `viento` (m/s) por AGEB. El perfil trae en `calle` las medianas de
`sombra` (altura y las seis horas) y `viento` (mediana, mínimo y máximo de sus AGEB).

En el acetato los indicadores van agrupados por fuente (frentes del censo; calor, árboles y
edificios; traza, negocios y viento). La sombra va en cortes fijos (10, 25, 50 y 75 %), los
mismos a toda hora, para que junio y diciembre se comparen a simple vista; la altura en
cuantiles de viridis; el viento, con lo de AGEB. Citan a Google Open Buildings y al Global
Wind Atlas (DTU).

**Edificios en 3D:** un botón del mismo acetato, que no depende de la zona ni del indicador
(`assets/js/edificios_3d.js`). Desde el zoom 14 levanta cada edificio con su altura, de
color por las clases de la validación (menos de 6 m, 6 a 12, 12 a 30 y 30 o más, en
morados que ninguna coropleta usa, para distinguirlos del acetato de abajo), con el error
mediano de cada clase en la leyenda, encima de los acetatos y debajo de los nombres. El botón
inclina el plano a 55° y lo acerca al zoom 15. Si el plano está a menos de zoom 14 y a 500 m de
su centro no vive nadie (en los municipios grandes suele ser campo), va a donde vive más gente de
lo que se ve: `GET /caminabilidad/centro` junta las AGEB con edificios medidos en cuadros de unos
2 km y da la más poblada del cuadro con más gente. Con gente en el centro, no se mueve de ahí.
Desde un enlace solo se prende la capa (el encuadre de la zona llega después). Deja girar el plano con el botón derecho. Solo hay mosaicos de los lugares ya calculados ("Agregar lugares"). En el enlace, `edificios=1`. Cita a
Overture (ODbL) y a Google. Desde la sesión 46 llevan la luz del sol, su sombra y el viento
("Sombra y viento en 3D").

El documento "Calle a pie" suma el apartado **Edificios, sombra y viento**: la altura
mediana, una tabla de junio y diciembre a las 9, 12 y 15 h con la mediana de la banqueta a la
sombra, y el viento mediano de sus AGEB con su rango y el crédito que pide el DTU.

## Sombra con árboles y relieve (sesión 41)

La sombra de la sesión 37 es solo de edificios y en suelo plano. Esta suma lo que faltaba, por
separado y todo junto (`scripts/caminabilidad/arboles_relieve.py`):

```bash
A="uv run --script scripts/caminabilidad/arboles_relieve.py --ciudades CIUDADES --salida SALIDA"
$A --paso relieve; $A --paso copa; $A --paso sombra
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente sombra_total
```

- **Árboles:** la altura de copa de Meta y WRI a 1 m, versión 2 (CHMv2, marzo de 2026,
  desde la sesión 44; CC BY 4.0, bucket público `dataforgood-fb-data`, mosaicos de nivel 10
  en EPSG:3857). La versión 1 veía la mitad de la copa de las calles ("Árboles contados: no").
  Los mosaicos de puro mar no existen y se saltan. Sus mosaicos
  de 39 km no tienen reducciones y vienen en tiras del ancho completo: se leen por franjas de
  1 km con el ancho de la ciudad (la ZMG, 150 s). Un píxel de 4 m tiene copa si la mitad o más
  de sus 16 de 1 m mide 3 m o más; su altura, la media de esos. La banqueta bajo una copa
  cuenta como sombra, además de la que el árbol proyecta.
- **Relieve:** Copernicus GLO-30 (30 m) con 10 km de margen. Es un modelo de superficie: en la
  ciudad trae edificios y árboles mezclados, así que se le quitan con una apertura de 5
  píxeles (150 m) y un suavizado antes de usarlo; si no, se contarían dos veces. Los cerros
  lejanos dan sombra a 30 m hasta 10 km; los cercanos, junto con todo lo demás, a 4 m.
  FABDEM ya viene sin edificios, pero su licencia prohíbe el uso comercial.
- **Todo junto:** la superficie es suelo más lo más alto entre edificio y copa, con la misma
  posición del sol y la misma franja de banqueta que la sombra de edificios. No es la suma de
  las tres: donde se encima la sombra de un árbol y la de un edificio, cuenta una vez.
- **Comprobado:** la sombra de edificios que sale de aquí es idéntica (diferencia 0 en las
  61,499 manzanas) a la cargada en la sesión 37.

ZMG, % de la banqueta a la sombra (mediana de las manzanas, y en paréntesis el decil más alto):

| | Jun 9 h | Jun 12 h | Jun 15 h | Dic 9 h | Dic 12 h | Dic 15 h |
|---|---|---|---|---|---|---|
| Edificios | 6.2 (22.7) | 0.0 (0.0) | 0.0 (0.0) | 24.7 (51.6) | 1.5 (12.5) | 5.0 (22.6) |
| Árboles | 9.2 (34.1) | 5.3 (23.3) | 5.5 (24.5) | 14.6 (46.2) | 7.3 (30.0) | 9.0 (33.8) |
| Relieve | 0 (0) | 0 (0) | 0 (0) | 0 (0) | 0 (0) | 0 (0) |
| Todo junto | 18.3 (43.8) | 5.3 (23.4) | 5.6 (25.0) | 40.5 (70.4) | 11.3 (35.7) | 17.9 (44.1) |

La banqueta bajo copa: mediana 5.3 %, decil más alto 23.3 % (con la versión 1 eran 1.4 % y
13.2 %; los árboles a las 9 h de diciembre, 6.1 contra 14.6 de ahora). A mediodía de junio, con el sol
casi encima, la única sombra es la de las copas. En la ZMG el relieve casi no cuenta (el
máximo, una manzana a la sombra del cerro a las 9 h de diciembre).

En `/mapa`, el acetato "Calle a pie" tiene una sola opción "Sombra en la banqueta" en "Qué"
(desde la sesión 47; antes eran las seis horas); al elegirla aparece "Sombra de" (todo junto,
solo edificios, solo árboles, solo relieve). Desde la sesión 48 no hay selector de hora: con la
sombra puesta salen la temporada y la barra del día (las del 3D), que sin 3D solo se detienen en
9, 12 y 15 h y sin "Recorrer el día"; de entrada, diciembre a las 9 h (con el 3D prendido, la
temporada de la barra). Suma "Banqueta bajo copa de árboles".
Desde la sesión 44 la copa va en cinco clases con nombre y cortes fijos, iguales en todas las
ciudades: sin copa, menos de 10 m de cada 100 de banqueta, de 10 a 25, de 25 a 50 y más de la
mitad (antes eran cuantiles sin unidad).
Los enlaces viejos con `calle=sombra_dic_09` siguen siendo de edificios solos; los nuevos
llevan `calle=sombra_total_dic_09`. Tabla `fuente_sombra_total_manzana`
(`esquema/13_sombra_total.sql`), fuente `sombra_total` en `/datos`.

Las 23, con la versión 2 de la copa (754,965 manzanas) y ya sin los huecos ("Lo que la fuente no
vio"). Banqueta bajo copa en promedio y con alguna copa; sombra a las 9 h de diciembre, mediana de
las manzanas; relieve, % de las manzanas con algo de banqueta a la sombra de un cerro a esa hora.
"Sin dato" es sin dato de copa o sin banqueta propia:

| Metrópoli | Manzanas | Sin dato | Bajo copa (media) | Con copa | Edificios | Árboles | Todo junto | Relieve |
|---|---|---|---|---|---|---|---|---|
| Cancún | 14,861 | 1,758 | 22.1 % | 86.5 % | 6.8 | 37.5 | 48.3 | 0.0 % |
| Culiacán | 20,974 | 1,781 | 17.2 % | 87.9 % | 6.1 | 26.6 | 35.7 | 0.0 % |
| Campeche | 5,472 | 4,152 | 16.1 % | 91.4 % | 8.8 | 26.0 | 30.1 | 0.1 % |
| Mérida | 24,527 | 836 | 14.6 % | 86.6 % | 4.9 | 20.3 | 29.0 | 0.0 % |
| Monterrey | 74,839 | 2,391 | 12.5 % | 82.4 % | 27.4 | 22.0 | 49.5 | 1.1 % |
| Cuernavaca | 22,586 | 1,199 | 12.5 % | 73.6 % | 16.7 | 18.2 | 39.2 | 1.1 % |
| Villahermosa | 8,183 | 599 | 11.0 % | 75.2 % | 7.7 | 14.9 | 27.2 | 0.0 % |
| Valle de México | 188,572 | 19,014 | 10.2 % | 69.5 % | 23.2 | 10.1 | 38.2 | 1.3 % |
| Guadalajara | 61,499 | 792 | 9.1 % | 72.5 % | 25.0 | 14.7 | 40.5 | 0.3 % |
| La Laguna | 29,347 | 2,026 | 8.5 % | 78.1 % | 20.6 | 16.9 | 40.0 | 1.2 % |
| Hermosillo | 20,445 | 1,433 | 7.2 % | 78.3 % | 14.9 | 15.5 | 33.8 | 0.5 % |
| León | 25,515 | 1,677 | 7.1 % | 68.2 % | 19.0 | 9.2 | 34.0 | 0.2 % |
| Mexicali | 19,207 | 188 | 6.1 % | 78.2 % | 5.3 | 12.4 | 20.7 | 0.0 % |
| Puebla | 34,342 | 142 | 5.2 % | 56.5 % | 15.0 | 4.2 | 24.2 | 0.0 % |
| Aguascalientes | 16,935 | 1,249 | 5.1 % | 57.2 % | 22.4 | 5.6 | 34.8 | 0.2 % |
| Morelia | 20,050 | 866 | 5.1 % | 55.0 % | 16.7 | 5.1 | 28.0 | 1.0 % |
| Juárez | 24,860 | 231 | 5.1 % | 68.8 % | 9.2 | 6.7 | 18.8 | 0.1 % |
| Toluca | 22,102 | 579 | 4.8 % | 59.0 % | 14.7 | 4.2 | 23.6 | 1.1 % |
| San Luis Potosí | 16,874 | 1,379 | 4.8 % | 53.6 % | 26.5 | 5.1 | 36.7 | 0.5 % |
| Querétaro | 25,965 | 641 | 4.3 % | 51.9 % | 20.5 | 3.9 | 30.0 | 0.4 % |
| Tijuana | 31,300 | 2,398 | 3.8 % | 56.2 % | 9.2 | 4.8 | 18.2 | 1.2 % |
| Saltillo | 20,674 | 3,301 | 3.3 % | 47.2 % | 20.8 | 2.8 | 30.5 | 0.8 % |
| Chihuahua | 25,836 | 1,607 | 2.7 % | 51.5 % | 27.0 | 5.9 | 36.0 | 1.9 % |

Campeche solo cuenta una de cada cuatro de sus manzanas, donde vive el 7 % de su gente y casi todas
fuera del centro: su promedio no es el de la ciudad.

Con la versión 2 de la copa (sesión 44) ya no hay medianas de 0 en árboles: en todas, la mitad
o más de las manzanas tiene alguna copa sobre su banqueta, salvo Saltillo (47 %). Con la versión 1, siete de las trece de entonces daban 0 y Tijuana tenía 1.7 % de banqueta bajo copa contra 3.7 %
de ahora. El relieve pesa en pocas manzanas (las de
ladera de Monterrey, Tijuana, Toluca y el Valle de México), pero ahí puede tapar la banqueta
entera a primera hora. Todo junto en la ZMG tardó 15 minutos; el Valle de México, 31.

Falta validarla con una foto o una visita.

## Calles en metros (sesión 43)

El censo dice qué hay en cada lado de la manzana, pero sin largo: un frente de 15 m y uno de
200 m pesan igual, y por manzana todo cae en tres clases (ningún frente, algunos, todos). El
Marco Geoestadístico 2020 de INEGI trae la línea de cada frente (capa `fm`, EPSG:6372) con el
mismo número que el censo (`CVEFT`) y el tramo de calle al que da (`CVEVIAL` y `CVESEG` en su
localidad). `scripts/caminabilidad/calles.py --paso frentes` las junta, por estado:

```bash
uv run --script scripts/caminabilidad/calles.py --paso frentes --marco CRUDOS/marco/2020   --entorno CRUDOS/entorno --salida SALIDA
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente frentes
```

(con los `frentes_EE.csv` juntos en `caminabilidad/frentes_manzanas.csv` de los crudos). Por
manzana, los metros de frente que son calle y, por elemento, los metros que lo tienen y los que
traen sí o no (`fuente_frentes_manzana`).

- **Empate:** en Jalisco, los 449,759 frentes de calle del censo tienen su línea; en el país,
  todos salvo 368 de Hidalgo, 333 de Tlaxcala y 99 de Michoacán. Cada estado tarda segundos;
  el país da 1,505,014 manzanas y se carga en 18 s.
- **Los dos lados de una calle:** de los tramos de Jalisco, 60 % tiene sus dos lados en el
  censo, 32 % uno solo (frente a un parque, un baldío o la orilla de la ciudad) y 8 % más de
  dos (glorietas, camellones).
- **Alumbrado de la calle:** un tramo está alumbrado si el censo vio alumbrado en cualquiera
  de sus lados; cada metro de frente cuenta lo de su calle. En la ZMG:

| | De su lado (el censo tal cual) | De la calle |
|---|---|---|
| Metros de frente con alumbrado | 55.9 % | 78.7 % |
| Manzanas con todas sus calles alumbradas | 18.4 % | 45.7 % |
| Manzanas sin ninguna | 12.6 % | 4.6 % |

En `/mapa` va como "Alumbrado en la calle, de cualquier lado", en cuatro clases con nombre
(ninguna de sus calles, menos de la mitad, la mitad o más, todas sus calles) y el % de los
metros. Desde la sesión 45, en el mismo grupo van banqueta, rampa, paso peatonal, árboles y paso
restringido en metros de frente, de su lado (lo que el censo vio en el frente de la manzana, sin
juntar lados), en cuatro clases con nombre (en nada de su frente, en menos de la mitad, en la
mitad o más, en todo su frente) y el % de los metros de frente; en la API,
`banqueta_metros`, `rampa_metros`, `paso_peatonal_metros`, `arboles_metros` y
`restriccion_peatones_metros`. Sin metros con sí o no, la manzana va sin dato, nunca en cero.

### Árboles contados: no

Se intentó contar árboles en la banqueta y la calle de cada cuadra: la cima de cada copa de
la altura de Meta y WRI a 1 m (el punto más alto de su vecindad, de 3 m o más), a 8 m o menos
de un frente y fuera de las manzanas. Validado en la ZMG contra los 324 árboles de OSM en
banqueta y contra el censo, no sirve:

| | Versión 1 (2024) | Versión 2 (CHMv2, marzo de 2026) |
|---|---|---|
| Árboles de OSM con copa a 3 m o menos | 6.8 % | 7.4 % |
| Árboles de OSM con copa a 5 m o menos | 13.9 % | 22.5 % |
| Árboles por 100 m de frente, mediana | 0 | 0.38 |
| Spearman con el % de frentes con árboles del censo | 0.18 | 0.33 |

Donde el censo vio árboles en todos los frentes, la mediana con la versión 2 es de 0.65 árboles
por 100 m: una calle arbolada tiene del orden de diez. Las copas de banqueta se juntan y la
imagen las ve como pocas o ninguna. Separar copas una por una no se puede con esta resolución.

Lo que sí sale de aquí: la versión 2 ve mucha más copa que la 1. En una ventana de 240 m sobre
avenida Chapultepec, 18.2 % de los píxeles con 3 m o más contra 9.4 %; en la colonia Americana,
31 % contra 18 %; en Providencia, 5.8 % contra 1.8 %. La copa sobre la banqueta (superficie, no
conteo) y la sombra de los árboles de la sesión 41 se rehicieron con la versión 2 en la
sesión 44 ("Sombra con árboles y relieve"). Los mosaicos de la versión 2 están en
`dataforgood-fb-data/forests/v2/global/dinov3_global_chm_v2_ml3/chm/`, en nivel 10 (EPSG:3857,
1.19 m, uint8, CC BY 4.0).

## Sombra y viento en 3D (sesiones 46 y 47)

Solo con "Edificios en 3D" prendido (`assets/js/sol.js`, `edificios_3d.js`, `luz_3d.js` y
`hora_3d.js`;
`MapoWeb.MapaLive.Edificios3d`; Three.js r186, MIT, en `assets/vendor/three/`, que se baja solo
al prender el 3D):

- **Hora (sesión 47):** un interruptor de temporada, verano (sol, 21 de junio) o invierno
  (copo de nieve, 21 de diciembre), y una barra del día en pasos de 5 minutos que va de la
  salida a la puesta del sol en el centro del plano; salen en 3D o con la sombra puesta (sin 3D,
  solo en las 9, 12 y 15 h). La salida y la puesta
  salen de las mismas fórmulas del sol (`diaSolar` de `sol.js`: el borde de arriba del sol
  cruza el horizonte, con la refracción), con la zona horaria del lugar; en Guadalajara, de
  6:14 a 19:36 h en verano y de 7:26 a 18:18 h en invierno, como las tablas publicadas. Si al
  cambiar de temporada la hora queda fuera (invierno a las 19 h), se recorta a la puesta. Al
  arrastrar, la luz se mueve en el navegador sin esperar al servidor (`mapo:sol`); el servidor
  se entera al soltar (250 ms), para el enlace y la leyenda. "Recorrer el día" va de la salida
  a la puesta en unos ocho segundos, desde donde está la barra, y deja la última hora en el
  enlace; con movimiento reducido el botón no sale. Por omisión, diciembre a las 9 h (la de
  más sombra). En el enlace, `sol=jun_12` o `sol=jun_1545` (la de omisión no se escribe; los
  enlaces de la 46 siguen sirviendo). Con el sol a menos de 6° la sombra del suelo se
  desvanece: toda la calle queda en sombra y se vería el borde del plano de 3 km.
- **El indicador de sombra solo existe en seis horas** (21 de junio y de diciembre, 9, 12 y
  15 h), que son marcas en la barra de esos dos meses. Si al prender el 3D hay una sombra
  puesta en el acetato, arranca en su hora, y llegar a otra de las seis cambia también esa
  sombra, con su "de qué" (todo junto, solo edificios, árboles o relieve): la cifra que cuenta
  queda debajo de la dibujada. Ese cambio de hora no reencuadra el plano (se queda en el zoom
  del 3D). Entre marcas, el acetato se queda en su hora y la leyenda dice en cuál; cambiar de
  temporada sí le cambia el mes (de junio a las 12 h a diciembre a las 12 h).
- **El sol**, con las fórmulas de la NOAA y su refracción, en el centro del plano. La zona
  horaria sale de dónde cae el punto, en los polígonos de `assets/js/husos.js`, hechos de la misma
  tabla que usan la sombra por manzana y el clima (`mapo_core/husos.py`): la frontera norte con su
  horario de verano (hasta la sesión 62 solo Baja California y Juárez: en Reynosa, Matamoros,
  Nuevo Laredo, Piedras Negras y Acuña, junio salía corrido una hora), Sonora sin él, el Pacífico,
  Quintana Roo y lo demás con la del centro. De las 64,808 AGEB urbanas, 9 caen en el huso del
  vecino, junto al límite. El desfase sale de los datos de zonas del navegador (`Intl`). Contra pvlib, en las trece metrópolis de la sesión 46 y las seis horas (en la 57, Cancún,
  Culiacán y Mexicali a cuatro horas, también en centésimas de grado): la
  elevación difiere menos de 0.01° y el azimut menos de 0.02°, salvo Mérida a mediodía de
  junio (0.09°, con el sol a 87.5°, donde el azimut casi no mueve la sombra). MapLibre ilumina
  las extrusiones con ese sol.
- **Sombra:** una capa propia de MapLibre (`renderingMode: "3d"`) dibuja con Three.js en el
  mismo contexto y con la misma profundidad que las extrusiones. Con los 6,000 edificios más
  altos con altura medida y las 8,000 manchas de copa más altas de los mosaicos cargados
  (sesión 52, "Árboles en 3D"), desde el zoom 15, arma una malla que no se
  ve: tapa el sol (mapa de sombras direccional de 4096 px, 2048 en celular, que cubre 1.5 km
  alrededor del centro) y recibe la sombra de los vecinos, en el suelo y en muros y azoteas.
  Los colores siguen siendo los de MapLibre. Gris oscuro en claro y azul apagado en oscuro,
  donde la negra no se ve. Es ilustrativa: sin relieve, sin los edificios de altura no
  medida y, en zonas muy arboladas, sin las copas más bajas que no caben en el tope; la
  leyenda lo dice.
- **Cuándo se calcula:** la malla se rehace 300 ms después del último movimiento o mosaico
  (no con `idle`: con el viento animado el plano nunca se queda quieto), solo si llegaron
  mosaicos o se cruzó el zoom 15. Cambiar la hora solo mueve el sol. Cada lectura deja su
  medida en el perfil del navegador (`mapo:sombra`); leer las huellas con
  `querySourceFeatures`, de 50 a 130 ms en Pixilate, es lo caro (con los árboles, de 100 a
  330 ms en Pixilate con Chromium sin GPU).
- **Clima de esa hora (sesión 47):** al prender el 3D se pide a `mapo_core`
  (`/perfil_zona/clima_hora`, `ambiente_era5.clima_hora`) la temperatura a 2 m y el viento a 10
  m de ERA5 de la zona para junio y diciembre a cada hora local (48 horas, de `fuente_era5_hora`, por
  municipio o estado; la hora UTC sale de la misma zona horaria, con el verano de la frontera).
  La leyenda dice la de la hora entera más cercana: "27.5 °C a 2 m; viento a 10 m del noreste,
  0.4 m/s; nubes en el 51 % del cielo", promedio de 10 años de ese mes a esa hora, en celdas
  de unos 28 km. Es el régimen del clima, no el de un día: sin pronóstico, sin lluvia
  dibujada. Lo que falta se dice ("Sin clima de ERA5 en esa zona"). Cita ERA5.
- **Nubes (sesiones 54 y 55):** la leyenda dice la nubosidad total de ERA5 de esa hora (la
  fracción del cielo cubierto en promedio). En la 54 aclaraba la sombra en la misma proporción;
  desde la 55 la sombra va completa, porque el efecto casi no se notaba y una media de 10 años
  no dice si ese día habrá sol. En Guadalajara, en junio va de 48 % al mediodía a 72 % a las
  19 h; en diciembre, de 38 a 46 % todo el día.
- **Viento:** el botón "Viento" dentro del 3D prende partículas que cubren todo lo que se ve del
  plano y lo siguen al moverlo, con el rumbo de esa hora (uno para toda la zona), 60 veces más
  rápido. Desde el zoom 15 van entre las casas: al tener un edificio enfrente giran hacia el
  lado libre y luego regresan a su rumbo (hasta 1.5 km del centro; más allá pasan derecho). De
  lejos van por encima de las azoteas y más rápido, para que se muevan lo mismo en la pantalla.
  Dibujo, no física; el viento de cada calle no se conoce. Hasta la sesión 59 eran un cuadro
  de 1 km que se quedaba donde se prendió: la sombra y el viento solo se rehacían al llegar
  mosaicos nuevos; ahora, también si el centro se aleja 375 m. Es el promedio de las dos componentes: si el rumbo cambia de un día a otro se
  cancelan y sale bajo (en Guadalajara, de 0.2 a 1 m/s, contra 1.85 de mediana del Global Wind
  Atlas), y la leyenda lo explica; donde el rumbo es constante (la brisa del mar en Tijuana,
  del oeste a 3 m/s por la tarde) sale fiel. Con movimiento reducido, las partículas se quedan
  quietas. En el enlace, `viento=1`.

### Árboles en 3D (sesión 52)

Con el 3D prendido, las copas de CHMv2 salen como columnas verdes de su altura y, con los
edificios, tapan el sol: la sombra en 3D se acerca a la de "todo junto" (que también cuenta la
copa como columna desde el suelo). Salen de la misma `copa.tif` de 4 m de la sombra
(`scripts/caminabilidad/arboles_relieve.py`):

```bash
A="uv run --script scripts/caminabilidad/arboles_relieve.py --ciudades CIUDADES --salida SALIDA"
$A --paso arboles   # el mosaico, con teselas.sh ("Agregar lugares")
```

- **Solo cerca de la calle:** la copa a 60 m o menos de una manzana. La caja de la ZMG trae
  La Primavera entera: sin el recorte eran 2.5 millones de manchas y 840 MB; con él, 860 mil y
  219 MB, y 32 MB de mosaicos.
- **Sin azoteas:** se quitan los píxeles con edificio de Google; la copa de CHMv2 a veces se
  sube a una azotea, y en la sombra de "todo junto" ya cuenta lo más alto de los dos.
- **Manchas:** alturas en pasos de 3 m (la de 4.5 m cae en 6), los pedazos de menos de cuatro
  píxeles (64 m²) toman la altura de su vecino dentro de la misma copa (ningún árbol suelto se
  pierde) y cada mancha se simplifica a 2 m. En un cuadro de 8 km del centro de la ZMG, de 123
  mil manchas a 50 mil, con la misma copa.
- **En el navegador:** `arboles.pmtiles` (capa `arboles`, zoom 14 a 16, propiedad `a` en
  metros), en verde (`#4f8a3c`) en claro y oscuro. A Three.js van las 8,000 más altas de los
  mosaicos cargados, con sus huecos (una copa que rodea un edificio no lo tapa). No desvían el
  viento: pasa bajo la copa.
- **Pendiente:** la copa como columna exagera la sombra con el sol bajo: un árbol real deja
  pasar la luz bajo su copa y entre sus hojas. Es el mismo supuesto que el indicador.

### Noche con el alumbrado (sesión 53)

Con "Edificios en 3D" prendido, el botón "Noche" junto a la barra de la hora apaga el sol y
la sombra, oscurece el plano y enciende cada frente de calle si el censo vio alumbrado en su
calle, de cualquier lado (el mismo alumbrado de la calle de "Calles en metros"). En el enlace,
`noche=1`.

```bash
uv run --script scripts/caminabilidad/calles.py --paso lineas --marco CRUDOS/marco/2020 \
  --entorno CRUDOS/entorno --ciudades CIUDADES --salida SALIDA
bash scripts/caminabilidad/teselas.sh unir
```

- **Líneas:** la línea de cada frente de calle del Marco Geoestadístico 2020 en los municipios
  de cada metrópoli (los de su `ciudad.json`; la de CDMX cruza tres estados), con `l` = 1 si su
  calle tiene alumbrado de cualquier lado, 0 si no y sin `l` si el censo no lo especificó.
  Cada estado tarda segundos.
- **Mosaicos:** `alumbrado.pmtiles` (capa `alumbrado`, zoom 14 a 16), 119 MB de las 23, con
  el mismo tippecanoe de los edificios.
- **En el navegador:** un velo de `#05070f` al 80 % sobre el plano y los acetatos, las calles
  alumbradas en ámbar (`#ffd27a`) con un halo, las que no en gris azulado y las sin dato
  punteadas; los edificios y las copas en tonos oscuros de sus mismos colores, con luz de luna.
  Las calles van debajo de los edificios: un edificio tapa la calle de atrás. El clima es el
  de las 22 h de la temporada (ERA5).
- **Lo que no dice:** cuántos postes hay, si prenden ni cuánta luz dan. Es lo que vio el
  censo en febrero de 2020.

| Metrópoli | Líneas de frente | Con alumbrado de la calle |
|---|---:|---:|
| CDMX | 846,573 | 72.4 % |
| Guadalajara | 243,264 | 70.8 % |
| Monterrey | 276,101 | 77.0 % |
| Puebla | 171,268 | 64.5 % |
| Toluca | 129,994 | 50.5 % |
| Tijuana | 110,851 | 66.3 % |
| Juárez | 104,677 | 69.3 % |
| La Laguna | 98,640 | 74.1 % |
| Mérida | 94,613 | 77.7 % |
| Chihuahua | 93,326 | 65.3 % |
| Cuernavaca | 90,922 | 59.4 % |
| León | 86,156 | 76.5 % |
| Querétaro | 76,725 | 66.2 % |
| San Luis Potosí | 71,406 | 74.7 % |
| Mexicali | 70,687 | 67.9 % |
| Hermosillo | 68,115 | 70.4 % |
| Saltillo | 67,366 | 72.1 % |
| Morelia | 66,818 | 66.6 % |
| Culiacán | 61,690 | 71.5 % |
| Aguascalientes | 51,987 | 80.8 % |
| Cancún | 49,411 | 63.5 % |
| Villahermosa | 33,373 | 62.1 % |
| Campeche | 18,598 | 67.2 % |

(Por número de líneas, no por metros: en metros, la ZMG da 78.7 %.)

## Agregar lugares

Desde la sesión 62 no hay listas a mano. `scripts/caminabilidad/lugares.csv` trae las 92
metrópolis y las 3,136 localidades con gente en AGEB urbanas fuera de ellas (de mayor a menor), con su
clave, caja, zona UTM y huso, generada de la base con `lugares.py --paso lista`; los scripts y los polígonos de huso del plano salen de ahí y de
`mapo_core/husos.py`.

**Una metrópoli puede ser varios lugares.** La caja de una sola pieza no sirve cuando el
municipio es enorme: la de Ensenada mide 11,500 km² para 397 mil personas. Se parte por
localidades urbanas y se juntan las cercanas mientras la caja de ambas cueste menos que las dos
por separado (cada lugar cuenta como 150 km² más). Las 69 que faltaban pasan de 92,200 km² a
34,600, en 139 lugares. El mayor lleva la clave de la metrópoli (`02.2.02`) y los demás, un
número (`02.2.02-2`). En la base todos van con la clave de su metrópoli. Las 23 de antes quedan
enteras y no se vuelven a calcular.

**Una localidad es un solo lugar**, con su clave de INEGI de 9 dígitos (`040030001`, Ciudad del
Carmen). Los habitantes son los de sus AGEB urbanas. Solo entran sus manzanas, no las de otra
localidad que caiga en la caja. En la base, la columna `metropoli` trae esa clave: nunca se confunde
con la de una metrópoli, que lleva puntos (`02.2.02`). Van al final de la lista.

1. Los AGEB, las manzanas y el censo de sus estados ya deben estar en la base. Al agregar
   metrópolis, `lugares.py --paso lista`; si cambia un huso, `mapo_core/husos.py` y
   `lugares.py --paso husos` (rehace `mapo/assets/js/husos.js`).
2. En Pixilate, desde una copia de `scripts/` y `mapo_core/src` que nadie toque a media corrida,
   y de preferencia de noche:

   ```bash
   systemd-run --user --unit=lugares -p MemoryMax=3G \
     bash scripts/caminabilidad/metropolis.sh CLAVE ...
   ```

   Se puede relanzar. Antes de calcular mira qué parte de la gente ve cada fuente
   (`fuentes.json`): si CHMv2 ve a menos de 10 %, no baja la copa y queda "sin dato". Al
   terminar cada lugar deja `listo.json` (fecha, versión de cada fuente y qué vio) y borra sus
   intermedios. Se para sola si a C: le quedan menos de 100 GB.
3. `bash scripts/caminabilidad/metropolis.sh juntar`: los tres CSV en `juntos/`, con las
   metrópolis y localidades que tengan todos sus lugares terminados, y los tres mosaicos en `teselas/`. Cada
   lugar hace su mosaico al calcularse y aquí solo se unen (`tile-join`).
4. A mano: los CSV a `caminabilidad/` de los crudos y
   `cli ambiental --fuente ambiente_manzana,sombra,sombra_total`; los `.pmtiles`, a la carpeta
   del plano. Los textos no dicen cuántas ciudades hay: la lista sale de la base.

Un edificio que cae en la caja de dos lugares va solo en el mosaico del primero de la lista. Si
la caja cruza un límite de zona UTM (La Piedad y Uruapan, en los 102°), se leen también los
mosaicos de Google de la zona vecina.

## Lo que falta

1. Lo rural disperso (sin AGEB urbana): la fuente de 4 m y el entorno del censo casi no dicen nada ahí.
   Se dejó fuera a propósito.
2. Validar la sombra (sesión 41) con edificios muy altos. Revisada a ojo en Guadalajara
   (2026-12-09): con casas cuadra; con torres no se pudo decir.
3. Edificios en 3D en lo demás: los mosaicos y las teselas son por lugar;
   el país entero serían unos 60 millones de edificios.
