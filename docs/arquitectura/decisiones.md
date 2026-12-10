# Decisiones de producto

## Gaiarda se vendoriza, no se consume en vivo

Mapo copia y adapta el código de descarga y normalización de Gaiarda
dentro de `mapo_core`, hacia sus propias tablas en su propia Postgres.
Nunca depende de un proceso de Gaiarda corriendo: lo único que se
recicla es su código. Se corrigió el 2026-08-24, después de que
`mapo_core` se construyera por un rato como cliente HTTP de un Gaiarda
vivo (`gaiarda_client.py`, ya eliminado). Detalle en
`../fuentes/geo-censo.md`.

## Sin puntaje único

Ninguna pantalla resume una decisión en un número que esconda su
metodología (¿un homicidio pesa igual que un robo sin violencia?). Se
muestran los datos crudos lado a lado y quien usa Mapo decide. Viene
de Gaiarda (seguridad por tipo de delito, sin puntaje) y aplica a todo
lo nuevo: el perfil de zona junta sus documentos sin ponderarlos, y las zonas
parecidas se ordenan por cuántas variables caen en una banda declarada, no por
una distancia (`docs/producto/perfil.md`).

Las recomendaciones (zonas candidatas, `../producto/buscador.md`) siguen la
misma regla: son filtros a la vista, no una calificación. Se descartó un
puntaje con pesos movibles, que se parece más a "recomendar" pero sigue
reduciendo la decisión a un número y obliga a inventar qué vale cuánto.

## Licencia: BSL 1.1 (2026-11-04)

Mapo nació con MIT, que deja a cualquiera vender el proyecto o cobrar por
hospedarlo sin devolver nada. Tiene suficiente potencial comercial para que eso
importe, y se cambió a la Business Source License 1.1.

- **Uso comercial solo con licencia**; el uso no comercial en producción está
  permitido por la excepción de `LICENSE`.
- **Cada versión pasa a AGPL-3.0 a los cuatro años.** Por eso BSL y no una
  licencia no comercial permanente: el código acaba siendo software libre.
- **Se descartó AGPL desde ya** porque no impide lucrar, y **cerrar el repo**
  porque Mapo también sirve como trabajo público.
- BSL no es open source según la OSI: mientras dure, Mapo es "código disponible"
  y no debe llamarse software libre.
- El cambio no es retroactivo: lo publicado hasta `9677634` sigue bajo MIT.

## Idioma de la interfaz (decidido): español únicamente, no bilingüe

Se evaluó explícitamente meter soporte bilingüe (español/inglés) y se
descartó. Phoenix ya trae `gettext` instalado (mecanismo maduro para
esto), así que no es difícil técnicamente, pero sí es trabajo real y
constante: envolver cada string nueva en `gettext(...)`, mantener
traducciones por pantalla, y propagar el locale también al socket de
LiveView (que reconecta aparte del request inicial). RNF1 pide español
mexicano específicamente, no "internacional", así que se descartó
bilingüe por ahora: doble mantenimiento sin necesidad concreta detrás.
Si en algún momento aparece una razón real (usuarios de fuera,
stakeholders que necesiten inglés), se reevalúa.

`config :gettext, :default_locale, "es"` en `config/config.exs`. Las
pantallas de `phx.gen.auth` y los mensajes de validación de Ecto
(`priv/gettext/es/LC_MESSAGES/`) ya están traducidos.

## Identidad visual

El favicon de Gaiarda son 4 anillos concéntricos tangentes en la
esquina superior izquierda (rojo/naranja/verde/azul, colores de acento
de Metro), sobre fondo beige (`#F5F0E8`).

Para Mapo: mismo lenguaje visual, con una **M cruzada** (los trazos
diagonales centrales se pasan de largo y se cruzan por debajo) sobre
5 anillos concéntricos como fondo. `design/favicon.svg` es la versión
**definitiva**, confirmada por el usuario tal cual quedó (no una
prueba descartada por saturación, como se anotó por error en una
vuelta anterior de este documento). Ya está en uso real: copiado a
`mapo/priv/static/images/mapo-logo.svg`, como logo del navbar
(`Layouts.app`) y como favicon (`<link rel="icon"
type="image/svg+xml">` en `root.html.heex`).

