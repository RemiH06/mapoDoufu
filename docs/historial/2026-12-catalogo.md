# Sesión 48: el catálogo en /datos, con tabla de fuentes y de capas

Hecha el 2026-12-09. Qué se ve y cómo se lee, en `../producto/datos.md`, "Tres formas de leer
el catálogo" y "Colores e íconos".

## Por qué

Es el primer paso de la charola con "Añadir capa": antes de decidir si el catálogo de capas va
por acetato o por peligro y servicio, hacía falta verlo entero en la página. Y la hoja de
`/datos` era una lista de 60 renglones con todo abierto, pesada de leer.

## Lo que se hizo

- **Tres pestañas en la hoja:** el lugar, la tabla de fuentes y la tabla de capas, con el filtro
  por tema arriba. La URL guarda `ver` y `tema`.
- **El lugar más ligero:** cada tema es un papel plegable con su tinta e ícono, y cada fuente
  queda plegada en un renglón; al abrirla salen sus botones (pintar el plano, abrir en cada
  vista) y sus capas.
- **Catálogo de capas** (`MapoWeb.Catalogo`): 37 capas en cuatro grupos, con las fuentes del
  catálogo que lee cada una. Las de los acetatos salen de `Usos`; las de cada peligro y
  servicio, de una tabla propia.
- **16 íconos nuevos** en `MapoWeb.Iconos` (Maki y Temaki, CC0), uno por tema y por acetato.
- **CI:** compila los assets (`mix assets.setup`, `tailwind`, `esbuild`).

## Bug: el despliegue de la 47 falló por el JS, no por Pixilate

`luz_3d.js` declaraba `suelo` dos veces (la malla del suelo y, desde `c2464da`, la función que
atenúa su sombra). esbuild no arma `app.js` con eso, así que la imagen de producción no podía
construirse; la CI no lo vio porque `mix test` no compila los assets. Se notó al levantar las
pruebas de esta sesión (`/assets/js/app.js` daba 404). La función se llama ahora
`opacarSuelo` (`7893bdd`) y la CI ya compila el JS. La nota de la 47 que culpaba a Pixilate
apartado era una suposición: el log del CD no quedó a la mano.

## Revisión en producción

Desplegado `aa0e673` (la 47 y la 48 juntas), con la salud bien. La 47, revisada sin cuenta
contra la URL pública (`scripts/capturas/prod48.js`, desde Pixilate) en escritorio, celular
y acostado, claro y oscuro, sin errores de página ni de consola: el "Qué" con una sola
"Sombra en la banqueta" y sus "Sombra de" y "Hora"; la barra de Guadalajara de 6:14 a 19:36
en verano; el sol bajo con la sombra del suelo desvanecida; "Recorrer el día" con la
temperatura que sube con el reloj (20.7 °C a las 7:30, 29.5 °C hacia las 14 h); invierno ya de
noche recortado a la puesta. Contra `127.0.0.1:1865` LiveView no conecta (el origen tiene que
ser el dominio público).

**Bug encontrado:** con una sombra puesta, cuando la barra llegaba a una de las seis marcas,
el acetato se volvía a pedir con la sombra de esa hora y el plano reencuadraba la zona entera:
se salía del zoom 15 y dejaba de verse la sombra de los edificios. Ahora ese cambio de hora
manda `encuadrar: false` (`Calle.poner_calle/3`) y el plano se queda donde está; medido con
`scripts/capturas/zoom48.js` (escala de 200 m antes y después de mover la barra).

`/datos` pide cuenta y en producción no hay una de capturas: se revisó en mapo-pruebas.

## Sombra sin selector de hora (pedido de Remi)

El "Qué" ya no tiene "Hora": con la sombra puesta, la temporada y la barra del 3D salen aunque
el 3D esté apagado, y entonces la barra solo se detiene en 9, 12 y 15 h (las horas con
indicador) y no lleva "Recorrer el día". Cambiar de temporada entre marcas cambia el mes de la
sombra y deja su hora (antes se quedaba en la otra temporada). Al poner la sombra con el 3D
prendido, toma la hora de la barra si es una de las seis, o las 9 h de su temporada. Validado
con `scripts/capturas/sombra48.js` en mapo-pruebas (seis vistas): sin selector, barra de 540 a
900 en pasos de 180 sin 3D y de 375 a 1175 con 3D, `jun_15` al llevarla a las 15 h, `dic_15`
al cambiar a invierno a las 12:30, y el plano en el zoom 15. En la primera corrida, dos
vistas quedaron en las 9 h tras mover la barra justo después de cambiar de temporada; no se
repitió en frío con 3 ni con 10 s de espera.

