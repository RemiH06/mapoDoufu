# Sesión 52: árboles en 3D que tapan el sol

Hecha el 2026-12-09. Con "Edificios en 3D" prendido, las copas de CHMv2 de la sesión 44 salen
como columnas verdes de su altura y tapan el sol junto con los edificios: la sombra en 3D se
acerca a la de "todo junto". Método en `../producto/caminabilidad.md`, "Árboles en 3D
(sesión 52)".

## Lo que se hizo

- `scripts/caminabilidad/arboles_relieve.py --paso arboles`: de `copa.tif` (4 m) a manchas con
  su altura en pasos de 3 m, solo a 60 m o menos de una manzana, sin azoteas, con los pedazos
  chicos juntados con su vecino dentro de la misma copa y simplificadas a 2 m
  (`SALIDA/CIUDAD/arboles.geojsonl`). `--paso teselas` arma `arboles.pmtiles` con el mismo
  tippecanoe de los edificios (`edificios.paso_teselas` ahora recibe la capa).
- `edificios_3d.js`: fuente y capa `e3d:arboles` (verde, zoom 14 a 16) y las 8,000 manchas más
  altas de los mosaicos cargados van a la sombra. `luz_3d.js`: las copas tapan el sol pero no
  desvían el viento, y las huellas ya llevan sus huecos (`huellasAltas` regresa polígonos).
- `/mosaicos/arboles.pmtiles` en el `Plug.Static` del plano; la leyenda del 3D dice que la
  sombra es de edificios y árboles, con su muestra verde.
- `scripts/capturas/arboles52.js` (con `ZONA`, `ACERCAR` y `SIN_ACETATO`).

## Cifras

| Metrópoli | Manchas | GeoJSON |
|---|---:|---:|
| CDMX | 2,788,768 | 731 MB |
| Monterrey | 1,379,844 | 412 MB |
| Guadalajara | 860,368 | 219 MB |
| Mérida | 720,442 | 230 MB |
| Puebla | 525,424 | 132 MB |
| Toluca | 392,340 | 99 MB |
| León | 348,393 | 91 MB |
| Querétaro | 326,712 | 79 MB |
| Hermosillo | 309,820 | 72 MB |
| Tijuana | 272,857 | 63 MB |
| Juárez | 225,044 | 51 MB |
| Aguascalientes | 193,127 | 49 MB |
| San Luis Potosí | 171,178 | 45 MB |

Unos 8.5 millones de manchas; `arboles.pmtiles` de las trece pesa 331 MB (los edificios, 763).
Unos 25 minutos de las doce ciudades en Pixilate, con tope de 3 GB. En el navegador, leer
edificios y copa tarda de 100 a 330 ms en Pixilate sin GPU (antes, de 50 a 130).

## Bugs y callejones

- Sin el recorte a la calle, la ZMG daba 2.5 millones de manchas y 840 MB: casi todo La
  Primavera.
- La criba de GDAL sin máscara se come los árboles sueltos (los junta con el 0 que los
  rodea): en un cuadro de 8 km se perdía el 17 % de la copa. Con la máscara de la copa solo
  junta alturas.
- Una copia por tubería a WSL (`cat | ssh ... 'cat > archivo && ...'`) llegó vacía y la
  corrida terminó sin hacer nada y sin error: los archivos van por `scp` y los trabajos largos
  con `systemd-run --user --unit=...`, que no dependen de la sesión de SSH.
