# Tablas ligadas al plano

Una tabla de zonas y su plano dicen lo mismo: lo que se elige en uno se ve en el
otro. La usan:

| Tabla | Renglones | En el enlace |
|---|---|---|
| Zonas candidatas, en `/buscador` y `/mapa` (`buscador.md`) | Los AGEB que cumplen | `ocultas`; en `/mapa`, `c_ocultas` |
| Meta y cruce de dos mapas, en `/mapa` (`metas.md`) | Los AGEB y localidades que cumplen | `meta_ocultas`, `meta_orden` |
| Riesgos y Servicios como matriz, en `/mapa` (`vista-riesgos.md`, `accesibilidad.md`) | Los municipios de la zona | `ocultos` |

Las zonas parecidas de `/perfil` no tienen plano al lado: llevan a `/mapa`, una por una o
todas juntas (`perfil.md`).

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

## Lugares de una meta

Debajo de los criterios: un renglón por lugar que cumple, con su gente y su cifra en cada
criterio prendido. Se listan los 20 con más gente; tocar un encabezado ordena por esa
columna. El plano lleva todos, también los que no se sabe si cumplen.

## Municipios de Riesgos y de Servicios

- Solo con varios municipios. Los elegibles son los de la zona; las zonas fijas son de fuera y
  conservan su "Quitar".
- **Elegir** contorna el municipio, sin rellenarlo, para no tapar lo que hay dentro. Tocar un
  punto que abre ficha elige su municipio pero no lo suelta: recorrer puntos no prende y apaga
  el renglón.
- **Ocultar** lo tapa con papel en el plano y en los mapas chicos, porque un peligro no dice de
  qué municipio es. Con "Oculto" abierto, el papel se aclara.
- **Las cifras de toda la zona lo siguen contando**, y la pantalla lo dice.
- **Al descargar**, un punto sale o no según dónde cae, y un AGEB según su clave. Los polígonos
  que cruzan municipios (un acuífero) se quedan.
- En "Lista" y "Mapas" lo oculto sigue oculto, pero no hay renglones que elegir.

## Cómo está hecho

- `MapoWeb.TablaLigada`: el estado (elegidas, ocultas, traídas del plano) y cómo se
  parten las filas. No sabe de zonas ni de LiveView, para usarlo en otras tablas.
- `BuscadorLive.Candidatas`: los eventos (`tabla_elegir`, `tabla_ocultar`...), que se
  enganchan con `attach_hook`. Cada vista le pasa a `montar/2` lo que cambia en ella.
- `TablaLigadaPartes`: "Ocultar", el conteo y la lista de "Oculto", iguales en todas.
- `MapaLive.TablaMeta` (eventos `meta_tabla_*`) y `meta_plano.js`; `MapaLive.Municipios`
  (eventos `muni_*`) y `municipios_plano.js`, que dibuja con los límites que la tabla ya había
  mandado a los mapas chicos.
- `zonas_plano.js`: la capa de las zonas candidatas. `capa_zonas` lleva las candidatas una vez y
  `zonas_estado` solo las claves elegidas y ocultas en cada cambio.
- Casillas de verdad, con teclado y lector de pantalla. Al ocultar, el foco va al
  conteo, que se anuncia.
- Revisión en navegador: `scripts/capturas/tabla59.js`, `zonas59.js`,
  `tabla59e.js` (meta y municipios) y `similares59e.js`.
