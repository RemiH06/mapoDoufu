# Sesión 56: viajes puerta a puerta (2026-12-10 y 11)

Acordada el 2026-12-10: medir si r5 u OpenTripPlanner caben en Pixilate con los GTFS y, si
sí, el modo "en transporte público" en la accesibilidad. Revisar también la silla de ruedas
de los GTFS, las ciclovías y el piso táctil de OSM, y los minutos a la parada en el precio
estimado.

## Lo hecho

- **Medición de r5** en Pixilate con datos reales (lugares y destinos de producción, el
  `pie.osm.pbf` de cada estado y sus GTFS), en un contenedor con tope de 6 GB. Cabe: Jalisco
  entero en 24 minutos y la CDMX en 35, con pico de 4.8 GiB. Detalle y cifras en
  `../producto/accesibilidad.md`, "En transporte público".
- **OpenTripPlanner, no.** Sirve para planear un viaje a la vez como servidor residente; la
  accesibilidad necesita matrices de muchos a muchos una vez por estado, que es lo de R5.
- **Modo `tp`** en la tabla y el acetato de Servicios: `transporte_r5.py` (el GTFS de un día),
  `accesibilidad_tp.py` y `cli accesibilidad-tp preparar|cargar` (`cli_tp.py`), y
  `scripts/r5/` (imagen con Java, `calcular.py` y `accesibilidad_tp.sh`). El tiempo es el
  menor entre r5 y el tiempo a pie ya guardado, y de r5 solo cuenta lo que gana a pie con el
  mismo r5: la primera carga (`0c4f204`, Aguascalientes) contaba como transporte a quien solo
  caminaba, por el minuto que la calle de r5 sale más rápida que la del OSRM.
- **Sin los feeds de frecuencia de relleno** (Toluca, Uruapan, Oaxaca de Juárez, Salina Cruz
  y Cabo San Lucas): la segunda carga (`e3a3241`) los usaba y Oaxaca daba la primaria "en
  transporte" en el 38 % de los lugares. Baja California Sur, cuyo único feed es de relleno,
  queda sin el modo.
- **Lotes de 100 lugares:** en la carga, Jalisco se quedó sin memoria a los 1,000 lugares con
  lotes de 500: no Java, sino las matrices de pandas (500 lugares por 28,794 destinos, dos
  veces). Con 100 cabe en 5 GB.
- **Los feeds no comparten fecha** (SEMOVI casi todo en 2025, Metrobús desde mayo de 2026):
  cada uno va con su día de referencia, puesto en un miércoles común.
- **r5 rechazaba SEMOVI y Metrobús** por enteros `0.0`, una agencia que faltaba y una tabla
  vacía: se corrigen en la copia de un día.
- **Paradas:** en una zona con municipios sin GTFS, su gente pasa de "sin ruta" a "sin
  calcular" (el mismo arreglo que el modo nuevo).
- `MapoWeb.Accesibilidad`: el modo y las citas de Servicios salen de `Cotejo` (que bajó de
  582 a 525 líneas).

- **Cargado en producción** el 2026-12-11 en los ocho estados con feed de frecuencias de
  verdad (01, 09, 14, 15, 16, 20, 22 y 31; unas tres horas y media en total, la mayoría de
  Jalisco y la CDMX). Cifras en `../producto/accesibilidad.md`.
- **Revisado en el navegador** en producción (`scripts/capturas/servicios56.js`), en
  escritorio y celular, sin errores de consola. Salieron dos textos: el aviso de una zona sin
  GTFS no decía por qué no se calcula, y la tabla decía "por calle, sin tráfico" también en
  transporte.

## Lo revisado y descartado

- **Silla de ruedas de los GTFS.** Solo SEMOVI distingue parada por parada (1,188
  accesibles, 3,401 no y 6,773 sin dato). Va y Ven marca todas sus 3,267 paradas y 50,899
  viajes como accesibles; Zamora, Huatulco y Salina Cruz, todos sus viajes como no
  accesibles; Metrobús, todas sus paradas sin dato. Un mismo valor en todo el feed es el
  relleno de quien lo hizo, no una medición: no se carga como servicio.
- **Piso táctil de OSM.** Jalisco: 134 elementos con `tactile_paving` (38 "yes") contra unos
  10,300 cruces; la CDMX: 1,318 (291 "yes") contra unos 13,600. Con 1 a 10 % de cobertura,
  un cruce sin etiqueta no dice nada: no entra.
- **Ciclovías de OSM.** El censo ya da la ciclovía de cada frente de manzana
  (`../producto/caminabilidad.md`); OSM sería otra fuente que no cubre lo mismo.

## Lo que quedó

- Los minutos a la parada en el precio estimado: medidos el 2026-12-12 y descartados, no
  mejoran el modelo (`../producto/precio-estimado.md`).
