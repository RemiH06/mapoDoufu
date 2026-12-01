# Pulido final de diseño (noviembre 2026, sesión 29)

Lo que hacía que Mapo se sintiera hecho con plantilla, y los arrastres de diseño que
dejaron las sesiones 16 a 29m. Cerrada el 2026-11-30.
Tramos 1 a 5, el menú de rubros, el cruce y la escala de "Tus datos" desplegados el
2026-11-30 (`cecba5b`); el mapa completo fuera de `/mapa`, el buscador con la zona y los
arrastres, el mismo día después. Revertir: `deploy-20261130c` (antes de estos tres, sin
migración), `deploy-20261130b` (antes del cruce y la escala de "Tus datos") o
`deploy-20261130` y el respaldo `mapo_prod-20261130-0346.dump`, por la migración
`fotos_perfil`.

## Decisiones de Remi (2026-11-30)

- **Fuentes:** una sola familia, IBM Plex (Sans, Sans Condensed y Mono). Fuera las letras
  a mano de la interfaz (Architects Daughter, Caveat, Special Elite).
- **Papeles sin cinta adhesiva ni bandas** (rayas de peligro, banda de checador, margen
  rojo); a lo más un fondo muy tenue.
- **La cinta no tapa el plano:** columna lateral en escritorio y hoja que sube desde abajo
  en celular.
- **Transporte:** la ruta se resalta al tocarla; seguir al cursor parecía que se prendían
  rutas al azar.
- **Foto de perfil** para ver quién está conectado a una sesión.
- **Mapa completo fuera de /mapa:** la leyenda es lo que se ve en el plano; la descarga de
  datos baja lo de la zona completo, aunque esté apagado; "Descargar" va en la cabecera de
  la hoja.
- **`/buscador`** con la zona común solo por estado, municipio o metrópoli: todo lo del
  buscador va por municipio.
- **Escala propia solo en Servicios:** Riesgos y Transporte no pintan un número.
- **Zonas fijas en la URL**, consultadas al abrir el enlace.

## Qué se hizo

- **Transporte** (`8146d46`): resalte al clic, se quita al tocar fuera. El clic en el
  plano busca en un cuadro de 5 px si el punto exacto no toca nada (`clics` de
  `plano.js`): una ruta de 2 px casi no se atinaba.
- **IBM Plex y papeles lisos** (`b7e0f44`): `--sans`, `--cond` y `--mano` en Plex; las
  tipografías nuevas servidas por Mapo como las demás; la lámina técnica también en Plex
  (las demás siguen como opción de la infografía). Fuera `.pegado::before/::after` y los
  motivos con bandas; quedan la cuadrícula (urbanismo) y los renglones (demografía), más
  tenues.
- **Cinta en columna** (`bc22bb1`): 400 px a la izquierda, bajo el membrete, con su
  scroll; el plano se recorre a su lado (`:has()`), MapLibre se reacomoda con un
  `ResizeObserver` y el encuadre se mide desde la caja del plano. En celular, hoja con asa
  (`hoja.js`, `data-hoja` en `<html>`: asomada, mitad, completa); acostado, columna a la
  izquierda sin asa.
- **Foto de perfil y caras** (`a335ca9`, migración `fotos_perfil`): ver
  `../producto/configuracion.md` y `../producto/marcas.md`.
- **Menú de rubros en el giro de `/mapa`** (`ac21650`): el del buscador pasa a
  `MapoWeb.MenuRubros` y lo usan el Área por negocio y la meta de sucursal.
- **Cruce sin columna vacía** (`40fd4b3`): `.equipo` con un solo papel va en una columna
  (arrastre de la 16; vale también para distancia y ráster).
- **Escala propia en "Tus datos"** (`cecba5b`): una capa propia pintada por columna lleva el
  mismo control de paleta, método y clases que el censo; se repinta sin pedir datos y se
  queda al cambiar de columna o de fechas (arrastre de la 29e).
- **Mapa completo y datos en `/riesgos`, `/accesibilidad` y `/logistica`** (`0b25462`): el
  diálogo pasa a `MapoWeb.Descarga` con `data-plano`; cada plano expone `laminaMapo`
  (`leyenda`, `tablas`, `marcas`, `zona`) y cada vista responde `lamina` con lugar,
  fuentes por capa y notas de método. En logística las paradas, que son marcadores HTML,
  van encima de la foto como marcas con la tinta de su ruta. Ver `../producto/mapa-completo.md`
  y `../producto/descargas.md`.
