# Tablas ligadas al plano

Una tabla de zonas y su plano dicen lo mismo: lo que se elige en uno se ve en el
otro. Hoy la usan las zonas candidatas, en `/buscador` y en el acetato de `/mapa`
(`buscador.md`).

## Elegir

- **En la tabla**, con la casilla del renglón. La zona se rellena en el plano con
  borde grueso, y si no está a la vista el plano va a ella sin cambiar la escala.
- **En el plano**, tocando la zona. Su renglón se marca y queda a la vista. Si no
  estaba entre las 20 que se listan, se trae en el lugar que le toca, y se queda
  aunque se suelte, para que la tabla no salte.
- La casilla del encabezado elige todas las de la lista.

Lo elegido es pasajero: no se guarda ni va en el enlace.

## Ocultar

Nada se oculta solo. Lo elegido se quita con "Ocultar", de la tabla y del plano, y
sube la siguiente zona. No se borra: sale en "Oculto", que al desplegarse dice qué
hay y lo dibuja tenue y punteado en el plano, sin regresarlo. "Mostrar" lo regresa.

- **Los conteos lo dicen aparte** ("78 de 540 AGEB cumplen los dos criterios, 3
  ocultas"). Ocultar no cambia medianas, umbrales ni descartes.
- **Se conserva al mover un criterio.** Una zona oculta que deja de cumplir sigue en
  "Oculto", con esa nota. Con otra pregunta se empieza de cero.
- **Va en el enlace** hasta 30 zonas (13 caracteres cada una). Con más, la pantalla
  dice que el enlace no lo lleva y que se guarde en un mapa (`mapas-guardados.md`).

- **No se descarga.** Los archivos van sin lo oculto y dicen cuántos renglones faltan.
  Con "Incluir lo oculto" en "Descargar", van todos, con una columna `oculta`.

## Cómo está hecho

- `MapoWeb.TablaLigada`: el estado (elegidas, ocultas, traídas del plano) y cómo se
  parten las filas. No sabe de zonas ni de LiveView, para usarlo en otras tablas.
- `BuscadorLive.Candidatas`: los eventos (`tabla_elegir`, `tabla_ocultar`...), que se
  enganchan con `attach_hook`. Cada vista le pasa a `montar/2` lo que cambia en ella.
- `zonas_plano.js`: la capa. `capa_zonas` lleva las candidatas una vez y
  `zonas_estado` solo las claves elegidas y ocultas en cada cambio.
- Casillas de verdad, con teclado y lector de pantalla. Al ocultar, el foco va al
  conteo, que se anuncia.
- Revisión en navegador: `scripts/capturas/tabla59.js` y `zonas59.js`.
