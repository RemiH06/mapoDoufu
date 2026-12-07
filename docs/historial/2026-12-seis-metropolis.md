# Sesión 38: seis metrópolis más

Hecha el 2026-12-07. Calor, dosel, altura y sombra de edificios por manzana, y edificios en
3D, en Querétaro, Tijuana, Juárez, San Luis Potosí, Toluca y Aguascalientes, además de las
siete de la sesión 37. Detalle y cifras en `../producto/caminabilidad.md` ("Seis metrópolis
más").

Desplegada el 2026-12-07 (`ba7332f`) y cargada en producción ese día: 567,775 manzanas de
calor y dosel (6 s) y de sombra (10 s); `edificios.pmtiles` de trece ciudades (763 MB) en el
plano. En producción, la sombra de Tijuana da 24,919 manzanas con dato y 2,097 sin franja.

## Lo que se hizo

- Las seis en `CIUDADES` de `scripts/ambiental/ciudades.py`, `ambiente_manzanas.py` y
  `edificios.py`, con su zona UTM; Tijuana y Juárez con su huso horario (cambian en verano).
- `ciudades.sh` (rásteres), `ambiente_manzanas.py` y los pasos `mosaicos`, `sombra` y
  `overture` de `edificios.py` en Pixilate, en cadena, solos y con tope de 3 GB: una hora y
  media en total. Nadie más corría en la VM y no se acercó al límite.
- Los CSV de las trece juntos en los crudos (567,775 manzanas) y `edificios.pmtiles` rehecho
  con las trece (763 MB).
- Los textos de la pantalla dicen trece metrópolis y la libreta las nombra.

## Validación

- Las claves de las 138,036 manzanas nuevas casan al 100 % con las de la base de Mapo.
- Edificios en 3D de Tijuana revisados en navegador. La base de pruebas solo tiene las
  manzanas de Jalisco, así que la sombra de las nuevas se revisó por sus cifras y no en
  pantalla de pruebas.
