# Mapa completo (exportar `/mapa`, `/riesgos`, `/accesibilidad` y `/logistica`)

Sesión 29l. Desde `/mapa`, "Descargar" (en el rótulo; en el celular, al final
de la charola) abre un diálogo con dos pestañas: **Mapa**, que arma una lámina
y la baja en PNG, PDF o SVG, y **Datos** (`descargas.md`). El cierre está fijo
en la esquina de arriba.

## El diálogo

- A la izquierda, las opciones por grupo: Hoja (tamaño y orientación), Textos
  (título, bajada, quién elaboró, notas de método) y Estilo (técnico o
  infografía, como botones pegados).
- A la derecha, la hoja. **El área se elige moviendo el plano dentro de ella:**
  el papel tiene un hueco en el marco y debajo va un plano vivo (copia del de la
  persona) que se arrastra y se acerca. "Como en la pantalla" y "Toda la zona"
  lo llevan a esos encuadres. Lo que se ve en el hueco es lo que sale.
- Abajo, siempre a la vista, el estado y "Descargar como" PNG, PDF o SVG. Todo se compone en el navegador (`assets/js/lamina.js`);
el servidor solo da lo que el plano no sabe (evento `lamina`).

## Qué lleva

| Pieza | De dónde sale |
|---|---|
| Título | El lugar de la zona; se puede cambiar (hasta 120 caracteres) |
| Fecha | La del día en el centro de México (`Cita.hoy/0`) |
| Bajada y notas de método | Lo que escriba la persona, más el método de las cintas (`.cinta-metodo`) |
| Plano | Otro plano de MapLibre fuera de pantalla con el estilo y los datos del de la persona, a la resolución de salida |
| Marcas | Las de la sesión elegida: los trazos ya van en el plano; puntos y notas se dibujan encima con su lápiz |
| Leyenda | Leída de las cintas de los acetatos puestos, en el orden de la pila (ver abajo) |
| Escala gráfica | Medida en el plano exportado, abajo, donde va la barra; con el plano inclinado (altura) no hay una sola escala y se dice |
| Norte | Arriba siempre: el plano de Mapo no gira |
| Ubicación | Contorno de México (los huecos de `plano/frontera.geojson`) con el recuadro de la lámina, o un círculo si es muy chico |
| Fuentes | Una línea por fuente puesta con su fecha de datos y versión (`Cita.armar/2`, campo `corta`), más los archivos del equipo y la sesión de marcas |
| Créditos | Quién elaboró, el enlace permanente y "Mapa base: Protomaps, con datos © colaboradores de OpenStreetMap (ODbL 1.0)", siempre: la ODbL lo pide |

"Elaboró" toma por omisión el equipo de la sesión de marcas. Nada personal
(correo, nombre de la cuenta) va en la lámina sin que la persona lo escriba.

## Tamaños y salida

| Tamaño | Lámina | PNG y PDF |
|---|---|---|
| Carta, A4 | vertical u horizontal | 300 ppp |
| Tabloide | vertical u horizontal | ~290 ppp: el lienzo no pasa de 16 millones de pixeles (tope de Safari en iPhone) |
| 1080 x 1350 | vertical | 1080 x 1350 pixeles |

- **SVG:** texto y leyenda en vectores, el plano como imagen JPEG adentro y
  las tipografías incrustadas (woff2 en base64). Se abre igual en un navegador
  o en Inkscape.
- **PNG:** el mismo SVG pintado en un lienzo. El navegador termina de cargar
  las tipografías del SVG después de `decode()`: se repinta hasta que el
  encabezado deja de cambiar (si no, sale sin texto).
- **PDF:** una página del tamaño del papel con el PNG en JPEG (calidad 0.92)
  adentro, escrito a mano (`pdfDe`, sin librería). El texto es imagen a 300
  ppp: para editar, el SVG.
