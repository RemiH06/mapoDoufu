# Entorno urbano 2020 (INEGI) y traza de calles

Lo que tiene cada calle para caminarla, por manzana, y la traza por AGEB. Cómo se usa en
Mapo, sus validaciones y lo que se midió antes de construir: `../producto/caminabilidad.md`.

## Características del entorno urbano 2020

- **Qué es:** el Censo 2020 recorrió cada frente de manzana de las localidades de 2,500
  habitantes y más y de las cabeceras municipales (del 3 al 14 de febrero de 2020) y anotó si
  en ese lado hay banqueta, guarnición, rampa, paso peatonal, semáforo peatonal, alumbrado,
  árboles o palmeras, puesto semifijo o ambulante, transporte colectivo, parada, ciclovía,
  restricción del paso, y el recubrimiento de la calle.
- **De dónde:** microdatos, no "Datos abiertos": un zip por estado,
  `https://www.inegi.org.mx/contenidos/programas/ccpv/2020/microdatos/ceu/Censo2020_CEU_{abr}_csv.zip`,
  listados en `scripts/crudos-ambientales.tsv` (carpeta `entorno`). Licencia de INEGI (libre
  uso con atribución).
- **Qué se lee:** `TR_VIALIDAD_EU_NN.csv`, un renglón por frente, en latin-1. Solo los frentes
  que son calle (`ESVIALIDAD = 1`); en cada elemento, 1 es sí, 3 no, 8 no aplica y 9 no
  especificado.
- **Carga:** `python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente entorno`
  (`entorno_urbano.py`) a `fuente_entorno_manzana`. Pide los 32 zips y más de un millón de
  manzanas; si no, deja lo de antes.
- **Problemas conocidos:** no hay nada de lo rural ni de localidades chicas que no sean
  cabecera: queda sin renglón, "sin dato" en pantalla. Es de febrero de 2020 y no se ha vuelto
  a levantar.

## Frentes en metros: Marco Geoestadístico 2020

- **Qué es:** el Marco Geoestadístico del cierre del Censo 2020 de INEGI, un zip por estado
  (`EE_nombre.zip`, de 15 MB a 400 MB), en
  `https://www.inegi.org.mx/contenidos/productos/prod_serv/contenidos/espanol/bvinegi/productos/geografia/marcogeo/889463807469/`,
  listados en `scripts/crudos-ambientales.tsv` (carpeta `marco/2020`). Licencia de INEGI
  (libre uso con atribución). INEGI responde 200 con una página HTML a un nombre que no
  existe: el descargador lo marca como falla.
- **Qué se lee:** la capa `EEfm` (frentes de manzana, líneas en EPSG:6372) con `CVEGEO`,
  `CVEFT` (el mismo número de frente del censo) y `CVEVIAL` y `CVESEG` (el tramo de calle al
  que da, dentro de su localidad). Trae también ejes de vialidad (`EEe`) y manzanas (`EEm`).
- **Uso:** `scripts/caminabilidad/calles.py --paso frentes` (`../producto/caminabilidad.md`,
  "Calles en metros"); carga `--fuente frentes` a `fuente_frentes_manzana`. Con pyogrio, el
  filtro `where` solo ve las columnas que se leen.

## Red de calles (OSM) y mezcla de negocios (DENUE)

- **Nodos:** `scripts/caminabilidad/nodos_red.py` lee las redes a pie por estado que ya usa
  OSRM (`osrm.md`) y guarda los nodos de calle que no son de paso, sin servicio, andadores,
  senderos, escaleras, ciclovías ni autopistas. Salida `caminabilidad/nodos_red.csv.gz` en los
  crudos ambientales (56 MB). Licencia ODbL de OpenStreetMap.
- **Carga:** `--fuente caminabilidad` (`caminabilidad.py`) a `fuente_caminabilidad_ageb`,
  después de cargar DENUE: cruces y puntas por AGEB con los nodos a 12 m o menos juntos, el
  perímetro mediano de las manzanas y la mezcla de los negocios por los 21 sectores de Mapo.
  Pide al menos tres millones de nodos.

## Calor y dosel por manzana

- `scripts/caminabilidad/ambiente_manzanas.py` sobre los rásteres de
  `scripts/ambiental/ciudades.sh` (`imagenes.md`): temperatura de superficie de Landsat (USGS,
  dominio público) y dosel de Meta y WRI (CC BY 4.0). Salida
  `caminabilidad/ambiente_manzanas.csv`; carga `--fuente ambiente_manzana` a
  `fuente_ambiente_manzana`. Solo los lugares ya calculados (`../producto/caminabilidad.md`, "Agregar lugares").

## Altura, sombra de edificios y viento

- **Altura:** Open Buildings 2.5D Temporal de Google (2023, efectiva a 4 m; CC BY 4.0 u
  ODbL, a elegir), bucket público `open-buildings-temporal-data`. `scripts/caminabilidad/edificios.py`
  calcula la sombra por manzana y la altura de cada edificio de Overture (ODbL); carga
  `--fuente sombra` a `fuente_sombra_manzana`. Validada contra OSM en la ZMG: error absoluto
  mediano de 1.2 m, subestima los de 12 a 30 m.
- **Viento:** Global Wind Atlas 4.0 del DTU (CC BY 4.0, con la cita y el texto que piden;
  `../producto/caminabilidad.md`, "Viento"), velocidad media a 10 m, unos 270 m. Carga
  `--fuente viento` a `fuente_viento_ageb`, por AGEB urbana.