## Validación

- `mix precommit` con 677 pruebas; tres nuevas en `inventario_live_test.exs` (tabla de
  fuentes, tabla de capas y filtro por tema).
- Capturas en mapo-pruebas (`scripts/capturas/datos48.js`) en escritorio, celular y celular
  acostado, claro y oscuro: Guadalajara con una fuente abierta, Jalisco filtrado por Agua, la
  tabla de fuentes de Jalisco y la de capas de Guadalajara. Sin errores de consola ni scroll
  lateral. De ahí salieron tres arreglos: el nombre largo que se metía bajo el triángulo,
  "Abrir en el mapa" partido en tres renglones y los 13 temas ocupando media pantalla en
  celular (ahora una tira que se desliza).

## Sesión 49: abrir una capa en sus mapas

Revisada en producción la barra de la sombra sin 3D (`scripts/capturas/sombra48.js` contra la
URL pública, desde Pixilate, seis vistas): sin selector de hora, la barra de 540 a 900 en
pasos de 180 sin 3D y de 375 a 1175 con 3D, sin errores. `/datos` sigue sin revisarse en
producción (pide cuenta).

"Abrir en el mapa" en `/datos` ya no abre solo `/mapa`: cada capa lleva la lista de los mapas
que la dibujan (`MapoWeb.Catalogo.mapas/2`) y, si son más de uno, un menú. Qué mapa lee cada
capa: los 10 acetatos propios, solo `/mapa`; Riesgos, también `/riesgos`; Servicios, también
`/accesibilidad`; los 14 peligros y eventos, `/mapa` y `/riesgos?peligro=`; los 11 servicios,
`/mapa` y `/accesibilidad?servicio=`. En la tabla de fuentes, los chips de capas dejaron de ser
enlaces y el menú va por capa. Se decidió abrir y no sumar a la lámina: sumar pide leer la
lámina guardada de `/mapa`, y eso le toca a la charola.

Validado con `mix precommit` (677 pruebas, con casos nuevos en `inventario_live_test.exs`:
enlace directo, menú de un peligro, menú de CLUES y el país sin zona) y
`scripts/capturas/abrir49.js` en mapo-pruebas, seis vistas: los menús y los dos destinos
(`/riesgos?peligro=fuego` con solo los focos de calor en el plano; `/mapa` con el súper a pie).
Hubo un "Error" de consola sin texto, en una vista distinta en cada corrida (escritorio
oscuro y luego claro), al pasar de una página a otra; no se pudo atribuir a `/datos`,
`/riesgos` o `/mapa`, y no se vio nada roto en las capturas.

## Sesión 49: la charola con "Añadir capa"

Remi eligió la granularidad: un renglón por peligro y por servicio (37), no uno por acetato
(12). La charola de `/mapa` ya no muestra los 12 acetatos: trae "Tus marcas", una pestaña por
acetato puesto o con su cinta abierta, y "Añadir capa" al final (película punteada con un
más). Esa pestaña abre una cinta con el catálogo de `MapoWeb.Catalogo` en sus cuatro grupos,
cada capa con su ícono en la tinta de su enfoque, «en el plano» si ya está y «sin dato aquí» o
«en parte» según la cobertura de la zona (`MapaLive.Anadir`).

- Un acetato abre su cinta, como antes su pestaña; si se cierra sin ponerlo, sale de la
  charola.
- Un peligro se suma a los de Riesgos y un servicio cambia el de Servicios (pinta uno a la
  vez); los dos se ponen de una vez y abren su cinta. Sin zona, la cinta queda con el peligro
  marcado y avisa "Elige una zona primero". Sin cuenta cuentan contra el tope de consultas.
- Arrastrar las pestañas manda solo las visibles: ocupan sus lugares en la pila y las demás
  no se mueven. "Más arriba/abajo" cambia con la pestaña vecina visible.
- Los estilos van en `assets/css/anadir.css`; `index.ex` y `mapa.css` no crecieron (prueba de
  tamaño).