- El plano exportado es el recuadro del plano vivo de la vista previa (o su
  centro y zoom, si está inclinado), al tamaño y la resolución de salida.

## Leyenda leída de las cintas

Cada cinta ya muestra su leyenda con los colores calculados para el tema:
`lamina.js` la lee del DOM en vez de repetir la lógica de cada acetato.

- `.escala` de `MapoWeb.Leyenda`: clases (una fila por clase con su rango),
  círculos, 3x3 y confianza, con título y notas.
- `.cinta-clases`: líneas de transporte, colores de peligros y minutos de
  servicios.
- `.alcances` (isócronas, con su número) y `.capa-abierta` (archivos del equipo).
- `[data-lamina-nota]`: el resumen de Voronoi, coloreado, transporte, servicios
  y la suma de los alcances (en un párrafo `hidden` hecho para esto).
- Lo de formularios, fichas y `details` no entra.

Los colores calculados pueden venir como `color(srgb ...)` u `oklch()`: se pasan
a `rgb()` con alfa aparte para que Inkscape y los visores de PDF los entiendan.
Si un acetato nuevo trae una leyenda con otra forma, hay que darle una de estas
clases o `data-lamina-nota`.

## En /riesgos, /accesibilidad y /logistica

Desde la sesión 29, el mismo diálogo (`MapoWeb.Descarga`, con `data-plano` del
plano de cada vista) se abre con "Descargar" en la cabecera de la hoja, cuando
ya hay resultado (zona consultada o rutas calculadas). Esas vistas no tienen
cintas: su plano expone `laminaMapo` (`leyenda`, `tablas`, `marcas`, `zona`) y
`lamina.js` lo usa en vez de leer cintas y charola (decisión de Remi,
2026-11-30: la leyenda es lo que se ve en el plano).

| Vista | Leyenda | Notas de método | Marcas encima |
|---|---|---|---|
| `/riesgos` (hasta la 48; hoy el acetato de `/mapa`) | "En el plano": la zona y los peligros prendidos de un color, con su conteo; los de varios (semáforo del agua, sequía) con bloque propio | "Cada peligro por separado, sin índice. Cercanía no dice causa." y el método del peligro abierto | |
| `/accesibilidad` (hasta la 48; hoy el acetato de `/mapa`) | Los minutos al servicio pintado (cuatro clases, sin dato, sus destinos) y la zona | Red, método y fecha del servicio pintado | |
| `/logistica` | Una línea por ruta con su tinta, vehículo, km y minutos; depósito, paradas que no entraron o sin ruta, entregas que no entraron, la zona de reparto | Línea recta o rutas viejas, en paradas; el método del sorteo y el precio del litro, en la zona | Las paradas (marcadores HTML que la foto del plano no copia) con su número y la tinta de su ruta |

Las fuentes de la lámina son solo las de lo que se ve (`capas` de la leyenda
contra `fuentes_por_capa` del evento `lamina`). "Toda la zona" encuadra la zona
consultada (en logística, la de reparto o todas las paradas).

## Vista explotada (sesión 34)

En `/mapa`, el grupo Estilo ofrece "En planta" (lo de siempre) o "Explotada": cada
acetato puesto en una hoja aparte, apiladas en axonometría sobre el mapa base, con su
nombre a la izquierda y una guía a la esquina de su hoja. Es una vista de presentación y
de exportación; el mapa de trabajo no cambia.

- **Cómo se arma** (`lamina/foto.js`, `fotografiarHojas`): el mismo plano fuera de
  pantalla que la vista en planta, fotografiado una vez por hoja con solo sus capas
  prendidas. La de abajo es el mapa base con el contorno de la zona, sobre papel; cada
  acetato (`a-<id>:`) y las marcas a mano van transparentes. Una hoja sin nada en el
  recuadro (las marcas de una sesión vacía) no sale. La pila es la de la leyenda, de
  arriba abajo.
