# Riesgos como tabla

Desde la sesión 49, lo que era la vista `/riesgos` es la primera plantilla de `/mapa`: el
acetato "Riesgos" trae "Ver como tabla" y, con la zona de `/mapa` (estado, municipios,
metrópoli, colonia, CP o un polígono dibujado; `zona.md`), se ve cada peligro por separado,
con su fuente, fecha, nivel geográfico y método, y cuánta gente vive dentro de la zona y
cerca de cada uno. Nunca un índice ni la palabra "expuesta": las frases son de lugar ("a
menos de 1,000 m de un sitio en rojo"). La cercanía y el alrededor son los del acetato: con
"Actualizar" se vuelve a consultar.

`/riesgos` ya no es una vista: sus enlaces (también los de antes de la 29b, con `ent` y `mun`
o `modo=circulo`) redirigen a `/mapa` con el acetato puesto y la tabla abierta
(`PlantillaController`). El enlace nuevo guarda los parámetros (`tabla`, `peligro`, `fijas`),
no el nombre de la plantilla. El círculo se dibuja otra vez desde la sesión 50, ahora en el
selector de zona ("Círculo en el plano", `zona.md`), y llega en el enlace como
`zona=cir:lon,lat,metros`.

"Descargar" con la tabla abierta saca, además de lo del acetato, la **gente por peligro**
(sesión 50): un renglón por peligro y lugar (la zona y, con varios municipios, cada uno) con
las cifras de su medida tal cual (`personas`, `total`, `pct`, `detalle`, la categoría de la
sequía, `sin_medicion`...), la cercanía (`cerca_m`) y sin geometría (`descargas.md`).

Se lee de tres formas (sesión 29g), en el papel de la cinta, que en escritorio se ensancha
hasta 760 px y recorre el plano:

- **Lista:** un renglón por peligro con su ícono, su clase y su cifra. Al abrir uno queda
  solo en el plano (el acetato se pone con él) con sus hechos, su fuente, su método
  (plegado) y su cita; abrirlo otra vez regresa los peligros que había.
- **Matriz:** la zona completa y cada uno de sus municipios contra los siete peligros (y,
  desde la 32, movimientos en masa, grietas y declaratorias). Con
  varios municipios es la vista inicial. "Dejarla fija" conserva el renglón de la zona (hasta
  cuatro) para compararla con la siguiente; con otra cercanía se sueltan. Desde la 29 van
en la URL (`fijas=`, ver `citar.md`) y se consultan al abrir el enlace.
  Los municipios se eligen y se ocultan, en la matriz o en el plano (`ocultos=`, `tablas.md`).
- **Mapas:** un mapa chico por peligro, todos con el mismo recuadro.

La tabla abierta queda en la URL de `/mapa` (`tabla=1`, `lista`, `matriz` o `mapas`) y cada
bloque trae "Cómo citar" con su fuente, la fecha del dato y ese enlace (`citar.md`). Sin
cuenta, abrir la tabla cuenta contra el tope por IP (`mapa-sin-cuenta.md`); con cuenta, 60
consultas por hora.

## Bloques

| Bloque | Fuente (`../fuentes/`) | Qué dice |
|---|---|---|
| Quién vive en la zona | Censo 2020 por AGEB y localidades del ITER | Población y grupos (0 a 2, 3 a 5, 60 o más, con discapacidad, sin servicios de salud, lengua indígena) y viviendas sin agua entubada o sin drenaje |
| Calidad del agua superficial y subterránea | `renameca.md` | Sitios dentro y cerca por semáforo, parámetros que incumplen, gente cerca de un sitio en rojo |
| Descargas con permiso | `repda.md` | Puntos dentro y cerca, volumen por uso, gente cerca |
| Establecimientos del RETC | `retc.md` | Actividades, sustancias del último reporte (aire, agua, suelo), gente cerca |
| Focos de calor | `firms.md` | VIIRS por año en la zona, fuentes fijas aparte, gente cerca de los focos del último año |
| Agua subterránea disponible | `acuiferos.md` | Acuíferos que toca la zona, su balance, vedas y pozos de la red |
| Sequía | `sequia.md` | Último corte y cortes en D2 o peor de los últimos 5 años, por municipio |
| ANP | `anp.md` | Dentro o a qué distancia, hasta 50 km |
| Uso de suelo | `uso-suelo.md` | % de la zona por clase y agricultura en las series VI y VII |
| Qué se siembra | `siap.md` | Hectáreas por cultivo y modalidad del último cierre, de los municipios de la zona |
| Defunciones | `defunciones.md` | Por año, total y por 100 mil, tumores, renales y respiratorias; contexto, no causa |

"Cerca" se elige: 250 m, 500 m, 1 km, 2 km o 5 km.

## Lo que ha pasado cerca

Desde la sesión 32, un grupo aparte entre los peligros y el contexto: cada fenómeno por
separado, sin índice ni puntaje que los junte.

| Bloque | Fuente (`../fuentes/`) | Qué dice | En la matriz |
|---|---|---|---|
| Sismos | `riesgo-geologico.md` (INEGI) y USGS | Por catálogo: cuántos por magnitud, el mayor y el más reciente. Los dos catálogos no se suman: el mismo sismo está en los dos | No |
| Movimientos en masa | `riesgo-geologico.md` | Registros dentro y cerca, por tipo, y gente cerca | % de la gente cerca |
| Grietas y hundimientos | `riesgo-geologico.md` | Grietas (medidas por sus vértices cada 50 m) y puntos de subsidencia, con causa | % de la gente cerca |
| Volcanes | `riesgo-geologico.md` | Los del alrededor por condición y, siempre, el activo o durmiente más cercano con su distancia | No |
| Ciclones tropicales | `ciclones.md` (HURDAT2) | Cuántos pasaron por categoría al pasar, los más fuertes, el más reciente y cuántos tocaron tierra | No |
| Declaratorias | `declaratorias.md` | Emergencias y desastres de 2018 a 2025 por fenómeno y municipio; cada una con su liga al DOF y cómo se empató el municipio ("Empate aproximado de «Puerta Vallarta»"); los que no se empataron se dicen | Conteo, sin color |

Sismos, volcanes y ciclones se buscan "alrededor": 25, 50 (de omisión), 100 o 200 km de la
zona, con su propio selector junto al de "cerca". La distancia es en `geography` contra la
zona simplificada. Un ciclón cuenta por su tramo (la recta entre dos puntos de 6 h), no por
el punto: el toque en tierra cae en la costa y la trayectoria cruza tierra entre puntos. Por
eso no van en la matriz: no hay gente "cerca" de un sismo a 80 km. Al elegirlos, el plano se
aleja hasta el alrededor y no se prenden solos.

## La celda: clase y cifra

| Peligro | Cifra | Segundo renglón | Clase |
|---|---|---|---|
| Agua superficial y subterránea | % de la gente cerca de un sitio en rojo | Sitios en rojo de los que hay dentro o cerca | Cortes fijos |
| Descargas, RETC, focos | % de la gente cerca de alguno | Cuántos hay dentro | Cortes fijos |
| Acuífero | % del área sobre acuíferos sin agua disponible | Cuántos de los que toca | Cortes fijos |
| Sequía | Categoría del último corte | Cortes de 5 años en D2 o peor | Color del Monitor |

Los cortes son 0, hasta 5, hasta 20, hasta 50 y más de 50 %, los mismos en todas las
columnas, en `/accesibilidad` y con cualquier zona: la clase no depende de con quién se
compara. Cada columna se lee sola; nunca se suman ni se promedian.

- **Sin medición no es cero.** Sin sitios de la RENAMECA dentro ni cerca, la celda dice "sin
  red" y va rayada. Igual "sin gente" (nadie vive ahí) y "sin dato" (INEGI reserva todo).
- La zona entera solo tiene categoría de sequía si todos sus municipios tienen la misma; si
  no, dice el rango ("hasta D0").
- Un municipio de una zona dibujada es la parte que está dentro de ella.
- ANP, uso de suelo, siembra y defunciones van como contexto, sin clase.
- Declaratorias: cuántas, con "emergencias y desastres" abajo, sin color: no hay cortes que
  digan cuántas son muchas.

## Iconografía

Cada peligro tiene siempre el mismo ícono, figura y tinta, en la lista, la matriz, los mapas
chicos, el plano y el acetato de `/mapa`: círculo, agua (con el color del semáforo; el verde
va hueco); cuadro, descarga; rombo, establecimiento; triángulo, foco. La figura basta para
distinguirlos sin color. De lejos va la figura sola y de cerca (zoom 12) con su ícono. Los
íconos son de Maki (Mapbox) y Temaki (Rapid), los dos CC0; el agua superficial y las
descargas son propios. La sequía usa los colores del Monitor (SMN) en los dos temas. Las
cinco clases pasan 4.5:1 con su texto en claro y oscuro.

Lo que ha pasado cerca (sesión 32, íconos propios): hexágono, sismo (más grande con más
magnitud); triángulo de punta abajo, movimiento en masa; pentágono, hundimiento, y línea,
grieta; trapecio, volcán (hueco si no está activo ni durmiente); línea por categoría y aspa
en el toque en tierra, ciclón (cuatro tintas: depresión o tormenta, 1 y 2, 3, 4 y 5); el
municipio relleno, declaratoria. Todas las tintas pasan de 4:1 sobre el fondo en los dos
temas (`assets/css/eventos.css`).

## Cómo se cuenta la gente

AGEB urbanos con su censo donde están cargados (su punto interior dentro de la zona); en
el resto, el punto de cada localidad del ITER, salvo las que caen dentro de un AGEB
cargado. "Cerca de un peligro" es estar a esos metros o menos del más cercano (árbol k-d en
coordenadas geocéntricas WGS84, exacto al milímetro). Hasta la 29f era la unión de buffers de
16 lados, que por dentro quedan hasta 2 % cortos. Comprobado contra `ST_DWithin` en
`geography`: 824,523 personas a 1 km de un establecimiento del RETC en Guadalajara, las
mismas. Cada municipio da lo mismo consultado solo que dentro de su metrópoli. `*` de INEGI se
cuenta aparte, no como cero.

Fuera de los estados con AGEB cargados, una ciudad entera es un punto: un círculo de 3 km
en Oaxaca de Juárez cuenta sus 304 mil habitantes. La vista lo avisa cuando pasa
(`urbanas_por_punto`).

## Dónde vive

- `mapo_core/src/mapo_core/riesgos.py`: la zona y su ampliación a "cerca" se calculan una
  vez (`preparar`), se parten en pedazos chicos (`_partida`) y todo lo demás es punto en
  polígono contra ellos. La gente de la zona se lee una sola vez (`_unidades`) y cada peligro
  la cuenta en Python, en total y por municipio (`medida`).
- `GET /riesgos/zona?zona=<clave de zona.py>&cerca_m=` (siguen valiendo `cve_ent` y
  `cve_mun`, o `lon`, `lat` y `radio_m`). Hasta 5,000 km²: un estado tardaría minutos. Cada
  bloque trae `medida` (`zona` y `municipios`) y `capa`, con `total` si se dibujan menos (2,000
  puntos); la zona, `limites` (sus municipios) y la gente de cada uno.
- `alrededor_km=` (25, 50, 100 o 200; 50 si falta) en las dos rutas: hasta dónde buscar sismos,
  volcanes y ciclones.
- `GET /riesgos/capas?zona=&cerca_m=&peligros=a,b`: solo lo que se dibuja, sin contar gente.
  Los polígonos de ANP y acuíferos van recortados al alrededor de la zona.
- Focos: los del último año con datos en el país, dentro o cerca de la zona. Antes era el
  último año en que la zona tuvo focos: una colonia sin focos desde 2018 decía "a menos de
  1 km de un foco de 2018". Los de fuente fija se dibujan, pero no cuentan.
- RETC: cada establecimiento cuenta donde dice su último reporte. Antes contaba en cualquier
  punto que hubiera tenido.
- Una metrópoli usa todos sus municipios en sequía, siembra y defunciones; con la parte
  mínima de área, la ZMG perdía El Salto y Juanacatlán.
- Los datos por municipio (sequía, cultivos, defunciones) usan los municipios que tienen
  al menos 5 % del área de la zona, por polígono; sin municipios cargados, los del ITER
  que caen dentro. Antes de la 29b iba solo por el ITER, y una colonia urbana, sin ningún
  punto del ITER adentro, se quedaba sin municipio.
- Si nadie vive cerca de un peligro, la gente cerca es 0, no "sin dato": la suma de cero
  renglones salía NULL. "Sin dato" queda para cuando hay lugares y todos traen `*`.
- Lo que ha pasado cerca: `riesgos_geologia.py` (sismos, masa, grietas, volcanes) y
  `riesgos_eventos.py` (ciclones, declaratorias); lo común de los peligros, en
  `riesgos_base.py`. En mapo, `MapoWeb.Eventos` (claves, tintas, citas, celda) y
  `assets/js/eventos.js` (figuras); lo que se lee de un enlace, en `RiesgosLive.Campos`.
- `mapo/lib/mapo_web/live/mapa_live/tabla_riesgos.ex`: la tabla, sus eventos (por
  `MapaLive.Despacho`) y su parte del enlace; los bloques, en `RiesgosLive.Resultado`. La
  matriz, la celda y los íconos (`MapoWeb.Cotejo`, `MapoWeb.Iconos`) los comparte con
  `/accesibilidad`; los mapas chicos se dibujan en lienzos 2D (`mapas_chicos.js`), sin un
  MapLibre por cada uno. La redirección de `/riesgos`, en `PlantillaController`.

## Tiempos

En Aerilate (2026-11-25, Docker en Windows): López Cotilla 1.5 s, Guadalajara 2 a 4 s, la
ZMG 12 s; en producción, Guadalajara 1.8 s y la ZMG 5.1 s. Antes de la 29g, en Aerilate, 0.9,
7 y 64 a 76 s. Lo que pesaba: la gente de la zona leída seis
veces, el área de la zona recalculada por renglón en el uso de suelo (25 s), el punto de
dentro de cada AGEB recalculado contra cada pedazo (`OFFSET 0` lo evita) y la compilación de
PostgreSQL (`jit`), que se apaga en estas consultas.

Con lo que ha pasado cerca (2026-12-03, pruebas en Pixilate): Guadalajara 2.4 s, Puerto
Vallarta a 100 km 2.8 s, un círculo en la costa de Oaxaca a 200 km 1.8 s; `/riesgos/capas`
con los seis, 0.4 s.