Validado con `mix precommit` (680 pruebas: la charola vacía, abrir y cerrar desde "Añadir
capa", el orden parcial, sumar un peligro, el peligro sin zona y el servicio) y
`scripts/capturas/anadir49.js` en mapo-pruebas, seis vistas, sin errores ni scroll lateral:
Guadalajara vacía, el catálogo, focos de calor y sequía sumados a Riesgos y el supermercado en
Servicios. Los scripts de captura viejos que tocan la pestaña de un acetato sin poner ahora
tienen que pasar por `#pestana-anadir` y `#anadir-<capa>`.

## Sesión 49: /riesgos, primera plantilla de /mapa

La vista `/riesgos` pasó a ser "Ver como tabla" del acetato Riesgos (`vista-riesgos.md`). El
botón va en la cinta, bajo las fuentes, y abre la lista, la matriz o los mapas chicos de la zona
de `/mapa`, con la cercanía y el alrededor del acetato. En escritorio la cinta se ensancha hasta
760 px y el plano se recorre (`riesgos.css`).

- Elegir un peligro lo deja solo en el plano poniendo el acetato con él; elegirlo otra vez
  regresa los que había, o quita el acetato si no estaba puesto. Así no se tocó
  `mapa_tecnico.js`, que está en su tope de tamaño.
- Otra zona, "Actualizar" del acetato o un enlace vuelven a consultar, solo si cambió la zona,
  la cercanía o el alrededor. Otra cercanía suelta las zonas fijas, como antes.
- `/riesgos` redirige con sus parámetros traducidos, también los enlaces de antes de la 29b
  (`modo=circulo` con radio en km pasa a `zona=cir:lon,lat,metros`). Sin peligro dibujable,
  el acetato se pone con los cinco de puntos, los que "Abrir en el mapa" mandaba.
- Se borraron `RiesgosLive.Index`, el hook `RiesgosMapa` y sus pruebas; `RiesgosLive.Campos`
  quedó con lo que se lee de un enlace y `RiesgosLive.Resultado` se reusa tal cual.
- Pendiente: la descarga de la tabla (la gente por peligro) y el círculo dibujado en el plano,
  que hoy solo llega por enlace.

Validado con `mix precommit` (664 pruebas; las de `/riesgos` se cambiaron por
`tabla_riesgos_test.exs`: abrir y cerrar, el peligro solo y de regreso, matriz y mapas chicos,
fijas y su enlace, otra cercanía, el alrededor, las citas con el enlace de `/mapa`, los errores
422, 404 y 500 y la redirección) y `scripts/capturas/tabla49.js` en mapo-pruebas, seis vistas,
sin errores ni scroll lateral: un enlace viejo de Guadalajara abre la lista, agua superficial
sola en el plano, la matriz de la metrópoli con Guadalajara fija (9 renglones) y 14 mapas
chicos.

## Sesión 49: /accesibilidad, segunda plantilla

Con el mismo molde, `/accesibilidad` pasó a ser "Ver como tabla" del acetato Servicios
(`accesibilidad.md`), en `MapaLive.TablaServicios`; los bloques, en
`AccesibilidadLive.Resultado`. Se desplegó antes `451e5ca` (Riesgos), aprobado por SSH, y la
redirección de `/riesgos` se probó en producción.

- La tabla no consulta aparte: el acetato ya pedía todos los servicios de la zona con sus
  curvas por municipio; ahora guarda también `agebs` y `lugares`, y al ponerse con la tabla
  abierta manda el plano completo a los mapas chicos (`TablaServicios.recibir`).
- Elegir un servicio lo pone en el acetato, lo que vuelve a pedir la zona: la vista vieja
  guardaba los minutos de todos en el navegador y solo cambiaba el color. Mover los minutos es
  "Actualizar" del acetato.
- Una tabla a la vez: abrir una cierra la otra. `MapaLive.Tablas` reparte `vista`, `ver`,
  `fijar`, `soltar` y `citar`, y las respuestas de mapo_core, a la abierta.
- `/accesibilidad` redirige con `stabla`, el servicio si vale en ese modo, el modo, los minutos y
  las fijas. Se borraron `AccesibilidadLive.Index`, el hook `AccesibilidadMapa`, su leyenda en
  `riesgos.css` y sus pruebas, cambiadas por `tabla_servicios_test.exs`. La cinta de Servicios
  ya no lleva "Todos los servicios de la zona".

Validado con `mix precommit` (660 pruebas) y `scripts/capturas/servicios49.js` en mapo-pruebas,
seis vistas, sin errores ni scroll lateral: un enlace viejo de Guadalajara abre la lista, el
supermercado en el plano, la matriz de la metrópoli con Guadalajara fija (9 renglones) y 11
mapas chicos dibujados.

Después, a pedido de Remi, el menú del membrete dejó de traer "Riesgos" y "Servicios": los dos
están en "Añadir capa" de `/mapa`. `/riesgos` y `/accesibilidad` siguen redirigiendo para los
enlaces guardados y citados.
