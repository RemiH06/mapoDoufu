# Sesión 55: destinos del estado vecino en la accesibilidad

Hecha el 2026-12-10. Método en `../producto/accesibilidad.md`, "Cómo se calcula".

## El problema

Cada estado se calculaba solo con sus destinos: un lugar en la orilla contaba su centro de
salud, su escuela o su súper más cercano del mismo estado aunque hubiera uno más cerca del
otro lado. Las orillas salían más lejos de lo que están.

## Lo que se hizo

- **`accesibilidad_destinos.py`** (nuevo): de dónde salen los destinos (CLUES, DENUE, SEP,
  GTFS, estaciones), sacado de `accesibilidad.py`, que pasaba de las 500 líneas y no podía
  crecer. Ahí vive `con_vecinos`: los destinos del estado más los de cada estado que toca su
  caja con 0.15° de margen y caen dentro de ella. Es la caja del OSRM a pie de cada estado
  (`scripts/osrm/accesibilidad_estados.sh`), así que a pie tienen calles; en auto, el OSRM
  es del país.
- **Mismas reglas para el vecino:** cada uno pasa por `destinos` con su propio estado (el
  CLUES a 1 km de su municipio, la escuela dentro de su estado); sus descartes los avisa su
  propia carga.
- **Sin destinos propios no se calcula:** si el estado no registra el servicio (sin GTFS, sin
  un sistema de transporte masivo que entre), los del vecino no bastan; si no, Morelos saldría
  "lejos de una estación" solo con el Metro de la Ciudad de México.
- **Conteos:** `accesibilidad_cargas.destinos` y "en el estado" siguen contando solo los
  propios. Los de la orilla se guardan en `accesibilidad_destinos` con cada estado que los usa;
  la consulta por zona los da una vez. El método de cada servicio lo dice.
- Sin tabla, columna ni migración nueva.

## Con datos reales

En la base de pruebas, candidatos propios más vecinos: Jalisco, centro de salud 623 + 889,
hospital público 76 + 121, primaria 3,842 + 6,194; Ciudad de México, primaria 1,393 + 2,384;
Morelos, paradas de GTFS 16 + 20,185 (solo cuentan en sus municipios con paradas propias). La
caja de un estado abarca mucho de los de alrededor; cada lugar se queda con sus 10 más
cercanos en línea recta, así que el costo casi no cambia.
