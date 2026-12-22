# Sesión 62c, etapas D y E: las otras 2,825 localidades (2026-12-21)

Calor, dosel, altura, sombra y 3D llegan a todas las localidades con AGEB urbanas fuera de las
metrópolis: 766 de 5 a 15 mil habitantes (6.2 millones de personas) y 2,059 de menos de 5 mil (5.1
millones). Con las 92 metrópolis y las 311 de antes, la cobertura es la de toda la gente que vive en
AGEB urbanas. 336,138 manzanas más, 1,787,805 en total. Antes: `2026-12-localidades-311.md`.

## Cómo fue

- Misma cadena y misma lista (`lugares.csv`, ahora con las 3,136 localidades y `GENTE_MIN = 1`), cada
  localidad un lugar con su clave de INEGI de 9 dígitos. Las filas de antes no se movieron.
- En Pixilate, sin GPU, con tope de 3 GB y prioridad baja, en dos tandas seguidas: la de 5 a 15 mil
  (unas 22 h, lo estimado) y la de menos de 5 mil (unas 71 h de reloj con los cortes; se estimaron 50).
  La mediana por localidad fue de 94 s; la más lenta, 23 min. Suman unas 84 h de trabajo.
- Dos cortes: Debian se reinició el 2026-12-19 a las 13:26 y Pixilate el 2026-12-21 a las 4:46. Se relanzó
  la misma orden y retomó lo que faltaba, sin rehacer nada.
- Fallas: 32 localidades, todas al descargar: 22 por el USGS (no respondió tres veces seguidas), 9 por
  cortes de red al bajar el dosel y una por Overture. Se reintentaron al final y salieron.
- Mismas versiones que antes: Overture `2026-11-18.0`, Open Buildings 2023, CHMv2 y Landsat de marzo a
  mayo de 2025.
- Respaldo de producción antes de cargar (2.9 GB, `mapo_prod-20261221-1957.dump`). Los archivos anteriores
  quedan en `~/srv/mapo-estudios/metropolis/antes62de/`.

## Validación

- Las 1,451,667 manzanas que ya estaban salen idénticas en las tres tablas, y ninguna repetida
  (comparadas con `sort` y `comm`: en Python se queda sin memoria).
- En pruebas y luego en producción: Cihuatlán (con Melaque, Jaluco y Barra de Navidad) en plano y 3D, sin
  errores de consola. "Ver cuáles" da 92 metrópolis y 3,136 localidades por estado.
- Tiempos en producción: la capa de Guadalajara (8.4 MB) tarda 2.3 a 3 s y la de Cihuatlán (0.6 MB), 1 s.
  Dependen del tamaño de la zona, no del de las tablas, porque las consultas buscan por manzana.
- Tres tablas y tres mosaicos: los CSV pasan de 335 a 415 MB y los mosaicos, de 3.0 a 3.9 GB.

## Lo que quedó sin dato

De las 2,825: 8 con temperatura en menos de la mitad de sus manzanas (hueco del producto del USGS), 26
donde CHMv2 ve a menos del 10 % de la gente (sin copa) y 25 donde Open Buildings ve menos de la mitad de
los edificios. Salen como "sin dato".

## Lo que queda fuera

Lo rural disperso: sin AGEB urbana, la fuente de 4 m y el entorno del censo casi no dicen nada.
