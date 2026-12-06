# Sesión 35: estudio de caminabilidad y ambiente por manzana

Pedida por Remi el 2026-12-04: primero estudiar con datos reales cómo sacar caminabilidad,
sol, sombra, viento, vistas y ruido por manzana o AGEB, sin construir. Hecha el 2026-12-06
en Pixilate, sobre la ZMG. Resultados y método en `../producto/caminabilidad.md`; scripts en
`scripts/caminabilidad/` (`estudio.py` y `sombra.py`).

## Lo que se encontró

- **Entorno Urbano 2020 por frente de manzana existe para todo lo urbano del país** y no está
  en "Datos abiertos" sino en microdatos (`microdatos/ceu/Censo2020_CEU_{abr}_csv.zip`). La
  página del censo arma los enlaces con JavaScript: se sacaron de la API de descarga masiva de
  INEGI después de renderizar la página con el Chromium de las capturas. Empata con 81 % de
  las manzanas de la ZMG (92 % de la gente) y su resumen coincide con el de INEGI.
- **Open Buildings 2.5D Temporal cubre México** con altura a 4 m, en un bucket público. Era la
  fuente que faltaba para la sombra y los edificios en 3D (la sesión 34 midió que Overture no
  la trae). Validada contra OSM: error absoluto mediano de 1.2 m.
- La sombra de edificios por banqueta se calcula en menos de medio segundo por cuadro de
  4 km²; lo caro es leer la altura.
- El viento del Global Wind Atlas (270 m) llega a AGEB, no a manzana.
- Vistas, ruido y radiación solar no se midieron; queda escrito por qué.

## Bugs y tropiezos

- `rasterio` da las reducciones de un GeoTIFF del factor más grueso al más fino: el
  `overview_level=2` que parecía de 3.5 m era de 7 píxeles por mosaico, y todas las manzanas
  salían sin edificios. Se elige el nivel por factor (`_abrir`).
- Solo la mitad de los negocios de DENUE cae dentro de un polígono de manzana: el punto
  queda en la calle. Se asignan a la manzana más cercana a 30 m (99.9 %).
- Los nodos de OSM cuentan varias veces el cruce de una avenida de dos cuerpos; juntarlos a
  12 m baja la mediana de cruces por km² 9 %.
- La base de producción no se consultó: las manzanas se bajaron de la misma API de INEGI que
  usa `manzanas.py`.