- **`/buscador` con la zona común** (`98206b6`): el selector (con `tipos`) va en el membrete;
  la zona da el estado y llena el hueco de municipios, y el hueco la mueve de vuelta. El
  enlace lleva `zona=` cuando no es un estado entero; los de solo `?q=` abren igual. Ver
  `../producto/zona.md`, "En /buscador".
- **Escala de Servicios, 3x3 oscuro y fijas en la URL** (`61a340d`): los minutos llevan el
  control del censo (por omisión, cortes en la mitad, el umbral y el doble: se ve igual);
  el 3x3 en oscuro refleja la luminosidad en OKLab (baja-baja a unos 2:1 contra el fondo);
  `fijas=clave~clave` en `/riesgos` y `/accesibilidad`. La cinta alta con dos indicadores ya
  no era problema: en columna mide de 687 a 715 px contra 610 visibles y se recorre sin
  tapar el plano.
- **Arrastres que ya estaban resueltos sin tachar:** las fichas se recorren para quedar
  visibles (`alcanzar`, 29a) y los nombres del mapa base van encima de los datos.
- **`steps.md` limpio:** solo presente y pendientes; la versión con todas las sesiones
  quedó en `private/` (fuera del repo).

- **Pasada de capturas** (`diseno29.js`): todas las pantallas en los tres tamaños y los dos
  modos, ahora también equipo, sesión, datos, cruce, cuatro apartados de configuración, y
  portada y entrada sin sesión (los ids salen de la cuenta). Salieron seis propuestas (pantallas
  sin plano más anchas, sin el correo en rojo del membrete, un solo modo oscuro, encuadre de
  `/sesiones/:id`, membrete más bajo acostado y detalles de perfil y logística); Remi revisó
  las capturas, le gusta el diseño como está y las descartó: eran muchas y se parecían
  entre sí. `capturas.sh` pasa `MAPO_CORE_URL`, para que `subir.js`
  corra en Pixilate (`http://mapo_core:8010`).

## Bugs reales

- El pie de la lámina encimaba "Notas de método" con la raya de los créditos cuando la
  segunda columna seguía una sección de la primera: su alto no contaba el hueco del
  nombre de la sección. Pasaba también en `/mapa`.
- En celular, una zona de nombre largo ("Zona metropolitana de Guadalajara") partía el
  membrete en dos renglones y tapaba la hoja: el membrete mide `--alto-cabecera` fijo.
  Ahora va en un renglón con el nombre cortado (completo en su `title`).
- Las fijas de un enlace se escribían en el orden en que llegaban, no en el del enlace.

- La utilidad `w-full` de Tailwind le ganaba a la regla que encoge el plano (las reglas
  de Mapo viven en `@layer components`): el plano se corría 440 px sin encogerse y su
  centro quedaba fuera de la vista. Se quitó `w-full`; en una columna flex se estira solo.
- El evento con los datos llega antes de que la cinta abra: el encuadre se calculaba con
  el plano ancho. Ahora, si el plano cambia de tamaño hasta 2 s después de encuadrar, se
  vuelve a encuadrar; si no, lo que se ve se queda en su lugar de la pantalla.
- Ese `panBy` cortaba el encuadre animado a la zona elegida (el plano se quedaba en todo
  México): no se hace mientras el plano se mueve, y el encuadre de la zona también cuenta.
- En columna, `flex-basis: 100%` (antes "renglón propio" de la ficha de vivienda y de la
  cita) se volvía altura completa, y `align-self: center` dejaba la raya de la cita del
  ancho del enlace.

## Hallazgos sin arreglo

- **`Failed to fetch` de MapLibre en las capturas** (`errores29.js`): en la primera carga, con
  la caché vacía, `/perfil` y `/accesibilidad` encuadran apenas llegan los datos y los
  pedazos del mapa base que ya no hacen falta se cancelan (`net::ERR_ABORTED` en
  `mexico.pmtiles`); a veces MapLibre lo imprime como error. No se vuelven a pedir porque el
  encuadre nuevo no los usa, y el plano queda completo. No se silencia: un manejador que
  ignore `Failed to fetch` escondería también una falla de red de verdad.

## Validación

- `mix precommit` con 578 pruebas y `pytest` verdes en cada tramo; 590 al cerrar los
  tramos de mapa completo, buscador y arrastres.
- Capturas de la lámina, el diálogo y las descargas en las tres vistas (`lamina29.js`: PNG
  carta, GeoPackage y CSV), del buscador con la zona (`buscador29.js`) y de los arrastres
  (`arrastres29.js`), en los tres tamaños.
- Capturas en escritorio, celular y acostado (`scripts/capturas/diseno29.js` y
  `caras29.js`, con dos cuentas del mismo equipo que suben su foto desde la interfaz).