## Concepto visual: mesa de planeación

Mapo heredó el tema metro de Gaiarda, pensado para tableros de
sistemas en operación. Mapo es otra cosa: una mesa donde se decide.
Frase de concepto: **un plano urbano sobre la mesa, con acetatos
encima**. Cada fuente (censo, DENUE, isócronas) es una hoja
translúcida que se desliza sobre el plano.

Segunda versión. La primera (panel lateral de tarjetas con switches,
Overpass, papel gris) se descartó: el concepto solo vivía en el texto,
la pantalla era un dashboard genérico.

- **El mapa es la mesa entera.** Membrete y rótulo son papeles encima del
  plano. La cinta de la capa elegida, desde la sesión 29, es una columna de
  papel a la izquierda y el plano se recorre a su lado: como tira encima del
  plano tapaba justo lo que explicaba. En celular es una hoja que sube desde
  abajo con tres alturas (asomada, mitad, completa), con asa para arrastrarla
  o tocarla (`assets/js/hoja.js`).
- **Charola de acetatos:** las capas asoman como pestañas por el borde
  inferior. Tocar una la desliza sobre el plano (barrido con
  `clip-path`); su cinta muestra fuente, control, escala y orden en una
  sola tira. El orden de la charola es el orden en el mapa. En pantallas
  de 900 px o menos la charola se pliega en un botón ("Acetatos · 2
  encima") que abre la lista, y la cinta se vuelve un papel vertical con
  scroll propio; acostado, ese papel va a la mitad izquierda. Como tira de
  lado escondía capas sin avisar (sesión 16).
- **"Añadir capa" (sesión 49, decisión de Remi):** la charola ya no trae los 12
  acetatos; solo "Tus marcas", una pestaña por cada acetato puesto o con su
  cinta abierta, y "Añadir capa", que abre en una cinta el catálogo de
  `MapoWeb.Catalogo` con un renglón por capa (37: los acetatos, cada peligro y
  evento de Riesgos y cada servicio, con su ícono), no uno por acetato. Un
  acetato abre su cinta; un peligro se suma a Riesgos y un servicio cambia el de
  Servicios, ya puestos si hay zona. Cerrar la cinta de un acetato sin ponerlo
  lo saca de la charola. Arrastrar y "Más arriba/abajo" mueven entre las
  pestañas visibles; las demás conservan su lugar en la pila.
- **Plantillas de `/mapa` (sesión 49, decisión de Remi):** `/riesgos` y luego
  `/accesibilidad` dejan de ser vistas y quedan como plantillas de `/mapa`: el
  acetato trae "Ver como tabla", un papel en su cinta con la lista, la matriz,
  los mapas chicos y las zonas fijas. El enlace guarda los parámetros (`tabla`,
  `peligro`, `fijas`), no el nombre de la plantilla, y la ruta vieja redirige
  traduciendo los suyos (`PlantillaController`). La tabla es un módulo de
  funciones (`MapaLive.TablaRiesgos`) que atiende sus eventos por `Despacho`, no
  un LiveComponent: `Cotejo` y `Resultado` mandan sus eventos sin `phx-target`.
  Las dos tablas comparten eventos e ids (`#matriz`, `#mapas-chicos`), así que
  hay una abierta a la vez y `MapaLive.Tablas` manda cada evento a la suya. La
  de Servicios no consulta aparte: lee lo que trajo el acetato. El menú del
  membrete pierde "Riesgos" y "Servicios" (decisión de Remi): ya están en
  "Añadir capa"; sus rutas viejas siguen redirigiendo.
- **Membrete en celular:** un renglón con la marca y la sección actual;
  tocar la sección despliega las demás, el modo y la cuenta. La fila de
  la vista (estado y municipio) va debajo, a todo lo ancho. "Cuenta" es un
  desplegable con el correo, Configuración y Salir en todos los tamaños.
- **Impreso contra anotado:** una sola familia, IBM Plex (sesión 29):
  Plex Sans para texto, Plex Sans Condensed para títulos y pestañas, Plex
  Mono para cifras. Lo que decide el equipo (la capa "Tus marcas", el
  rótulo, la ubicación) va en la misma familia y en acento. Hasta la 29 iba
  en Barlow con letras a mano (Architects Daughter, Caveat, Special
  Elite) que hacían que Mapo se sintiera plantilla; quedan solo como opción
  de la infografía del mapa completo.
- **Sin cinta adhesiva ni bandas (sesión 29):** los papeles llevan su borde
  de tinta y nada más; solo urbanismo (cuadrícula) y demografía (renglones)
  conservan un fondo muy tenue. Las tiras de cinta en las esquinas y los
  motivos con bandas (franja de precaución, banda de checador, margen rojo)
  eran ambiente, no información.
- **Dos modos:** claro (papel) y oscuro (en urbanismo, una cianotipia
  profunda `#0F2444`, ya no el azul medio de la segunda versión). Hasta
  la sesión 29a el mapa base (mosaicos de OSM) se reimprimía con las
  tintas de la piel mediante un filtro SVG de duotono; desde la 29a es un
  mapa base vectorial propio, neutro, blanco en claro y negro en oscuro
  (ver "Plano común" abajo): el color es de los datos.
- **Pieles por enfoque, como los biomas de tarot.** La mesa (membrete,
  rótulo, charola, impreso contra anotado) es la base; cada enfoque trae
  su documento, sus tintas de día y de noche y el nombre de sus dos modos
  (el motivo de papel y la letra a mano de la tabla se retiraron en la 29). El color de cada piel es también el
  de sus capas en el mapa.

  | Piel | Documento | Motivo del papel | Letra a mano | Película |
  |---|---|---|---|---|
  | Urbanismo (base) | plano | cuadrícula | Architects Daughter | azul |
  | Demografía | cédula censal | renglones y casilla | Architects Daughter | guinda |
  | Comercio | libro mayor | renglones y doble margen rojo | Caveat | verde |
  | Consumo | ticket de caja | puntos de impresora térmica | Caveat | ocre |
  | Seguridad | expediente | perforación y doble raya | Special Elite | morado |
  | Laboral | tarjeta de checador | columnas y franja | Caveat | verde azulado |
  | Movilidad | hoja de ruta | franja de precaución | Architects Daughter | naranja |

  Guinda, verde, naranja, azul y morado son los anillos del logo; ocre y
  verde azulado se agregaron para consumo y laboral. En seguridad el modo
  oscuro es manila oscuro y no violeta, para no caer en morado sobre
  negro. Las 14 combinaciones (7 pieles por 2 modos) pasan: texto 7:1,
  secundario y anotaciones 4.5:1, bordes y películas 3:1.
- **`/mapa` es una mesa neutra** (desde la sesión 29d, pedido de Remi):
  blanco en claro y negro en oscuro, sin motivo de papel, y el color solo
  en los datos: cada acetato con su tinta en el plano y en su pestaña.
  Antes la piel seguía a la capa de arriba de la pila (población ponía
  demografía, DENUE comercio) y un selector del rótulo la fijaba; con
  varias capas encima, la mesa entera cambiaba de color al mover una.
  Las demás vistas conservan sus pieles.
- **Íconos por tema** (sesión 29g): peligros y servicios llevan un ícono fijo, siempre junto
  a su nombre (`MapoWeb.Iconos`; Maki y Temaki, CC0). El plano usa los mismos, con una figura
  por peligro. Ver `docs/producto/vista-riesgos.md`.
- **Acetatos:** se multiplican sobre el papel (`mix-blend-mode:
  multiply`); en el modo oscuro van normales, porque `screen` aplanaba
  las clases de la coropleta.
- **Vistas sin capas:** la raíz lleva urbanismo y cada bloque que
  pertenece a un enfoque lleva su propia piel. En `/perfil` eso son cinco
  documentos sobre el plano del municipio: cédula censal con casillas,
  libro mayor con el total doblemente subrayado y "las demás clases"
  explícitas, ticket con la advertencia de que la ENIGH no es municipal,
  expediente con los 40 tipos de delito (también los que tienen cero) y
  tarjeta de checador con la tasa sellada y la advertencia de que la ENOE
  es estatal. La portada del prototipo muestra las siete pieles como una mano de
  cartas (el abanico de tarot): pasar encima viste la mesa con esa piel y
  tocar la deja puesta (patrón de la galería de iroFactory).
- **Prototipo:** `design/mesa_planeacion/`, se abre directo sin
  servidor. `index.html` es `/mapa`, `perfil.html`, `logistica.html` y `portada.html`. Lo
  común está aparte, como lo leerá Phoenix: `pieles.js` (fuente de
  verdad de las pieles; genera las reglas `[data-piel]`), `mesa.css`
  (papel, cinta, motivos, membrete, botones) y `plano.js` (el plano de
  fondo). Datos reales de Guadalajara: 442 AGEB del censo 2020, Voronoi
  de 1,858 negocios de DENUE con "papel" en el giro, una isócrona de 10
  minutos por OSRM y el perfil de zona de `mapo_core`.

**En Phoenix** (sesión 4, cerrada el 2026-10-30; historial en
[2026-10-rediseno-nucleo.md](../historial/2026-10-rediseno-nucleo.md)):

- Los colores de las pieles van en `mapo/assets/css/pieles.css`, un CSS
  estático generado desde `design/mesa_planeacion/pieles.js` (la fuente
  de verdad): así no parpadean al cargar. Si cambia una piel, se cambia
  en `pieles.js` y se regenera el CSS.
- `mesa.css` (papel, cinta, motivos, membrete, botones) y `mapa.css` van
  en `@layer components` e importados después de Tailwind, para que las
  utilidades sigan ganando y la capa no quede debajo de los estilos base.
- Los temas de daisyUI apuntan a los tokens de la piel: las vistas que
  todavía no se rehacen ya usan la paleta nueva.
- La raíz lleva `data-piel="urbanismo"`, o la que pida la vista con
  `piel_raiz` (`/mapa` pide `neutra`, definida en `mesa.css` porque no es
  un enfoque). Al navegar dentro de LiveView el layout raíz no se vuelve a
  pintar: el hook del plano la pone (`data-mesa`) y la regresa a urbanismo
  al salir de la vista. Los cortes por quintil de la coropleta también los
  calcula el servidor, para que el mapa y la escala de la cinta usen los
  mismos números.
- `/perfil` sigue el prototipo: los documentos con su piel sobre el
  plano de los AGEB del municipio (cinco hasta la sesión 28, que sumó
  "Hacienda municipal" y anexos de otras fuentes dentro de la cédula y
  el libro mayor, cada uno con su fuente al pie), que el servidor arma como un solo
  trazo SVG (442 AGEB de Guadalajara son unos 30 KB; desde la 29h, un plano
  de verdad en la cabeza, para cualquier zona, con ocho documentos). Si una fuente no
  cubre el municipio, su documento sigue en la mesa y lo dice. La
  consulta va en la URL (`/perfil?zona=mun:14039`) para
  compartirla, y el perfil (unos 3 s) y el plano se piden con
  `start_async` para no congelar la vista. Cada documento lleva al pie
  las notas del equipo (ver "Tus marcas", abajo).
- `/logistica` tiene su prototipo en `design/mesa_planeacion/logistica.html`,
  con un VRP real de `mapo_core` sobre Guadalajara (`ruta.js`: 11 paradas,
  3 vehículos, 48.5 km por carretera). Piel de movilidad (hoja de ruta),
  plano a pantalla completa y una sola hoja pegada en vez del panel
  lateral. Las paradas son marcas del equipo: un clic pone una, se
  arrastran para moverlas y al tocarlas sale una ficha para cambiar la
  demanda, volverla depósito o quitarla. Cada vehículo lleva una tinta
  de los anillos del logo, con un halo del color del papel para leerse
  sobre el plano. Si se edita algo después de calcular, las rutas se
  quedan desvanecidas y la hoja pide recalcular: nunca se muestra una
  ruta que ya no corresponde como si fuera vigente. El número de cada
  parada es su nombre y no cambia al quitar otras. "Reordenar" se
  resolvió como "volverla depósito": el orden de visita lo decide el
  solver, no la persona. En celular la hoja baja al borde y se pliega;
  acostado, se va a la derecha.
- `/logistica` en Phoenix sigue su prototipo. El estado (paradas, flota,
  cálculo) vive en el LiveView y la hoja es HEEx; el hook solo dibuja y
  manda `poner`, `mover` (al soltar un arrastre) y las acciones de la
  ficha. Recalcular es `POST /vrp/calcular` con `start_async`; el
  resultado se guarda con la foto de las paradas con que se pidió, así
  que si la persona siguió editando, llega ya marcado como no vigente.
  Las rutas vacías que regresa el solver (un vehículo sin paradas) no se
  muestran. Hasta 50 paradas y 10 vehículos por cálculo.
- `maplibre-gl.css` va en su propia capa CSS (`plano`), declarada entre
  `base` y `components` al inicio de `app.css`, por lo mismo que antes
  `leaflet.css`: sin capa le ganaba a todo lo de `@layer components` sin
  importar la especificidad, y como primera capa perdía contra el reset de
  Tailwind. Los estilos de la mesa para el plano van en la clase
  `.plano-gl` (`mapa.css`).
- El display grid de `.fieldset` (daisyUI) vive en `utilities` y le
  gana a `components`; la regla que deja los selects de ubicación en
  línea va fuera de capa al final de `mapa.css`.
- El botón de modo lleva `phx-update="ignore"`: su texto lo pone el
  script de la raíz y cualquier parche de LiveView lo regresaba a "Modo".
- El fondo animado de metro se quitó de la raíz: pintaba su propio fondo
  encima de la paleta. En la sesión 5 se borró del todo, junto con su
  interruptor en la cuenta: Mapo no lleva fondo animado (ver abajo).

**Resto de las pantallas** (sesión 5, cerrada el 2026-10-30; historial en
[2026-10-rediseno-resto.md](../historial/2026-10-rediseno-resto.md)):

- **Portada: la mesa se arma.** En vez de describir el producto, lo
  muestra: el plano real de Guadalajara (442 AGEB) y, uno tras otro, los
  acetatos del censo (población en quintiles), de DENUE (1,858 negocios
  con "papel" en el giro) y de la isócrona de 10 minutos desde el Centro,
  hasta la marca del equipo: un círculo a mano con "¿aquí?" y, en el
  rótulo, las dos cifras que lo justifican (habitantes y negocios del giro
  a 500 m), nunca un puntaje. La mesa se viste con la piel del acetato de
  arriba, como en `/mapa`, y al terminar la charola prende y apaga cada
  uno. El plano es un SVG que genera
  `design/mesa_planeacion/portada_plano.js` a partir de los mismos datos
  reales del prototipo (`datos.js`); va dentro del HTML para que, sin
  JavaScript, la mesa ya esté armada. La marca se elige con una regla
  dicha en el generador (dentro de la isócrona, el AGEB con menos negocios
  del giro cerca y, entre esos, el de más gente).
- **Movimiento:** anime.js 4.5.0 vendorizado en `assets/vendor/anime/`,
  solo en la portada. esbuild corre con `--splitting --format=esm` y la
  portada se importa aparte, así las demás páginas no cargan la librería
  (la raíz carga `app.js` como `type="module"`). Con
  `prefers-reduced-motion` no hay animación: la mesa aparece armada. El
  único otro movimiento es la onda al llegar una marca nueva a la sesión
  colaborativa (CSS, la apaga la misma preferencia). No hay fondo
  animado ni interruptor propio: la preferencia del sistema basta.
- **Documentos:** cuenta, entrar, registro, confirmación, equipos e
  invitación son papeles pegados (`.doc`) con su tipo de documento en la
  cabecera (ficha de acceso, solicitud de alta, acta de formación,
  invitación). Los campos son un renglón para escribir y lo escrito va a
  mano (`.campo`); un solo botón primario por documento. `<.input>`,
  `<.button>` y los avisos (flash) de `core_components` ya usan las piezas
  de la mesa, no las de daisyUI.
- **Sesión colaborativa:** plano entintado a pantalla completa, como
  `/logistica`, con una hoja pegada (nombre, quién más está viendo). Las
  anotaciones son marcas del equipo en lápiz (el acento de la piel) con su
  nota al lado; al tocar el plano sale una ficha para escribirla, en vez
  del `prompt` del navegador. Una marca sin nota es válida.
- **Roles sin género:** titular, admin y miembro (antes dueño,
  administrador y miembro). El aviso al entrar dice "De vuelta en la
  mesa."

**Tus marcas** (sesión 6, cerrada el 2026-10-30; historial en
[2026-10-tus-marcas.md](../historial/2026-10-tus-marcas.md)):

- **Una marca de `/mapa` pertenece a una sesión del equipo,** no al
  equipo suelto: la sesión ya es el mapa compartido, con su autorización
  y su canal en vivo. La capa "Tus marcas" elige la sesión (va en la URL,
  `?sesion=ID`) y lo que se pone ahí aparece en `/sesiones/:id` y al
  revés.
- **No es un acetato:** va encima de todos sin mezclarse, no se reordena
  y no pone piel. Con su cinta abierta, el clic en el plano pone marca y
  le gana a la isócrona.
- **Formas:** punto, círculo, flecha, trazo libre y polígono (las tres
  últimas, desde la sesión 29f; [marcas.md](../producto/marcas.md)). `forma`
  y la geometría genérica las admiten sin cambiar la tabla.
- **Un lápiz por persona del equipo** (29f), no un selector de color: así el
  color de una marca solo dice de quién es. Antes todas iban en lápiz rojo.
- **Notas de `/perfil`:** cuelgan de equipo, zona y documento
  (`notas_perfil`), no de una sesión ni de un punto. Cualquier miembro las
  escribe y borra, como las marcas.

**Revisión contra anti-vibecode** (sesión 7, cerrada el 2026-10-30;
historial en [2026-10-anti-vibecode.md](../historial/2026-10-anti-vibecode.md)):

- **Aviso de privacidad en `/privacidad`,** como documento de la mesa,
  enlazado desde la portada, el registro y la cuenta. Dice qué se guarda,
  quién más lo ve (equipo, OpenStreetMap, Bunny Fonts, el demo de OSRM),
  las cookies y cómo pedir una copia o borrar la cuenta. El contacto sale
  de `MAPO_CONTACTO`; sin él, el aviso dice que falta. Si cambia lo que
  se guarda o a quién se manda algo, el aviso se corrige en el mismo
  cambio.
- **El lema de la portada no promete decir qué hacer:** "Los datos
  abiertos de México sobre la mesa, para que tu equipo decida dónde". La
  decisión es del equipo; Mapo pone la evidencia.
- **Esqueleto en `/perfil`:** mientras consulta, los papeles ya
  están en su lugar con renglones en blanco. Nunca los documentos reales
  vacíos, que dirían "no hay datos".

**Datos propios** (sesión 14; especificación en
[datos-propios.md](../producto/datos-propios.md)):

- **Por etapas, y Mapo como demostración mientras tanto.** Corre en una
  computadora de uso personal, sin cifrado ni registro de accesos verificados,
  así que la subida avisa que no es para datos personales ni confidenciales.
  Recibir datos reales de clientes pide otra máquina.
- **`mapo_core` interpreta y Phoenix autoriza.** El motor no guarda capas ni
  conoce equipos.
- **El cruce con fuentes públicas es su propia sesión:** decidir cómo se agrega
  por zona es una decisión de método, y conviene tomarla con datos ya cargados.

Conceptos considerados y guardados para otras piezas (fondo de la home,
animaciones, un tema futuro):

- **Curvas de nivel:** la ciudad como terreno de datos, los anillos del
  logo como curvas. Se acerca a odysseus.
- **Onda de alcance:** los anillos como la onda de una piedra en el
  agua; un pulso al poner un pin o calcular una isócrona. Choca con
  shui y no cubre las capas que no son alcance.
- **Mapo doufu:** el nombre del repo literal (aceite de chile, tofu en
  cubos como AGEB). Demasiado juguetón para decisiones de negocio y
  gobierno, pero sirve para un detalle oculto.

## Rásteres públicos: los pone el equipo (2026-11-17)

Mapo carga a su base las fuentes públicas tabulares y vectoriales (censo,
DENUE, SESNSP, ENIGH, marco geoestadístico, OSRM), y para todo el país caben
en unos 19 GB (`../producto/plan-nacional.md`). Los rásteres públicos
(Sentinel-2, Landsat, WorldCover) no: un compuesto nacional pesa cientos de GB
por fecha. Remi decidió que Mapo no los hospeda. Cada equipo sube los que usa
como capa propia; `imagenes.py` y la guía de replicar sirven para producirlos
por zona con su procedencia.

## Plano común: MapLibre y mapa base propio (sesión 29a)

Los cinco mapas (`/mapa` y `/buscador`, `/logistica`, `/riesgos`,
`/accesibilidad` y `/sesiones/:id`) repetían cada uno su Leaflet con
mosaicos ráster de `tile.openstreetmap.org`. Desde la 29a comparten
`assets/js/plano.js`, sobre MapLibre GL 6 y el mapa base de Protomaps
recortado a México (`docs/fuentes/plano.md`). Por qué:

- **Modo oscuro de verdad.** Un mosaico ráster solo se podía retintar con
  un filtro; el vectorial se pinta con otro estilo (blanco o negro de
  Protomaps). El tema se sigue con un `MutationObserver` sobre
  `data-theme`, no con el evento del botón: así cambia también cuando lo
  cambia otra pestaña o el sistema, que antes no movía el mapa.
- **Privacidad y política de uso.** Ni mosaicos, ni letras, ni íconos de
  terceros: OSM ya no ve cada visita y su servidor de mosaicos no está
  pensado para una app en producción. La CSP quedó en `'self'` para
  imágenes, conexiones y el worker.
- **Limitado a México.** `maxBounds` un poco más allá del país y un velo
  del color del fondo sobre lo que no es México (`priv/static/plano/frontera.geojson`):
  de lejos los mosaicos traen el país vecino entero y Mapo no tiene datos
  de allá.
- **Lo que viene** (29d y 29e): capas arrastrables, dos indicadores a la
  vez, extrusión y miles de polígonos fluidos son más simples en WebGL.

Cómo se usa: el hook llama `crearPlano(el, {alTema, margen})` y registra
sus eventos de inmediato con `alListo` (LiveView no espera a un `mounted`
asíncrono). Cada vista guarda sus datos y los vuelve a pintar en
`alTema`, porque el cambio de tema recarga el estilo entero: llevarse las
capas al estilo nuevo con `transformStyle` tronaba el render a medio
cambio. Los clics van por `clics()`: uno solo por plano, gana la capa de
más arriba (como en Leaflet) y, mientras se dibuja, todo es clic en el
plano vacío. Cada acetato de `/mapa` es un grupo de capas con prefijo
`a-<id>:` y la pila se ordena moviendo grupos.

Lo que se perdió y por qué no importa: la mezcla por acetato
(`mix-blend-mode`, cada acetato tenía su canvas) y la entrada deslizada de
la película. Todo vive en un lienzo WebGL; la película se ve por su
opacidad. La 29d rehace la mesa con interfaz neutra.

MapLibre pesa 1.1 MB: se baja con `import()` solo en las páginas con
mapa. Su worker se sirve desde `/plano/` (mismo origen, sin `blob:`). Los
zooms de MapLibre van un nivel abajo de los de Leaflet (mosaicos de 512
px): los topes de zoom, la vista guardada de la sesión y el evento
`centrar` del servidor ya lo descuentan.
