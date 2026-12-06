# Sesión 36: caminabilidad en Mapo

Hecha el 2026-12-06. De las cinco opciones del estudio de la sesión 35, entraron las tres
primeras: el entorno urbano 2020 por manzana, la traza y la mezcla por AGEB, y el calor y el
dosel por manzana. Detalle en `../producto/caminabilidad.md` ("En Mapo") y
`../fuentes/entorno-urbano.md`.

Desplegada el 2026-12-06 (`002656b`) y cargada en producción ese día: 1,505,184 manzanas de
entorno (67 s), 64,808 AGEB de traza (43,611 con mezcla, con el DENUE completo; 6 min) y
429,739 manzanas de calor y dosel (3 s).

## Lo que se hizo

- Tres tablas (`esquema/10_caminabilidad.sql`) con sus cargas (`entorno`, `caminabilidad`,
  `ambiente_manzana`) y la ruta `GET /caminabilidad`; el perfil trae `calle`.
- `scripts/caminabilidad/nodos_red.py` (nodos de la red a pie de los 32 estados) y
  `ambiente_manzanas.py` (calor y dosel de las siete metrópolis con rásteres).
- Acetato "Calle a pie" en `/mapa`, documento "Calle a pie" (libreta de levantamiento) en
  `/perfil` y su renglón en la ficha A4.
- Las notas del equipo en "Clima y ambiente" no se guardaban: el documento no estaba en la
  lista de `NotaPerfil`. Ya están ahí, junto con "Calle a pie", y una prueba recorre todos.
- En `mapa_tecnico.js` los eventos de las capas se registran en un ciclo y grados y calle
  comparten pintor: el archivo bajó de 829 a 825 líneas.

## Bugs y tropiezos

- Con la paleta "tinta" la leyenda del acetato salía con cuadros en blanco (esa paleta no
  manda colores, solo opacidades). Cada indicador lleva una paleta con colores.
- El dosel por ventanas daba distinto que de una sola vez hasta ordenar los índices de las
  manzanas de cada ventana: el orden del rasterizado decide a quién va un píxel de borde.
- Un trabajo largo lanzado por SSH moría al cerrar la sesión: va con `setsid nohup`.
- En un `bash -s` por SSH, `docker compose exec -T` se come el resto del script desde la
  entrada; lleva `< /dev/null`.
- El primer CI falló por una prueba que ya existía: la de limpieza de `Mapo.Limite` borraba
  los contadores de la tabla común mientras otras pruebas corrían en paralelo, y el segundo
  paso dejó entrar al sexto intento. Ahora limpia su propia tabla (`limpiar/2`).
- La mezcla por sectores de Mapo sale más alta que la del estudio por sectores SCIAN; no es
  un error, cambian las categorías (queda escrito en el producto).
