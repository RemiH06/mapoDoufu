# Modo buscador

Capa de conveniencia sobre el modo técnico (RF6). Quien pregunta escribe
en español común; un sistema experto lo traduce a una **intención** con
**parámetros** de un conjunto cerrado y lo resuelve con la misma lógica
del modo técnico. No genera texto libre ni adivina: lo que no reconoce
lo dice.

## Intenciones

| Intención | Ejemplo | Parámetros | Se resuelve con |
|---|---|---|---|
| `donde_poner` | "¿Dónde pongo una floristería en Zapopan?" | rubro, municipios | Voronoi de la competencia del rubro (`/voronoi/denue`) y coropleta de población por AGEB (`/censo/choropleth`, `pobtot`). Cifras por municipio: negocios del rubro, población y habitantes por negocio (población ÷ negocios, con la fórmula a la vista). Abajo, las zonas candidatas (ver esa sección) |
| `cuantos` | "¿Cuántos supermercados hay en Guadalajara y Tlaquepaque?" | rubro o sector, municipios | Conteo de DENUE por municipio y los puntos en el mapa |
| `cuantos_cerca` | "¿Cuántas farmacias hay a 10 minutos de aquí?" | rubro o sector, punto, minutos | Isócrona desde el punto (`/isocronas/calcular`, con su `metodo`) y negocios del rubro dentro de ella. Es la única consulta nueva: isócrona y negocios ya existen por separado |
| `donde_contratar` | "¿Dónde busco gente de 18 a 24 años en Zapopan?" | rango de edad, municipios | Coropleta del censo del rango (`/censo/choropleth`) y desocupación de la ENOE, que es estatal y así se dice |
| `listado` | "¿En qué municipios hay más robos por habitante?" | dato, nivel (municipio o colonia), orden, condiciones, municipios | Los lugares de la zona en el orden de ese dato (ver "Ordenar lugares por un dato") |
| `comparar` | "Compara Zapopan con Guadalajara" | de 2 a 6 municipios | Todos los datos municipales, un renglón por dato (ver "Comparar municipios") |
| `perfil` | "¿Cómo es Tlaquepaque?" | un municipio o una colonia | La pantalla `/perfil?zona=mun:...` o `col:...` |
| `meta` | "¿Dónde plantar árboles en Zapopan?" | la meta y lo que pida | Se muestra lo entendido y un botón la abre llena en `/mapa` (ver "Preguntas que son de una meta") |

`cuantos` también acepta una colonia en vez de municipios.

"¿Dónde faltan servicios públicos?" es `donde_poner` con un rubro de
gobierno, salud o educación y el filtro `solo_publicos`.

En `cuantos` y `donde_poner`, debajo de las cifras de DENUE va el empleo formal
del IMSS por municipio en los grupos de actividad más cercanos al rubro: puestos,
su parte del total del municipio y salario diario de cotización, y la variación
anual cuando está cargado el mismo mes del año anterior (`../fuentes/imss.md`). Los
grupos salen de la columna `grupos_imss` de `rubros/sectores.csv`: el IMSS no usa
SCIAN y la equivalencia es aproximada, así se dice en pantalla.

Debajo va el sector SCIAN entero del rubro en los Censos Económicos 2024 (datos de 2023,
`../fuentes/censos-economicos.md`), sumado en los municipios de la pregunta: unidades,
personal ocupado, su parte del personal de todos los sectores y valor agregado. El sector
sale de los códigos SCIAN de las clases del rubro (`rubros/clases_scian.csv`); un rubro
que cae en varios sectores lleva un renglón por cada uno. Lo que INEGI reserva dice
"reservado" y no se suma. Es el sector completo, no solo el rubro, y así se dice
(`buscador_contexto.py`, `BuscadorLive.Economia`).

Ninguna intención regresa un puntaje único (RNF5). "Habitantes por
negocio" es una razón con su fórmula, no una calificación: se muestra
junto a las capas y quien pregunta decide.

## Ordenar lugares por un dato

La intención `listado` (sesión 60; `listado.py`, `listado_datos.py`). Contesta "en qué municipios
hay más delincuencia per cápita" o "en qué colonias de la ZMG hay más descargas de agua" con la
lista entera, de más a menos o al revés, y el plano pintado con ese dato.

Se puede ordenar por 36 datos, cada uno con su unidad, su fuente y lo que no dice:

| Tema | Datos | Nivel |
|---|---|---|
| Delitos | Homicidios, violencia familiar, robos, lesiones, todos juntos | Municipio: SESNSP no publica por colonia |
| Rezago y marginación | Marginación alta, rezago alto, sin servicios de salud | Los dos |
| Agua y emisiones | Descargas con permiso, sitios de agua en rojo, establecimientos del RETC | Los dos |
| Lo que ha pasado | Focos de calor, derrumbes, hundimientos; declaratorias (solo municipio) | Los dos |
| Clima | Lluvia, temperatura media, sequía | Municipio |
| Población | Habitantes, densidad, 60 o más, menores de 15, escolaridad, internet, auto | Los dos |
| Negocios y empleo | Negocios por mil habitantes, negocios de un giro; salario y puestos del IMSS (solo municipio) | Los dos |
| Servicios a pie | Gente con centro de salud, hospital, primaria, supermercado o parada a 15 min | Los dos |
| Hacienda municipal | Predial e ingresos por habitante | Municipio |

