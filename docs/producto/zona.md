# Zona común

Una sola forma de decir "dónde" en todas las vistas (sesión 29b): un estado, uno o
varios municipios, una metrópoli, una colonia, un código postal o un polígono dibujado
en el plano. El mismo selector está en el membrete de `/mapa` (que lleva también las
tablas de Riesgos y Servicios, antes `/riesgos` y `/accesibilidad`), y en la cabeza de `/perfil` (29h). En el membrete de `/buscador`
(29) solo ofrece estado, municipio o metrópoli (ver abajo).

## Cómo se usa

- Se escribe en la caja y salen sugerencias de lo cargado en Mapo: estados, metrópolis,
  municipios y colonias; cinco dígitos es un código postal. Enter toma la primera.
- Con un municipio elegido, "Sumar un municipio" agrega otros (la competencia o la
  población del otro lado del límite ya no se pierden); cada uno se quita con su ×.
- "Dibujar en el plano": cada clic pone un vértice, clic en el primero o doble clic
  cierra, Retroceso borra el último, Enter cierra y Esc cancela. De 3 a 200 vértices,
  hasta 10,000 km², sin cruzarse.
- "Círculo en el plano" (sesión 50; en la 49 solo llegaba por enlace): un clic pone el
  centro y otro el borde; entre los dos, el círculo sigue al cursor y el aviso dice el radio.
  Va de 0.1 a 25 km (lo de fuera se ajusta al tope); Retroceso quita el centro y Esc
  cancela. Da la clave `cir:`.
- "Que sea mi zona" la guarda en la cuenta. Las vistas abren con ella cuando el enlace
  no trae zona, sin consultar solas. "Es tu zona · Dejar de usarla" la quita.
- Con la tabla de Riesgos o de Servicios abierta en `/mapa`, otra zona o "Actualizar" del
  acetato vuelven a consultar.
- En `/mapa`, al cambiar de zona se vuelven a pedir las capas puestas que dependen de ella
  (censo, área por negocio, transporte, municipios, vivienda): si no, el plano seguiría con
  la zona de antes y el enlace ya diría la nueva.

## En /buscador

Todo lo del buscador va por municipio dentro de un estado (cifras de DENUE y censo,
empleo del IMSS, desocupación de la ENOE, perfil, zonas candidatas), así que su selector
(`tipos`) solo ofrece estado, municipio o metrópoli (decisión de Remi, 2026-11-30). Lo
demás se dice: "Aquí van estado, municipio o metrópoli...". Una zona de varios estados
(la del Valle de México) tampoco entra: el buscador trabaja dentro de uno.

- La zona da el estado de la pregunta y llena el hueco de municipios: la metrópoli con
  los suyos, un estado lo deja vacío. Si la plantilla ya estaba completa, se resuelve.
- El hueco manda en sentido contrario: lo que la pregunta nombra ("en Zapopan") o lo que
  se cambia a mano vuelve a poner la zona.
- Una pregunta que no nombra municipios toma los de la zona elegida.
- El enlace sigue siendo `?q=`; con una zona que no es un estado entero lleva además
  `zona=` (`/buscador?q=...&zona=zm:14.1.01`). Los enlaces viejos con solo `?q=` abren
  igual.
- En celular, el membrete con la zona va en un renglón (el nombre largo se corta y va
  completo en su `title`); los chips de municipios no se repiten en el membrete.

## Abreviaturas

