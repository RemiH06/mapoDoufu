# Mapa completo e infografía (noviembre 2026, sesión 29l)

Exportar `/mapa` como lámina en PNG, PDF o SVG. Producto en
`../producto/mapa-completo.md`. Producción en `1c2a19e` el 2026-11-29
(`deploy-20261129f`; revertir: `deploy-20261129e`; sin migración): la tipografía
sale de Mapo y la CSP quedó en `font-src 'self'`.

## Qué se hizo

- **`assets/js/lamina.js`:** composición en SVG (encabezado, plano, leyenda,
  escala gráfica, norte, ubicación, fuentes, créditos), salida en SVG, PNG y PDF,
  y el hook `Lamina` del diálogo.
- **Evento `lamina` en `MapaLive.Index`:** lugar, fecha, enlace permanente,
  equipo y sesión de marcas, y cada fuente puesta en una línea (`Cita.armar/2`
  ahora regresa `corta`).
- **`Marcas.paraLamina/0`:** puntos y notas de la sesión, que son DOM y no salen
  en el lienzo del plano.
- **Tipografías servidas por Mapo:** `priv/static/fonts` y `assets/css/fuentes.css`;
  la CSP queda en `font-src 'self'` (pendiente de la sesión 17).
- Pruebas: una de LiveView para `lamina` (sin la sesión en el enlace, versión de
  la tabla en la línea del censo); capturas en `scripts/capturas/lamina29l.js`
  (escritorio, celular y acostado, claro y oscuro; descargas de carta técnico,
  tabloide horizontal en infografía y 1080x1350). PDF revisado con pypdf.

## Por qué así

- **En el navegador, no en el servidor.** El plano ya está ahí con sus capas y
  tintas; en el servidor habría que levantar un navegador sin cabeza o repetir
  el estilo de cada acetato. El logo tampoco tiene que subir.
- **La leyenda se lee de las cintas** en vez de recalcularse: los colores, cortes
  y textos ya están, con el tema y el modo para daltonismo aplicados. El costo:
  un acetato con leyenda de otra forma necesita una clase conocida o
  `data-lamina-nota`.
- **SVG como fuente única:** de él salen las tres salidas, así que se ven igual.
- **PDF escrito a mano** (una imagen JPEG en una página, ~60 líneas) en vez de
  jsPDF: sin dependencia ni excepción en la CSP. El texto queda como imagen a 300
  ppp; el SVG es el editable.
- **Un segundo plano fuera de pantalla** para la foto, en vez de agrandar el de
  la persona: no se mueve lo que ve y la resolución es la de salida
  (`pixelRatio`), con tope en el tamaño máximo de WebGL.

## Bugs que aparecieron

- **El PNG salía sin texto.** `img.decode()` de un SVG resuelve antes de que
  carguen las tipografías incrustadas: el primer dibujo en el lienzo no tiene
  letras (en una prueba aparte, la mitad de los pixeles de texto que en el
  segundo). Se repinta hasta que el encabezado deja de cambiar.
- **Se comían los espacios** en la letra chica del PNG ("251rutaspasan"): Chrome
  redondea el avance de cada letra a tamaños chicos y luego escala.
  `text-rendering="geometricPrecision"` en el SVG.
- **El diálogo tomaba reglas de la portada:** `.lamina` ya era una clase de
  `portada.css`. Las del diálogo son `completo-*`.
- En carta, el nombre "Fuentes" quedaba solo en una columna y sus líneas en la
  otra: el nombre de cada sección va pegado a su primer renglón.
- **Remi bajó un mapa con el plano negro** (el resto bien). No se reprodujo en
  Edge con GPU ni en Chromium por software, claro u oscuro. La causa más
  probable es un navegador que no deja leer el lienzo de WebGL (protección
  contra huellas): ahora se detecta y se dice (`lienzoVacio`), y la copia se
  hace dentro del evento `render`.

## Después

- **Abreviaturas en el buscador de zonas** (pedidas por Remi el mismo día): ZMG,
  CDMX, "ZM de ..." y las de cada estado (`../producto/zona.md`, "Abreviaturas").
- **Diálogo rehecho y descarga de datos** (pedidos por Remi el mismo día): se
  llama "Descargar", con pestañas Mapa y Datos y el cierre fijo en su esquina;
  el área se elige moviendo un plano vivo dentro de la hoja; los datos de cada
  acetato salen en ocho formatos (`../producto/descargas.md`), escritos en
  `mapo_core/exportar.py` (pyarrow es dependencia nueva) y validados con GDAL.
  Bug de la vuelta: un atributo sin valor (`data-marco`) es HTML válido pero no
  XML, y el navegador ya no podía pintar el SVG en el lienzo: el PNG y el PDF
  fallaban con "The source image cannot be decoded".