- **Cómo se compone** (`lamina/explotada.js`): cada foto pasa por una transformación
  afín (giro de 30° y aplaste vertical de 0.5, axonometría 2:1) y sube una separación
  sobre la de abajo; la separación se ajusta al número de hojas para que todo quepa en
  el marco. Cada hoja de acetato lleva un velo de papel al 18 % y su contorno.
- **Por qué fotos y no `fill-extrusion`:** la idea de la sesión 32 era dibujar cada capa
  como un volumen delgado en MapLibre. `fill-extrusion` no acepta opacidad por objeto ni
  líneas o puntos, así que las coropletas con tinta por clase, el transporte y los
  círculos habrían salido con otros colores o habría que reconstruirlos como polígonos.
  La foto de cada hoja trae los colores tal cual se ven, sirve para cualquier acetato,
  incluidos los que se agreguen después, y en el SVG cada hoja es una imagen aparte que
  se puede mover o apagar en Inkscape.
- **Salida:** las hojas se fotografían a 70 % de la resolución de la lámina (salen más
  chicas que el marco); el mapa base va en JPEG y los acetatos en PNG, por su
  transparencia. Carta en PNG, 2.3 MB; SVG, 3.8 MB; PDF, 1.1 MB (Guadalajara con
  transporte, rezago y censo).
- **Vista previa:** se ve ya compuesta, con fotos a 96 ppp que se reusan mientras no
  cambien el área, el marco ni la pila. El área se mueve en planta: en explotada el
  plano vivo se oculta y el estado lo dice.
- **Sin escala ni norte:** en axonometría no hay una sola escala y el norte gira; la
  placa lo dice. Las notas y puntos de las marcas (que en planta se dibujan encima) no
  salen; los trazos sí, en su hoja.
- Validado con `scripts/capturas/explotada34.js` (carta y tabloide, claro y oscuro, PNG,
  SVG y PDF, de vuelta a planta) sin errores en la página.

## Infografía

Además de lo técnico: franja y subtítulo del color del equipo, título más
grande en una de las seis tipografías de Mapo y el logo arriba a la derecha.

- **Logo:** PNG o JPEG, reconocido por sus primeros bytes, hasta 2 MB. **No se
  sube:** se lee en el navegador y se guarda en `localStorage` por equipo. SVG
  no se acepta: puede traer scripts y referencias externas; decidir cómo
  sanearlo es de la sesión 30b (seguridad).
- Color y tipografía se recuerdan en `localStorage` (`mapo:lamina`), igual que
  tamaño, orientación y estilo. Título, bajada y notas no.

## Tipografías

Desde esta sesión Mapo sirve sus tipografías (`priv/static/fonts`, `assets/css/fuentes.css`):
Barlow, Barlow Condensed, IBM Plex Mono, Caveat, Architects Daughter (SIL OFL
1.1) y Special Elite (Apache 2.0), solo latin y latin-ext, 492 KB. La CSP ya no
nombra a `fonts.bunny.net` ni a `cdn.jsdelivr.net` (`font-src 'self'`). La OFL
deja incrustarlas en el SVG exportado.

## Límites

- **Navegadores que no dejan leer el lienzo.** Firefox o LibreWolf con
  `resistFingerprinting`, Brave y algunas extensiones contra huellas digitales
  regresan el plano vacío al leerlo; antes salía un rectángulo negro (vacío en
  JPEG es negro). Ahora el plano se copia en el mismo cuadro en que se pinta, se
  pone sobre el color del papel y, si sale de un solo color, la descarga se
  detiene y lo dice.

- El plano exportado no incluye fichas abiertas ni el resalte al pasar el cursor.
- Con muchos acetatos la letra se encoge hasta que el plano tiene al menos 42 %
  del alto (55 % en horizontal); en horizontal, lo que no cabe en la leyenda se
  dice en la lámina.
- En dev y pruebas el enlace de los créditos dice `localhost`; en producción,
  `mapo.remlam.dev`.