El buscador entiende cómo escribe la gente lo que el INEGI nombra completo
(`SINONIMOS` en `mapo_core/src/mapo_core/zona.py`): ZMG y AMG (Zona
metropolitana de Guadalajara), CDMX y DF (Ciudad de México), ZMVM, ZMM, GDL,
MTY, Edomex y la abreviatura de cada estado (Jal, NL, Qro, SLP...). También
"ZM de ..." o "área metropolitana de ...", con abreviatura o sin ella ("ZM
CDMX", "área metropolitana de GDL"). Los puntos no cuentan ("Z.M.G.").

Lo de la abreviatura sale primero y luego lo escrito tal cual: "col" da Colima
y también Colotlán. Para agregar una, una línea en `SINONIMOS` (ya normalizada:
minúsculas, sin acentos ni puntos) y su caso en `test_sinonimos`.

## La clave de zona

La zona viaja como texto corto en la URL, en la cuenta (`users.zona_operacion`) y de Mapo
a `mapo_core`. La lee `mapo_core/src/mapo_core/zona.py` (`validar`), sin tocar la base, y
nada del navegador se interpola en el SQL.

| Clave | Zona | Polígono |
|---|---|---|
| `ent:14` | Estado | Marco Geoestadístico de INEGI |
| `mun:14039,14120` | Uno o varios municipios, de uno o varios estados (hasta 100) | Unión de los municipios del Marco |
| `zm:14.1.01` | Metrópoli de *Metrópolis de México 2020* | Unión de sus municipios |
| `cp:45615` | Código postal | Polígono de SEPOMEX, octubre de 2026, los 32 estados (ver abajo) |
| `col:14098_0135` | Colonia | Cartografía de colonias de CONAPO 2020 |
| `pol:-103.4,20.66;-103.33,20.66;...` | Polígono dibujado | El dibujo, vértices `lon,lat` con 5 decimales |
| `cir:-103.35,20.67,2500` | Círculo (centro y radio en metros, de 100 a 25,000) | Buffer en metros |

Los enlaces llevan la clave tal cual (`zona=mun:14039,14120`): los dos puntos, la coma y
el punto y coma son válidos en una query y Plug solo parte en `&`. Los enlaces de antes de
la 29b siguen abriendo porque ya hay citas con ellos: `ent` y `mun` se leen como
`mun:` (o `ent:` sin municipio) y `modo=circulo&lat&lon&radio` como `cir:`; al abrirlos,
la URL se reescribe con `zona=`.

## Islas lejanas

El Marco Geoestadístico mete islas lejanas en municipios de tierra firme: Revillagigedo en
Tecomán (Socorro y Clarión, 150 km² a 700 y 1,100 km) y en Manzanillo (San Benedicto y Roca
Partida), las cuatro Islas Marías en San Blas, Alacranes en Progreso. Al elegir Tecomán el
plano se encuadraba con 1,100 km de mar.

Desde la sesión 50, una parte de un municipio o estado que queda fuera de la caja de su
parte más grande ampliada medio grado (unos 50 km) y **sin ninguna localidad del ITER** no
se dibuja ni encuadra, y el aviso de la zona lo dice ("2 islas a unos 50 km o más de tierra
firme y sin localidades (150 km²) no se dibujan ni entran en los promedios de clima"). Es
`zona.sin_islas_sql`. Por caja y no por distancia: contra la costa de Ensenada la distancia
tardaba 9 s y la caja, 0.2 s.

- **Las habitadas se quedan:** Guadalupe tiene 113 personas en el ITER (Campamento Oeste) y
  sigue en San Quintín, que por eso se encuadra hasta -118.4°; Cedros (1,845) sigue en
  Ensenada. Los enclaves de tierra con gente (Tehuantepec, Tlacolula) también.
- **Lo que cambia (2026-12-09):** municipios 03001 Comondú (3 islotes, menos de 1 km²),
  04002 Campeche (3 cayos), 06007 Manzanillo, 06009 Tecomán, 18012 San Blas (237 km²), 31011
  Celestún y 31059 Progreso (48 cayos y bajos, 234 km²); estados Baja California Sur,
  Colima, Nayarit y Yucatán.
- **Clima:** ERA5 e INEGI Climas promedian sin esas islas (`era5.md`). ERA5-Land tomaba a
  Socorro como tierra: su celda era una de las 7 de Tecomán, con viento del norte de 5 m/s
  contra casi calma en tierra firme, y le volteaba el viento medio al municipio.
- **No cambia:** el área (`km2`) y los cálculos por geometría siguen con el polígono del
  Marco. Las islas no tienen AGEB, manzanas ni negocios, así que las cifras del censo y
  DENUE no se mueven; un peligro sobre ellas (un sismo cerca de Socorro) sí cuenta.

## Lo que regresa `mapo_core`

- `GET /zona/buscar?q=` da `resultados` (clave, tipo, nombre, detalle) y `aviso`, que
  dice por qué no hay resultados cuando no es cosa de escribir otra cosa (un CP sin los
  polígonos de SEPOMEX cargados).
- `GET /zona/resolver?clave=` da nombre, detalle, el polígono simplificado según el tamaño
  (una colonia pide metros, un estado no), km², caja, municipios que toca, estados,
  `faltan` (municipios de la clave que no están cargados), fuente, método y aviso. 422 si
  la clave no es válida, 404 si no hay nada cargado con ella.
- Un municipio "toca" la zona si tiene al menos 5 % de su área: los polígonos de CONAPO y
  los de INEGI no coinciden al metro, y en Jalisco 81 colonias tienen de 1 a 5 % en un
  municipio que no es el suyo (López Cotilla, 1.6 % en Tlajomulco). Con 1 %, el vecino se
  colaba en los datos por municipio (sequía, defunciones, cultivos).

## Cómo calcula cada vista

- **Tabla de Riesgos** (antes `/riesgos`): igual que antes con el municipio o el círculo, ahora con cualquier
  polígono. Los datos por municipio (sequía, cultivos, defunciones) usan los municipios
  que toca la zona por polígono; sin municipios cargados, los del ITER que caen dentro.
- **Tabla de Servicios** (antes `/accesibilidad`): los minutos ya estaban por lugar (AGEB o localidad), así que una
  zona es la suma de los lugares cuyo punto cae dentro. Los minutos son por estado: los
  lugares de un estado sin calcular se dicen aparte (`sin_calcular`), nunca como lejos.
- **Área por negocio (`/mapa`)**: el Voronoi usa los negocios de la zona y, marcados
  `fuera`, los de DENUE a 5 km o menos fuera de ella, y recorta todo a la zona. Antes solo
  veía el municipio: un negocio junto al límite se quedaba con todo el borde aunque del
  otro lado hubiera competencia. En Guadalajara, con farmacias, 1,106 de fuera compiten y
  76 se quedan con parte del municipio. Sus celdas van con un velo y su punto hueco. Si el
  margen toca un estado sin DENUE en Mapo, se dice.
- **`/perfil`** (29h): municipios enteros por clave; una colonia, un CP o un dibujo con el
  censo repartido por área, porque por punto la mayoría de las colonias queda sin gente
  ([perfil.md](perfil.md)).
- **Las demás capas de `/mapa`** (29d): el censo y el precio por AGEB, las AGEB con su
  punto de dentro en la zona (`zona.filtro_agebs`: estado, municipios y metrópoli van por
  clave, que da lo mismo y tarda 0.1 a 0.7 s contra 44 s por geometría en un estado);
  vivienda por municipio y "Municipios", todos los municipios de los estados que toca la
  zona, para tener contra qué comparar; transporte, las rutas que cruzan la zona, hasta
  5,000 km².

## Límites

- Riesgos y Servicios calculan hasta 5,000 km² (`zona.MAX_KM2_CONSULTA`): cabe
  el municipio más grande cargado (Mezquitic, 3,364 km²) y la ZMG (2,487), no un estado,
  que tardaría minutos. Más grande, la vista dice por qué y qué elegir.
- Tiempos en Aerilate (Docker en Windows, más lento que Pixilate): una colonia, 1 a 2 s;
  Guadalajara en riesgos, 7 s; la ZMG, 15 s en accesibilidad (5.5 MB de plano) y 64 s en
  riesgos; en Pixilate (producción), la ZMG tarda 13 s en riesgos y 2.8 s en servicios, y
  Guadalajara 1.8 s en riesgos. Las consultas de `mapo_core` corren sin JIT de Postgres: con punto en polígono
  contra una zona estimaba costos enormes y compilaba 1.4 s una consulta de 0.1 s.

## Código postal

SEPOMEX (Correos de México) publica los polígonos de CP por estado en datos.gob.mx, uno
por estado, y los actualiza cada semestre. El sitio les niega la descarga a los programas
(403 de Akamai, igual que su catálogo y su API) y el Internet Archive no los tiene: se
bajan a mano desde el navegador y se cargan con `cli codigos_postales`, que al cargar mide
cuántos negocios de DENUE caen dentro del polígono del CP que declaran. Desde el
2026-12-01 están los 32 estados, versión de octubre de 2026 (35,616 CP), y la fuente de
cada zona de CP dice esa fecha. Sin CP cargados, el selector no los ofrece y lo dice.

No se usa el CP de CONAPO: un polígono de CONAPO junta varias colonias de SEPOMEX, y en
Jalisco da 673 CP contra los 1,631 que declara DENUE. El detalle está en
`../fuentes/zonas.md`.
