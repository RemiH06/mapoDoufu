# Pulido final de diseño (noviembre 2026, sesión 29)

Lo que hacía que Mapo se sintiera hecho con plantilla, y los arrastres de diseño que
dejaron las sesiones 16 a 29m. Sigue abierta: lo pendiente está en `steps.md`.
Tramos 1 a 5, el menú de rubros, el cruce y la escala de "Tus datos" desplegados el
2026-11-30 (`9cdd73e`; revertir: `deploy-20261130b` para antes de los dos últimos, o
`deploy-20261130` y el respaldo `mapo_prod-20261130-0346.dump`, por la migración
`fotos_perfil`).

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

## Qué se hizo

- **Transporte** (`9cf34da`): resalte al clic, se quita al tocar fuera. El clic en el
  plano busca en un cuadro de 5 px si el punto exacto no toca nada (`clics` de
  `plano.js`): una ruta de 2 px casi no se atinaba.
- **IBM Plex y papeles lisos** (`a5a35ce`): `--sans`, `--cond` y `--mano` en Plex; las
  tipografías nuevas servidas por Mapo como las demás; la lámina técnica también en Plex
  (las demás siguen como opción de la infografía). Fuera `.pegado::before/::after` y los
  motivos con bandas; quedan la cuadrícula (urbanismo) y los renglones (demografía), más
  tenues.
- **Cinta en columna** (`298befe`): 400 px a la izquierda, bajo el membrete, con su
  scroll; el plano se recorre a su lado (`:has()`), MapLibre se reacomoda con un
  `ResizeObserver` y el encuadre se mide desde la caja del plano. En celular, hoja con asa
  (`hoja.js`, `data-hoja` en `<html>`: asomada, mitad, completa); acostado, columna a la
  izquierda sin asa.
- **Foto de perfil y caras** (`aa0c3a0`, migración `fotos_perfil`): ver
  `../producto/configuracion.md` y `../producto/marcas.md`.
- **Menú de rubros en el giro de `/mapa`** (`913224b`): el del buscador pasa a
  `MapoWeb.MenuRubros` y lo usan el Área por negocio y la meta de sucursal.
- **Cruce sin columna vacía** (`71999e6`): `.equipo` con un solo papel va en una columna
  (arrastre de la 16; vale también para distancia y ráster).
- **Escala propia en "Tus datos"** (`9cdd73e`): una capa propia pintada por columna lleva el
  mismo control de paleta, método y clases que el censo; se repinta sin pedir datos y se
  queda al cambiar de columna o de fechas (arrastre de la 29e).
- **Arrastres que ya estaban resueltos sin tachar:** las fichas se recorren para quedar
  visibles (`alcanzar`, 29a) y los nombres del mapa base van encima de los datos.
- **`steps.md` limpio:** solo presente y pendientes; la versión con todas las sesiones
  quedó en `private/` (fuera del repo).

## Bugs reales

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

## Validación

- `mix precommit` con 578 pruebas y `pytest` verdes en cada tramo.
- Capturas en escritorio, celular y acostado (`scripts/capturas/diseno29.js` y
  `caras29.js`, con dos cuentas del mismo equipo que suben su foto desde la interfaz).