Reglas:

- **Un dato a la vez.** La lista va por uno; los demás entran como **condiciones** ("municipios con
  más de 50 mil habitantes y menos robos"), hasta 4, cada una con cuántos lugares dejó fuera. Nada
  se pondera (RNF5).
- **Sin dato no es cero.** El lugar sin dato no sale en la lista y se dice cuántos son. Una colonia
  con menos de 100 habitantes solo cuenta en los conteos.
- **Lo que son casos se dice en casos.** Junto a la tasa va cuántos son al año, y si entre los
  primeros 10 hay municipios de menos de 10,000 habitantes se avisa que ahí unos cuantos casos la
  mueven mucho.
- **Los conteos se ordenan por cuántos son y se pintan por km²** (`escalas.md`): una colonia grande
  no debe verse peor solo por ser grande.
- **Los puntos de una colonia** son los que caen en su contorno. Los de zona industrial, campo u
  orilla no son de ninguna: se dibujan, no cuentan, y se dice cuántos. En la ZMG son 223 de 466
  descargas.
- **Si el dato solo existe por municipio** y se pregunta por colonias, se ordenan los municipios y
  se dice.
- **Topes:** la tabla trae 200 lugares y el plano pinta 1,500.
- **"Más seguro", "más rico", "más contaminado" y "mejor para vivir" no son datos.** No se escoge
  uno en silencio: se dice cuáles hay y se deja el hueco vacío.

Tarda de 0.2 a 2.7 s en Jalisco y en la ZMG (2026-12-14, en pruebas).

## Comparar municipios

De 2 a 6, con una columna por municipio y un renglón por dato, agrupados por tema. No hay ganador
ni colores de bueno y malo: la pantalla dice que cada renglón va por su lado. El plano los pinta
por densidad solo para ubicarlos.

## Otros lugares en la pregunta

- **Otro estado:** "en qué municipios de Oaxaca llueve más" cambia la zona a Oaxaca. El buscador
  trabaja dentro de un estado: "qué estado tiene más..." no se contesta.
- **Una metrópoli:** "la ZMG" o "zona metropolitana de Guadalajara" son sus municipios, no el
  municipio de Guadalajara.
- **Una colonia:** se busca por su nombre completo entre los contornos de CONAPO. Si varias se
  llaman igual no se elige: salen todas con su municipio y su gente, la más poblada primero. El
  conteo cuenta lo que cae dentro del contorno: la acera de enfrente ya es de otra.

## Preguntas que son de una meta

Hay preguntas que contesta mejor una meta guiada (`metas.md`) que una lista. Se muestra la meta
entendida, se pide lo que falte (la zona, el giro o el punto) y "Abrir en el mapa" la abre en
`/mapa` con eso puesto. No se abre sola: cambiar de pantalla sin avisar confunde, y así se ve qué
se entendió.

Las que ya se contestaban aquí ("dónde pongo una guardería", "un consultorio", "una biblioteca") se siguen contestando, y la meta se
ofrece abajo con un enlace. Las claves viven en `buscador_listado.METAS`; una prueba revisa que
sean las de `MapoWeb.Metas`.

## Parámetros

- **Rubro**: uno de `mapo_core/src/mapo_core/rubros/rubros.csv`,
  reconocido por su nombre o sus sinónimos. También se puede preguntar
  por un **sector** completo ("¿cuántos negocios de salud...?").
- **Municipios**: uno o varios, del catálogo de la base (multiselección). Desde la
  29 también salen de la zona común del membrete: estado, municipio o metrópoli
  (`zona.md`, "En /buscador").
- **Punto**: la ubicación del navegador o un clic en el mapa.
- **Minutos**: entero positivo; las isócronas no tienen tope propio.
- **Rango de edad**: solo los grupos que trae el censo por AGEB: 0 a 2,
  3 a 5, 6 a 11, 12 a 14, 15 a 17, 18 a 24 y 60 o más. Un rango que no
  coincide (por ejemplo 25 a 40) no se aproxima: se avisa.
- **`solo_publicos`**: se queda con las clases cuyo nombre dice "del
  sector público" (más las de gobierno), columna `sector_publico`.

## Entrada

Las dos formas desde el inicio, y llevan a lo mismo:

1. **Texto libre.** Un analizador determinista (sin modelo de lenguaje):
   normaliza acentos y mayúsculas, busca nombres y sinónimos de rubro,
   nombres de municipio, números con "minutos" o "años", y palabras de
   intención ("dónde pongo/abro/conviene", "cuántos", "cerca de",
   "contratar", "cómo es"). Muestra la plantilla que entendió con los
   huecos editables antes de resolver.
2. **Plantillas con huecos.** "¿Dónde pongo un [rubro] en [municipios]?"
   con selects, para quien prefiera elegir. El hueco del rubro abre un menú
   aparte (ver "Menú de rubros").

**Enter resuelve.** Si la pregunta se entiende completa (ningún hueco
vacío), se resuelve sola al darle Enter, sin pasar por "Resolver"; lo mismo
al abrir un enlace con `?q=`. Si falta algo, la plantilla se queda con el
hueco marcado y no se consulta nada. Un perfil completo lleva directo a
`/perfil` reemplazando la entrada del historial, para que "atrás" no regrese
a una pregunta que se vuelve a resolver sola.

**Autocompletado** (`POST /buscador/sugerir`). Mientras se escribe, hasta 6
sugerencias, cada una con la pregunta entera y la última palabra completada:

- **Inicios de pregunta**, uno por intención ("¿Dónde pongo una", "¿Cuántos",
  "¿Cómo es"...), si lo escrito es el principio de alguno.
- **Términos** que empiezan con el pedazo final: rubros por su nombre o sus
  sinónimos, sectores por sus sinónimos, municipios por su nombre o su apodo
  (con el nombre oficial). El pedazo puede ser de varias palabras: "tienda de
  masc" da "tienda de mascotas" antes que el municipio Mascota.
- **Uno por rubro o municipio**, con su nombre primero ("florería", no
  "flores"); si se completó un sinónimo, al lado va el rubro al que lleva.
- **Sin marcas.** Se reconocen al preguntar, pero sugerirlas prometería un
  filtro que DENUE no tiene.
- **Nada que completar** con la caja vacía, con espacio al final o con menos
  de tres letras en el pedazo ("de", "en" traerían medio catálogo). Lo ya
  escrito entero no se vuelve a ofrecer en plural.

En la pantalla, las flechas recorren la lista, Enter o Tab toman la marcada y
Esc la esconde; sin marcada, Enter pregunta. Con la caja vacía la lista se va
desvanecida y vuelven los ejemplos. Una respuesta que llega cuando ya se
escribió otra cosa se descarta. Si `mapo_core` no contesta, no hay
sugerencias y la pregunta igual se puede hacer.

Si falta un parámetro, el hueco queda vacío y se pide; si un término
coincide con dos rubros, no se elige uno en silencio (el test
`test_ningun_termino_lleva_a_dos_rubros` lo impide en la tabla). Si la
pregunta nombra dos rubros distintos, tampoco: se avisa y el hueco queda
vacío.

Reglas del analizador (`mapo_core/src/mapo_core/buscador.py`):

- **Gana el término más largo sin traslape.** "Tienda de mascotas" le
  gana al municipio Mascota y "San Juan de los Lagos" a "Lagos".
- **Cada palabra admite plural** ("consultorios médicos").
- **Rubro le gana a sector.** Si aparecen los dos y son de sectores
  distintos, se usa el rubro y se avisa.
- **Lo ya reconocido no cuenta para lo demás.** "Baños públicos" es un
  rubro, no el filtro `solo_publicos`.
- **Sin palabra de intención**, los minutos implican `cuantos_cerca` y la
  edad implica `donde_contratar`, las únicas intenciones que los usan.
- **`donde_contratar` y `perfil` no usan rubro.** Si la pregunta nombra
  uno, se quita y se avisa.
- **"Centro de salud" implica `solo_publicos`.** También "del gobierno", "IMSS",
  "ISSSTE" y "seguro social". En "clínicas del gobierno" el gobierno no es un
  segundo rubro (Oficina de gobierno): dice público.
- **Errores de dedo.** Un pedazo de una a tres palabras que no es de ningún
  término se lee como el término que más se le parece, si se parece mucho
  (0.85 de `difflib`), empieza con la misma letra, le sobra o le falta una letra
  a lo más y no hay otro igual de parecido. Se dice: "Leí «farmasias» como
  Farmacia." Así "tienda" no se vuelve "tiendita" ni "Chapalita" Chapala.
- **La palabra en plural admite su singular** ("medicina" por "medicinas").
- **Cifras con letra y horas.** "A diez minutos", "un cuarto de hora" (15), "media
  hora", "hora y media" (90), "dos horas"; "de dieciocho a veinticuatro años".
  Un rango sin "años" ("de 15 a 17") solo cuenta como edad si se habla de
  contratar. "Viejitos", "jubilados" y "personas mayores" son 60 o más.
- **Más formas de preguntar.** Perfil: "qué onda con", "dime algo de", "datos de",
  "resumen de", "cuántos habitantes". Contar: "hay muchas", "cantidad de", "total
  de", "existen". Dónde poner: "emprender", "invertir", "competencia", "necesitan",
  "me recomiendas", "tiene sentido". Contratar: "necesito personal", "para trabajar".
- **Lo que no es del buscador no llena la intención** y lo dice: precios ("cuánto
  cuesta la gasolina"), cambios en el tiempo ("cuántas abrieron", "cerraron",
  "cambió", "desde 2019") y ubicar un lugar ("dónde está el ayuntamiento"). Antes
  esas tres se resolvían solas con una respuesta a otra pregunta.
- **Abrir y cerrar no se cuenta, y se dice por qué:** INEGI actualiza las bajas del DENUE de
  golpe con cada Censo Económico; entre dos cortes seguidos parecería que casi nadie cierra.
- **En una meta el giro no cuenta**, salvo en la de sucursal: "plantar" se parece a florería y no
  debe leerse así.

La lectura del texto (palabras de intención, cifras, minutos, edades, errores de
dedo) vive en `buscador_lectura.py`; lo de ordenar, comparar y metas, en
`buscador_listado.py`; los lugares, en `buscador_lugares.py`, y `buscador.interpretar` lo
junta. Contestar es de `buscador_resolver.py`. Las
preguntas de `tests/buscador_modelo/preguntas.jsonl` (ver `buscador-modelo.md`)
miden el analizador entero: `python tests/buscador_modelo/evaluar.py
--solo-analizador`.

## Pantalla

**Sin plano hasta la respuesta.** Antes de responder, la pantalla es solo la
pregunta, al centro. El plano entra desvanecido con la respuesta, o antes si
la pregunta es "cuántos cerca", que necesita un clic en el plano para el
punto de partida. El plano existe desde el principio, oculto
(`visibility: hidden`): así MapLibre arranca con su tamaño real y las capas
que llegan con la respuesta encuadran bien.

Con la respuesta, `/buscador` usa el mismo plano y el mismo hook de `/mapa`
(`MapaTecnico`), con la piel del enfoque de la respuesta. A la izquierda va
la pregunta y su plantilla, escrita como frase con los huecos; a la derecha,
la respuesta con sus cifras, sus avisos y sus fuentes; la fórmula y la
leyenda van en el desplegable "Cómo se lee", para que las zonas candidatas
suban. En celular y acostado la plantilla se pliega al resolver para dejar
ver el plano; acostado, además, la pregunta plegada se apila sobre la
respuesta y deja la mitad izquierda libre. En celular la respuesta abre en
un papel bajo (30 % del alto) y "Ver todo" lo sube hasta la pregunta; "Ver
el plano" lo regresa.

### Menú de rubros

El hueco del rubro es un botón que abre un menú (popover: Esc y el clic fuera
lo cierran). Adentro van los 21 sectores plegados, cada uno con "Todo el
sector" y sus rubros, y arriba un filtro: escribir "tortas" deja Taquería, y
"comida" deja todo el sector de comida preparada. El filtro usa el campo
`buscar` del catálogo (nombre y sinónimos normalizados, los mismos que
entiende el analizador) y se normaliza igual en el navegador: sin acentos ni
signos. Enter toma el primero que quede. No hay "los más pedidos": Mapo no
guarda qué se pregunta, y no se va a guardar solo para esto.

El plano abre encuadrado en el estado elegido (`estados_bbox.js`, sacado
de `entidades`) y lo vuelve a encuadrar al cambiarlo. Todo encuadre mide
la pregunta y la respuesta en pantalla y deja lo encuadrado en el hueco
entre las dos.

La pregunta va en la URL (`?q=`) para poder compartirla. Al resolver, la URL
se reescribe (sin llenar el historial) con la zona y la plantilla resuelta,
así que lo editado a mano también viaja y el enlace da la misma respuesta
aunque la pregunta escrita diga otra cosa (sesión 32,
`MapoWeb.BuscadorLive.Url`):

| Parámetro | Qué es | Se valida contra |
|---|---|---|
| `que` | La intención | Las del catálogo; sin una válida, el enlace es solo la pregunta |
| `rubro`, `sector` | El rubro o un sector entero | Los del catálogo; un rubro raro no tapa un sector válido |
| `minutos` | Minutos en auto | De 1 a 120 |
| `edad` | Grupo de edad | Los del catálogo |
| `publicos=1` | Solo el sector público | Solo `1` |
| `punto` | `lat,lon` del punto de partida | Lat 14 a 33.5, lon −119 a −85 |
| `nivel`, `dato`, `orden` | El listado: `municipio` o `colonia`, la clave del dato, `menos` si va al revés | Los del catálogo |
| `filtros` | Sus condiciones: `poblacion:min:50000,robo_mil:max:5` | Datos del catálogo, hasta 4 |
| `colonia` | La clave de la colonia | Su forma; si no existe, mapo_core lo dice |
| `meta` | La meta guiada | Las de `MapoWeb.Metas` |

Los municipios van en `zona` (`mun:14039,14120`). Lo de la URL manda sobre lo
que entienda el analizador de `q`; un valor fuera de catálogo o de rango se
ignora y se queda lo de la pregunta. La ruta que escribe la pantalla misma no
se vuelve a resolver. Un enlace con solo `?q=` (los de antes) abre como siempre.

Qué huecos lleva cada intención lo dice `GET /buscador/catalogo`, que
también trae los rubros por sector (con `buscar` para el filtro del menú) y
los grupos de edad. Nada de eso se
repite en Phoenix. `POST /buscador/interpretar` convierte el texto en
plantilla y `POST /buscador/resolver` da capas y cifras; si a la
plantilla le falta un hueco responde 422 con `faltan`.

## Resolución

Las consultas viven en `mapo_core/src/mapo_core/consultas.py` y las usan
por igual el modo técnico y el buscador. Criterios:

- **Varios municipios: un solo Voronoi recortado a su unión.** La
  competencia no se detiene en la frontera municipal: una florería de
  Zapopan compite con la de Guadalajara de enfrente. Dibujar uno por
  municipio cortaría esas celdas en una línea que nadie ve en la calle.
- **El rubro filtra por lista exacta de clases**, no por texto: el
  `ILIKE` del modo técnico mezclaría clases que la tabla ya separó.
- **La población es la del municipio**, no la suma de sus AGEB: esa suma
  deja fuera a la población rural.
- **Negocios sin coordenadas** cuentan en `cuantos` y `donde_poner`, pero
  no se dibujan, y se avisa cuántos son. En `cuantos_cerca` no pueden
  contar, porque no se sabe si caen en la isócrona, y también se dice.
- **Más de 5,000 negocios** no se dibujan uno por uno (`MAX_PUNTOS`): se
  dan las cifras y se avisa. En `donde_poner`, el Voronoi conserva el
  tope y el mínimo del modo técnico.
- **`perfil`** no resuelve nada: lleva a `/perfil` del municipio.
- **No todo es un negocio.** En gobierno y con `solo_publicos`, las cifras
  dicen "unidades" (`cifras.unidad`) y la leyenda habla de cobertura, no
  de competencia.

## Zonas candidatas

La respuesta de `donde_poner` termina con las AGEB que cumplen dos criterios
a la vista. No es un puntaje (RNF5): nada se suma ni se pondera, una AGEB
cumple los dos o no, y se dice cuántas dejó fuera cada uno.

- **Indicador con mínimo:** uno a elegir del censo por AGEB (`INDICADORES` en
  `zonas.py`), población total por defecto.
- **Minutos, en dos sentidos:** lejos (el negocio del rubro más cercano a N
  minutos en auto o más, por defecto) o cerca (a N o menos), para los rubros
  que se agrupan. El patrón del rubro, arriba, dice cuál es el caso; el
  sentido lo elige quien pregunta.
- **Orden:** por el indicador o por los minutos, a elección. Por minutos va
  primero lo que más cumple: lo más lejos, o lo más cerca.
- **Arranque:** los dos criterios empiezan en su mediana (los minutos,
  redondeados hacia arriba). Es un punto de partida, no una recomendación, y
  la pantalla lo dice.

La tabla está ligada al plano: se eligen renglones en cualquiera de los dos y se
ocultan los que no interesan (`tablas.md`). `POST /buscador/zonas` regresa todas las
candidatas, en orden; la pantalla lista 20 y las que se toquen en el plano. Los
criterios que se movieron y lo oculto van en el enlace: `indicador`, `minimo`,
`lejos` o `cerca` (minutos), `orden=minutos` y `ocultas` (hasta 30 claves). Lo que
no se movió no va, y al abrir arranca en la mediana del día.

Al ver una zona se dibuja su isócrona con los minutos del criterio y los
negocios que caen dentro (la consulta de `cuantos_cerca`).

Va en su propia ruta, `POST /buscador/zonas`, porque la primera vez tarda
segundos y no debe retrasar la respuesta.

### En `/mapa`

"Seguir en el mapa", en la cabeza de la respuesta, abre `/mapa` con los acetatos que dicen lo
mismo: dónde poner, "Zonas candidatas" sobre la población; cuántos hay, "Área por negocio";
cuántos cerca, "Alcance en auto"; dónde contratar, el censo del grupo de edad.

El acetato "Zonas candidatas" también se pone desde ahí: se elige el giro en el mismo menú y se
calculan las mismas AGEB, con los mismos criterios y la misma tabla (`tablas.md`). Pide cuenta y
una zona por municipio dentro de un estado, igual que aquí. No lleva la isócrona por renglón,
porque `/mapa` ya tiene "Alcance en auto". Si cambia la zona, se vuelve a calcular con los mismos
criterios.

### Cómo se miden los minutos

Con la matriz de OSRM que usa `/logistica`, desde tres puntos de cada AGEB donde
vive gente hasta los 10 negocios del rubro más cercanos en línea recta; de cada
punto gana el más cercano por calle, y de la AGEB cuenta el punto de en medio (la
mediana de los tres). No se usa una isócrona por negocio: serían
cientos de polígonos aproximados y solo dirían sí o no para un umbral fijo. La
matriz da el dato exacto y cualquier umbral se resuelve filtrando.

- **Dónde caen los puntos.** Dentro de manzanas con gente (`manzanas.pobtot`),
  repartidos por población: se recorren las manzanas vecinas juntas y cada punto
  cae en la que contiene 1/6, 1/2 y 5/6 de la gente
  (`consultas.puntos_habitados`). Una manzana muy poblada puede llevar dos o los
  tres. Una AGEB sin manzanas con gente (354 de las 4,932 de Jalisco) se mide
  desde un solo punto (`ST_PointOnSurface`), como antes.
- **La mediana y no el promedio.** Un punto dentro de un coto no arrastra a los
  otros dos, y la cifra es de un lugar de verdad: la isócrona de "ver zona" sale
  de ese mismo punto.
- **Por qué tres.** Medido el 2026-12-13 en Zapopan contra todas sus manzanas
  habitadas (13,973), con el indicador y los minutos en su mediana. Candidatas
  equivocadas, las que sobran más las que faltan:

  | Rubro | Un punto (antes) | Uno habitado | Tres | Cinco |
  |---|---|---|---|---|
  | Florería | 42 | 41 | 22 | 18 |
  | Farmacia | 32 | 23 | 12 | 10 |
  | Supermercado | 27 | 25 | 18 | 13 |

  Las AGEB con más de un minuto de error bajan de unas 60 a unas 11, de 540. Cinco
  mejoran poco más y en Jalisco tardan unos 4 segundos más que tres.
- **Cuentan los negocios de todo el estado**, no solo los de los municipios de la
  pregunta: la competencia cruza la frontera municipal. La del estado sí la
  ignora, porque solo Jalisco tiene DENUE cargado.
- **Por qué 10 vecinos.** El más cercano en línea recta no suele ser el más
  cercano por calle. Contra 20 vecinos en Zapopan, tomar 1 cambia el tiempo de
  206 de 540 AGEB y tomar 5, de 26. Contra 30, tomar 10 cambia de 0 a 11 de 540
  (peor caso, 3.9 minutos de más), y las candidatas casi no se mueven: 99 contra
  99 en florería, 93 contra 92 en farmacia.
- **Por lotes de 25 puntos.** `osrm-routed` rechaza más de 10,000 celdas por
  llamada, y así funciona sin cambiar su configuración.
- **Sin OSRM** se cae a línea recta a 30 km/h y se avisa (`metodo`), como el
  círculo de las isócronas. Si falla un lote, se descarta todo: no se mezclan
  métodos.
- **Tope de 5,000 AGEB.** Cabe Jalisco entero (4,932): con tres puntos, de 10 a 12 s la
  primera vez, contra 5 a 7 s de la zona metropolitana y 2 s de Zapopan (2026-12-13, en
  pruebas). Un
  estado más grande recibe el aviso en vez del cálculo.
- **Se guardan en memoria** los minutos de las últimas 32 consultas (y los
  patrones del rubro). Mover un criterio tarda de 20 a 40 ms. La llave lleva la
  versión de DENUE del estado (`max(actualizado)`, con el índice
  `(cve_ent, actualizado)` cuesta 0.1 ms): una recarga por el CLI, por la revisión
  diaria o desde un respaldo deja lo guardado sin usar, sin reiniciar nada
  (sesión 32).

### Lo que no dice

- **El censo cuenta dónde vive la gente**, no dónde trabaja o pasa. Una zona de
  oficinas sale vacía.
- **Tres puntos no son toda la AGEB.** Cerca del umbral todavía se equivoca: en
  Zapopan, de las 78 candidatas para florería, 11 no lo serían midiendo todas las
  manzanas. Y donde la mayoría vive en cotos, la mediana también sale de un coto, que
  es lo que le toca a esa gente. La AGEB 1193 de Zapopan, que con un punto daba 5.4
  minutos a la florería más cercana, da 4.1 (3.9 con todas sus manzanas). Por eso se
  puede ver cada zona antes de creerle.
- **Son minutos en auto:** el mapa de OSRM está preparado solo para auto. Una
  florería de barrio se decide a pie, y ahí la cifra es una aproximación.
- **DENUE no dice cuánto vende nadie.** Sin competencia cerca no prueba que haya
  demanda: también puede querer decir que ahí no funciona.

## Patrón del rubro

`donde_poner` y `cuantos` traen, aparte, qué hace el rubro en los municipios de
la pregunta (`POST /buscador/patron`, `patrones.py`). Nació de que el filtro de
zonas asume que la competencia estorba, y hay rubros que se juntan a propósito:
el filtro "sin florería a menos de N minutos" nunca propondría Mezquitán.

Todo se compara contra los demás negocios del mismo recorte con las etiquetas
sorteadas (199 sorteos, semilla fija). El comercio ya se junta en calles y
centros: contra puntos uniformes, la prueba mediría eso y no al rubro. Sortear
etiquetas deja las ubicaciones y pregunta si el rubro se junta más que eso.

- **¿Se agrupa?** Distancia media de cada negocio del rubro al otro más cercano
  del rubro, contra la misma medida en los sorteos. Abajo del 5 % de los
  sorteos, se agrupa; arriba del 95 %, se reparte. Con menos de 5 negocios no
  se mide y se dice.
- **¿En plazas?** Parte del rubro con marca de plaza, mercado, edificio
  comercial u hospital en DENUE (`tipo_plaza`), contra la de todos, con la
  misma prueba. Sin la marca en la carga, `null` y una nota, nunca cero.
- **¿Junto a qué?** Cociente de colocación de Leslie y Kronenfeld (2011): de
  los negocios del rubro, cuántos tienen de vecino más cercano a otro rubro,
  contra lo esperado (1 es el azar). Es asimétrico: A junto a B no implica B
  junto a A. Los empates en distancia (una plaza con muchos locales en la misma
  coordenada) se reparten entre los 10 vecinos más cercanos. Con 183 rubros a
  la vez, solo se listan los que dan p < 0.01 y al menos 10 casos, hasta 5.
- **¿Dónde?** Si se agrupa, `ST_ClusterDBSCAN` en metros (EPSG 6372): al menos
  5 negocios encadenados a menos de la mitad de la distancia media de los
  sorteos. K-means no: obliga a dar k, mete todo punto en algún grupo y parte
  un corredor alargado. Cada foco lleva la colonia que más se repite en DENUE,
  su contorno en el plano y un botón para centrarlo.
- **Tope de 300 mil negocios.** La zona metropolitana son 233 mil y tarda unos
  12 s la primera vez; se guardan las últimas 32 consultas hasta reiniciar.

Validado con datos reales de Jalisco: las florerías de Guadalajara se agrupan
(145 m contra 240 m al azar) y su foco mayor es Mezquitán con 117, lo mismo que
contó la API en el punto del panteón. Las dulcerías de la zona metropolitana se
agrupan en Abastos, San Juan de Dios, el Centro y Santa Teresita, y su vecino
más cercano es, más de lo esperado, primaria (1.8) y papelería (1.7).

### Lo que no dice

- **Que se junten no dice que les vaya mejor.** DENUE es una foto: no separa
  la florería que sobrevive junto al panteón de la que cerró. Eso es el estudio
  de sobrevivencia (en `steps.md`), en notebook.
- **No dice "conviene".** Dice "se agrupa", y el sentido de las zonas lo elige
  quien pregunta. Sin puntaje (RNF5).
- **El recorte importa.** Se compara contra los negocios de los municipios de
  la pregunta: un rubro puede agruparse en la ciudad y no en un municipio
  rural. La frontera corta vecinos, pero igual en lo observado y en los sorteos.

## Taxonomía de rubros

¿Hay tipos de rubro según su patrón? Se probó con k-means sobre rubros, no
sobre negocios (`taxonomia.py`, `cli taxonomia`), como pedía el plan. Cada rubro
con al menos 30 negocios en la zona es un punto con tres rasgos de su patrón:

- **agrupacion:** log de la distancia media al vecino del rubro entre la de
  los sorteos (negativo, se agrupa).
- **plazas:** log de su parte en plaza o mercado entre la de todos.
- **junto_a:** log del mayor cociente de colocación con otro rubro.

Los rasgos se estandarizan, k va de 2 a 6, se queda el de mejor silueta, y cada
k se corre con 20 semillas (gana la de menor inercia).

**Resultado en la zona metropolitana de Guadalajara** (177 rubros, DENUE
05/2026, unos 15 minutos): la silueta no pasa de 0.34 con ningún k de 2 a 8
(0.34 con 2, 0.30 con 3, 0.33 con 4). Con menos de 0.5 la estructura es débil:
los rubros forman un continuo, no tipos. k-means los parte en dos ("se agrupa,
más en plazas y junto a otros", 74; "ni se agrupa ni se reparte, poco en
plazas", 103), pero un rubro concreto puede no parecerse al nombre de su grupo.

Por eso **no se muestra en el buscador.** Se probó listar los rubros con
rasgos más parecidos, y salían pares como florería con caja de ahorro: cerca en
los tres números, sin nada que decirle a quien pregunta. La tabla queda en
`mapo_core/src/mapo_core/rubros/taxonomia.csv` (una zona por estado; recalcular
reescribe solo ese estado) para análisis: el estudio de sobrevivencia la usa
para separar los giros que se agrupan.

## Filtro "giro" del modo técnico

El campo "Giro" de `/mapa` entiende las mismas palabras que el buscador
(`buscador.giro_tecnico`). Si el texto es un término de la tabla, usa las
clases de ese rubro o sector; si no, las clases que lo contienen, sin
importar acentos. Si nada coincide, cae al `ILIKE`, para clases de un
estado que todavía no están en la tabla. `/voronoi/denue` regresa en
`filtro` lo que reconoció y la cinta lo muestra.

## Tabla de rubros

Vive en `mapo_core/src/mapo_core/rubros/` y es dato revisado a mano,
no se genera en vivo:

- `sectores.csv`: 21 sectores, con sinónimos propios para preguntar por
  un sector entero. El nombre del sector no cuenta como término: el de
  "Otros comercios" también es nombre de rubro. `industria`, `mayoreo` y
  `agro_mineria_y_energia` no se ofrecen en el buscador (siguen en el
  modo técnico) y no tienen rubros.
- `rubros.csv`: 183 rubros con nombre para mostrar y sinónimos. Los
  `otros_*` no llevan sinónimos: existen para que ninguna clase quede
  huérfana. Dos columnas más:
  - `marcas`: se reconocen ("oxxo", "walmart"), pero DENUE clasifica por
    giro: se resuelve el giro entero y se avisa.
  - `nota`: lo que hay que saber al leer la cifra de ese rubro. Sale en
    los avisos de la respuesta.
- `clases.csv`: las 918 clases de DENUE de Jalisco, más los 45 nombres
  nuevos de la edición 11_2026 (`origen = scian2023`, `../fuentes/denue.md`),
  cada una con su sector, rubro, `sector_publico` y `origen` (de dónde salió
  la asignación).
- `scian2023.csv` (sesión 32): el SCIAN 2023 completo de INEGI (20 sectores, 94
  subsectores, 305 ramas, 610 subramas, 1,086 clases), con código, nivel y nombre,
  sacado de `estructura2023.pdf` con `scripts/scian/estructura_a_csv.py` (INEGI no
  publica tabla). El PDF lleva el pie de página girado al margen: leído como texto se
  pegaba al nombre de la última clase de cada página (57 nombres, "Campos de golf
  .loñapsE ne nóisreV..."); desde el 2026-12-03 solo se lee el texto derecho.
- `scian2018_2023.csv`: la tabla comparativa I de INEGI (`tablaxv.pdf`), leída con
  `scripts/scian/equivalencias_a_csv.py`: 265 vínculos entre 154 clases 2023 y 152 clases
  2018, solo las que cambiaron de código, nombre o contenido. Si una clase 2018 se partió,
  va la parte ("1/2") y qué parte ("cadenas de radio").
- `clases_scian.csv`: el código 2023 de cada una de las 963 clases de DENUE, con cómo se
  obtuvo (`scripts/scian/clases_scian.py`): 920 por nombre (sin contar acentos: DENUE
  escribe "diesel"), 30 por la tabla comparativa, 10 a mano (nombres del SCIAN 2013 que
  DENUE sigue usando y que solo cambiaron de redacción, como "Comercio al por menor de
  bicicletas", hoy "... y triciclos") y 3 sin código, porque la clase 2013 se repartió
  entre varias 2023 (las cajas de pensión y los dos "Manejo de residuos"). No se empata por
  parecido: a 0.90 o más confunde "sector público" con "privado", "preescolar" con
  "primaria" y "con chofer" con "sin chofer".
- Las 167 clases 2023 sin equivalente en DENUE de Jalisco entraron a `clases.csv` con
  `origen = scian_vecinas`: el sector de las clases ya clasificadas de la misma subrama,
  rama, subsector o sector, en ese orden; el rubro, si todas esas vecinas tienen el mismo,
  y si no el `otros_*` del sector. Siete se corrigieron a mano donde la mayoría engañaba
  (supervisión de vías de comunicación y servicios portuarios caían en gobierno, los taxis
  en renta de autos). Así, otro estado no llega con clases sin sector.
- `municipios_alias.csv`: cómo le dice la gente a municipios de nombre
  largo ("Tlaquepaque", "Ciudad Guzmán", "Vallarta"). Por estado: un apodo solo
  vale en su estado. Desde la sesión 32 trae también los de nombre largo de la
  Ciudad de México, Estado de México, Nuevo León y Guanajuato ("Neza", "Tlalne",
  "Izcalli", "GAM", "San Pedro", "Escobedo", "San Miguel", "Dolores"), con cada
  clave comprobada contra el marco. Se busca por palabra entera y el nombre más
  largo gana: "San Juan de los Lagos" no se lee como "San Juan" más "Lagos".

La llave es el nombre exacto de la clase, porque `BuscarEntidad` de
DENUE no trae el código SCIAN.

### Cómo se armó (2026-11-03)

1. Las 918 clases distintas de `fuente_denue_negocios` (401,813
   negocios de Jalisco).
2. Un Baker local (`clasificador`) asignó cada clase a un sector.
3. El mismo Baker asignó rubro en 6 sectores (comida preparada,
   abarrotes, salud, educación, otros comercios, servicios
   profesionales). Los otros 12 sectores, de nombres muy regulares, se
   clasificaron con reglas por palabra clave.
4. Revisión a mano de todo lo del Baker: 54 asignaciones corregidas o
   puestas a mano (`origen = a_mano`), entre ellas paleterías que había
   puesto en agua y hielo, la educación media técnica terminal que había
   puesto en secundaria y los laboratorios de pruebas industriales que
   había puesto en laboratorio clínico.

Resultado: 201 clases por el Baker, 285 por regla, 54 a mano y 378 sin
rubro (sectores no buscables).

### Al cargar otro estado

`python -m mapo_core.cli denue --estado NN` avisa al final de las clases
que no están en `clases.csv`. Hay que agregarlas a mano con su sector y
rubro antes de usarlas en el buscador; `tests/test_rubros.py` revisa que
la tabla siga consistente. Los apodos de sus municipios se agregan a
`municipios_alias.csv`.
