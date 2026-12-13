# Mapas guardados

"Guardar en mapa", en `/buscador` y `/mapa`, guarda lo que hay puesto con un nombre para
abrirlo otro día o seguirlo. La lista está en `/mapas` ("Guardados" en el membrete).

## Qué se guarda

**Parámetros, no resultados.** Lo mismo que lleva el enlace de la vista (`citar.md`): zona,
acetatos con sus opciones, pregunta, criterios. Al abrir se calcula con los datos del día.

- **Lo oculto va completo**, aunque no quepa en el enlace (`tablas.md`). Ahí el enlace dice
  `ocultas=mapa` (`c_ocultas` en `/mapa`) y la vista lo lee del mapa guardado.
- **La fecha de carga de las fuentes** se anota al guardar. Al abrir se compara y, si alguna
  se recargó, se dice cuál y de qué fecha a qué fecha. Solo las que tienen fecha de carga en
  Mapo (`Mapo.Mapas.Versiones`): de riesgos, servicios y transporte no se dice nada.
- **No se guardan** "Tus datos" (son del equipo, y se avisa), el orden de la pila ni el color
  de las rutas, igual que en el enlace.

## Guardar

- Nada se guarda solo. "Guardar los cambios" reescribe el mapa abierto; "Guardar copia" hace
  otro. Mientras haya diferencias dice "con cambios sin guardar"; abrir otra cinta no cuenta.
- El enlace lleva `mapa=ID` mientras está abierto. La cita no lo lleva: solo lo abre quien
  tiene el mapa.
- Hasta 200 por cuenta y 100 KB cada uno.

## Quién lo ve

Es de quien lo guarda. Puede compartirlo con un equipo: lo abren y lo copian, pero solo quien
lo guardó lo cambia, lo renombra o lo borra. Si sale del equipo, se deja de compartir; si se
borra el equipo, el mapa se queda con su dueño. Uno que no se puede ver responde igual que uno
que no existe. Sin cuenta no se guarda.

Van en "Descargar mis datos" y se borran con la cuenta (`configuracion.md`).

## Del buscador al mapa

Un mapa guardado se abre en la vista donde se hizo. Para seguir en `/mapa` una respuesta del
buscador, "Seguir en el mapa" la abre ahí con los mismos criterios (`buscador.md`), y se guarda
como otro mapa.

## Cómo está hecho

- `Mapo.Mapas` y la tabla `mapas` (`params` y `versiones` en JSON; `origenes`, de qué mapas
  salió una copia y cuándo se habían guardado).
- `MapoWeb.GuardarMapa`: el papel (un `popover`) y `montar/2`, que engancha a la vista el
  mapa de `?mapa=ID`. Los parámetros los arma el servidor, no el navegador, y al abrir pasan
  por la misma validación que cualquier enlace.
- Revisión en navegador: `scripts/capturas/guardar59.js` y `zonas59.js`.
