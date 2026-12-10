# Sesión 55: destinos del estado vecino en la accesibilidad

Hecha el 2026-12-10, desplegada en `9caccce` y recalculada en producción (los 32 estados,
a pie y en auto). Método en `../producto/accesibilidad.md`, "Cómo se calcula".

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

## En producción

Recalculada la tarde del 2026-12-10 con los grafos a pie ya hechos: unos 50 minutos. Un apagón
reinició Pixilate a las 16:14 con Nuevo León en curso; se retomó del 19 al
32 y Nuevo León se corrió solo, porque el `osrm_pie` que volvió con el reinicio impedía
levantar el suyo. Si pasa otra vez: `docker compose ... --profile calculo rm -sf osrm_pie`
antes de relanzar. Al final, las 536 cargas (32 estados, cada servicio y modo) tenían fecha
del día.

Contra los minutos de antes (guardados aparte): lugares que quedan más cerca y su gente
(`POBTOT` del lugar, no el grupo del servicio), y la que pasa de más de 15 minutos a 15 o
menos.

| Servicio | Modo | Lugares más cerca | Personas | Cruzan los 15 min |
|---|---|---|---|---|
| Centro de salud | pie | 7,048 | 1,378,048 | 114,710 |
| Clínica del IMSS | auto | 12,351 | 4,414,357 | 618,553 |
| Hospital público | pie | 14,574 | 3,870,570 | 48,830 |
| Hospital público | auto | 13,809 | 3,636,906 | 382,323 |
| Bachillerato | pie | 5,304 | 1,146,239 | 165,553 |
| Primaria | pie | 1,774 | 162,472 | 30,236 |
| Supermercado | pie | 17,251 | 4,054,787 | 150,458 |
| Estación de transporte masivo | pie | 1,587 | 2,776,294 | 163,181 |
| Parada de GTFS | pie | 428 | 1,323,749 | 184,068 |

- El Estado de México es el que más cambia: 153,159 personas quedan a 15 minutos o menos a
  pie de una estación (el Metro de la Ciudad de México) y 184,068 de una parada de GTFS.
- Lugares que antes no tenían ruta y ahora sí (el más cercano estaba del otro lado de un
  corte de OSM): 34,428 personas para el súper a pie y 20,905 para el hospital a pie.
- **Lugares más lejos que antes:** pocos (de 53 a 1,764 según el servicio, de 247,715). Son
  los 10 más cercanos en línea recta: uno del vecino desplaza de la lista a uno propio que por
  calle estaba más cerca. En el súper se suma la recarga de DENUE del 2026-12-07, posterior al
  cálculo anterior. Si pesa, subir `VECINOS`.
