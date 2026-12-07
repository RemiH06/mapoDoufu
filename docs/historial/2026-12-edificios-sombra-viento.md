# Sesión 37: edificios en 3D, sombra y viento

Hecha el 2026-12-06. Las opciones 4 y 5 que dejó el estudio de la sesión 35: la altura de
Google Open Buildings 2.5D (2023, a 4 m) para la sombra de los edificios sobre la banqueta
por manzana y para los edificios en 3D, y el viento del Global Wind Atlas por AGEB. Detalle
en `../producto/caminabilidad.md` ("En Mapo (sesión 37)").

Desplegada el 2026-12-06 (`1edd3fa`) y cargada en producción ese día: 429,739 manzanas de
sombra (9 s) y 64,590 de 64,808 AGEB de viento (10 s); `edificios.pmtiles` junto a
`mexico.pmtiles` en la carpeta del plano.

## Lo que se hizo

- `scripts/caminabilidad/edificios.py` con cuatro pasos: `mosaicos` (Open Buildings de las
  siete metrópolis a 4 m), `sombra` (por manzana, junio y diciembre a las 9, 12 y 15 h),
  `overture` (la altura de cada edificio de Overture) y `teselas` (`edificios.pmtiles` con
  tippecanoe).
- Dos tablas (`esquema/11_sombra_viento.sql`) con sus cargas, `sombra` (`sombra.py`, del CSV)
  y `viento` (`viento.py`, del GeoTIFF estado por estado).
- Ocho indicadores más en `GET /caminabilidad` y en el acetato "Calle a pie", ahora agrupados
  por fuente; la sombra en cortes fijos para comparar horas y meses.
- Botón "Edificios en 3D" en el mismo acetato (`assets/js/edificios_3d.js`), con las clases y
  el error de la validación en la leyenda y `edificios=1` en el enlace.
- Apartado "Edificios, sombra y viento" en el documento "Calle a pie" de `/perfil`.
- Licencia del Global Wind Atlas leída en sus términos (CC BY 4.0, con la cita y el texto del
  DTU que piden).

## Validación

- Sombra a 4 m contra el estudio a 2 m en los tres cuadros de la ZMG: de 1 a 5 puntos más
  baja; las sombras de menos de un píxel se pierden.
- Viento en la ZMG: 1.59, 1.85 y 2.40 m/s (p10, mediana, p90) contra 1.6, 1.85 y 2.37 del
  estudio.

## Bugs y tropiezos

- El GeoTIFF del Global Wind Atlas tiene un hueco sobre Torreón (del lado de Coahuila): 218
  AGEB sin dato. Se dice en pantalla; no se rellena.
- En el Valle de México 16,388 manzanas no tienen franja de banqueta propia: están pegadas a
  otra o son tan chicas que el anillo de 4 m se lo quedan las vecinas. Quedan sin dato de
  sombra.
- Correr `overture` (DuckDB y geopandas) a la vez que las capturas y el stack de pruebas
  colgó la VM de WSL de Pixilate, y con ella producción (530) unos minutos. Se reinició
  Pixilate entero y todo volvió solo. Desde entonces los estudios pesados corren solos y con
  tope (`systemd-run --user --scope -p MemoryMax=3G`, `docker run --memory 3g`); tras el
  arranque producción ya ocupa unos 12 de los 16 GB de la VM.
- `mapa_tecnico.js` está en su tope de 825 líneas: los edificios en 3D van en su propio
  módulo, y los tres eventos de escala se juntaron en un ciclo para hacerle lugar a la
  conexión.
- La página de términos del Global Wind Atlas es una aplicación de JavaScript: se leyó
  abriéndola con Chromium.
