# Sesión 53: la noche con el alumbrado del censo

Hecha el 2026-12-09. Con "Edificios en 3D" prendido, el botón "Noche" apaga el sol, oscurece
el plano y enciende cada frente de calle si el censo de 2020 vio alumbrado en su calle, de
cualquier lado. Método y cifras en `../producto/caminabilidad.md`, "Noche con el alumbrado
(sesión 53)".

## Lo que se hizo

- `scripts/caminabilidad/calles.py --paso lineas`: las líneas de los frentes de calle del Marco
  Geoestadístico 2020 en los municipios de las trece metrópolis, con el alumbrado de su calle
  (`SALIDA/CIUDAD/alumbrado.geojsonl`); `--paso teselas` arma `alumbrado.pmtiles` (93 MB) con
  el tippecanoe de `edificios.py`. El alumbrado de la calle sale de la misma función que el de
  `--paso frentes`.
- `MapaLive.Noche3d` (nuevo): la leyenda de la noche y el evento `noche_3d`. En la barra de la
  hora, "Noche" y "Volver al día"; de noche la barra se apaga y dice "noche", y "Recorrer el
  día" no sale. `noche=1` en el enlace; quitar el 3D apaga la noche.
- `edificios_3d.js`: el velo, el halo y las calles (encendidas, apagadas y sin dato,
  punteadas) debajo de los edificios; edificios y copas en tonos oscuros, luz de luna y sin
  sombra de Three.js; la temperatura y el viento de las 22 h.
- La cita y la ficha de la lámina suman al censo y al Marco de noche.
- `/mosaicos/alumbrado.pmtiles` en el `Plug.Static` del plano; ya está en `~/srv/mapo-plano`
  de Pixilate, que comparten pruebas y producción.
- `scripts/capturas/noche53.js`.

## Decisiones

- La noche es un botón y no una hora de la barra: la barra va de la salida a la puesta del sol
  y la noche no tiene sol que mover. El clima es el de las 22 h.
- Se dibuja cada frente de manzana, no el eje de la calle: una calle con alumbrado sale con sus
  dos orillas encendidas, y un lado sin dato se ve punteado sin apagar al de enfrente.
- Los valores iniciales del 3D pasaron a `Edificios3d.inicial/1` y la cinta recibe viento y
  noche juntos (`extras`): `index.ex` está en su tope de tamaño.

## Pruebas

- `mix precommit`: 663 pruebas, 0 fallas (una nueva en `calle_test.exs`: la noche, su enlace,
  su cita y que se apaga con el 3D).
- Capturas en Pixilate (`scripts/capturas/noche53.js`), Guadalajara en escritorio, celular y
  acostado, claro y oscuro: `alumbrado.pmtiles` responde 206, la barra se apaga, el enlace
  queda en `noche=1` y "Volver al día" regresa la sombra. La primera corrida dejó los edificios
  en su lavanda de día (no parecía de noche): se oscurecieron antes de cerrar. En la segunda,
  una vista (escritorio oscuro) dio un `Error` de consola sin texto que no salió en la primera.
- Desplegada el 2026-12-09 (`ec0b3ea`) y revisada en producción con el mismo script: las
  seis vistas sin errores de página ni de consola, `alumbrado.pmtiles` en 206.
