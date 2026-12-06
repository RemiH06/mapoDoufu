# Sesión 33: el resto del país

Hasta la sesión 32, Mapo tenía polígonos y censo de 10 estados; DENUE, accesibilidad a pie,
parecidos y precio estimado, solo de Jalisco. Esta sesión los lleva a los 32, paso por paso.
Antes de cada carga se mide cuánto crece la base y el respaldo: el receptor de la Pi corta
en 4 GiB y el respaldo del 2026-12-04 pesó 1.8 GB.

## 1. Municipios, AGEB y censo de los 22 estados (2026-12-04)

- Cargados en producción con el CLI de siempre, 7 minutos: 2,478 municipios, 64,808 AGEB
  urbanas y 72,056 filas de censo. La población de las 32 entidades suma 126,014,024, el
  total del Censo 2020. Detalle en `../fuentes/geo-censo.md`, "Los 32 estados".
- Medido antes: con 10 estados, las tres tablas pesaban 191 MB de una base de 16 GB; la
  carga suma unos 400 MB.
- ERA5 e INEGI climas se volvieron a correr, porque resumen por polígono de municipio al
  cargar: ahora cubren 2,510 zonas. Las demás fuentes cruzan los polígonos al consultar.
- La cobertura de municipios de Veracruz no es válida y se simplifica al leer.
- Pruebas recibió las mismas filas con `COPY` desde producción (sin rehacer la base, que
  borra las cuentas de capturas). `scripts/capturas/estados33.js` revisa `/perfil` de
  Juárez y Xalapa, la coropleta del censo en Juárez, los municipios de Veracruz y
  `/riesgos` de Juárez: sin errores ni desplazamiento lateral. Lo único que falta en esos
  perfiles son los minutos a pie (paso 3) y las cifras que la fuente da solo por estado.

## 2. DENUE de los 32 estados (2026-12-04)

- **Tope del respaldo:** el receptor de la Pi pasó de 4 a 6 GiB por respaldo (decisión de
  Remi). Con 7 respaldos son hasta 42 GiB, de 88 GB libres (`../despliegue.md`).
- **Carga:** `cli denue --estado NN` de los 32, edición 11_2026, en un contenedor aparte, 40
  minutos para 31 estados. Ninguna clase quedó sin rubro y no hubo borrados masivos.
  Quedaron 6,148,247 negocios. DENUE pasó de 289 MB a 2.9 GB y la base, de 17 a
  20 GB: menos de los 4 GB que se estimaron con Jalisco.
- **Error encontrado:** el Estado de México no tiene ZIP único en la descarga masiva;
  `denue_15_csv.zip` responde 200 con una página de "no encontrada". Viene en dos partes.
  `descargar_zip` ahora junta las partes y `leer_zip` lee un CSV por parte
  (`../fuentes/denue.md`). Con el archivo real: 821,567 negocios, que cuadra con los
  renglones de las dos partes. Se desplegó por `verde` (`655aabc`) y se cargó en 6 minutos.
- **Buscador:** abre en Jalisco y se elige otro estado en el membrete; ya no hay nada que
  lo limite a Jalisco. Capturas en pruebas (`scripts/capturas/estados33.js`, con DENUE de
  Chihuahua y del Estado de México copiado de producción): papelerías en Toluca (1,784,
  coropleta por AGEB) y farmacias en Juárez (586, en el plano y con su patrón).
- La primera revisión del lunes (2026-12-07) recarga los 32 una vez, porque la carga por
  CLI no deja huella; después solo los que cambien.

## 3. Accesibilidad de los 32 estados (2026-12-04)

- `scripts/osrm/accesibilidad_estados.sh`: por estado, su OSRM a pie (caja del estado con
  0.15° de margen), `osrm_pie` arriba, `cli accesibilidad` a pie y en auto, y abajo. El
  país entero a pie no cabe en la memoria del WSL; un estado a la vez pidió a lo más 548
  MiB. Los 30 estados que faltaban, en una hora y sin fallos (`../producto/accesibilidad.md`,
  "Los 32 estados").
- **Error encontrado antes de calcular:** 16,294 paradas de GTFS y OSM estaban sin estado,
  porque se ubican por polígono al cargar el feed y los estados de esos feeds no tenían
  municipios. Se reubicaron; ahora las paradas cuentan como servicio en 11 estados.
- Sin ruta a pie: a lo más 2.9 % de los lugares (Quintana Roo, las islas).
- Capturas en pruebas (`estados33.js`, con la accesibilidad de Chihuahua y del Estado de
  México copiada de producción): `/accesibilidad` de Juárez (centro de salud) y de Toluca
  (paradas frecuentes) y el acetato de servicios de `/mapa` en Juárez. El único "todavía no
  se calcula" es la estación de transporte masivo, que solo existe para la ZMG.

## 4. Zonas que se parecen en todo el país (2026-12-05)

- `cli similares --estado` por cada uno de los 32: 2,469 municipios y 73,999 colonias, que
  se comparan con las de todo el país, no solo con las de su estado.
- Estados y metrópolis tienen ya con qué compararse (`similares_agregados.py`, `cli
  similares` sin `--estado`): 32 y 92. Suman lo de sus municipios; lo municipal solo si está
  completo (`../producto/perfil.md`, "Zonas que se parecen").
- **IMSS de la Ciudad de México:** no viene por alcaldía. Una metrópoli con alcaldías
  sacaba el salario solo de sus municipios del Estado de México; ahora queda sin dato.
- **Error en la tabla de metrópolis:** las capturas mostraron «Ciudad Victoria · Sonora,
  Tamaulipas». Tres metrópolis municipales de Tamaulipas traían a Nogales, Sonora, y a
  Tulancingo le faltaba Santiago Tulantepec. Corregida contra el PDF: 421 municipios
  (`../fuentes/zonas.md`), con prueba de que cada metrópoli municipal tiene uno de su estado.
- Capturas en pruebas (`estados33.js`): Jalisco, la ZMG y Juárez.

## 5. Manzanas y la gente de las colonias (2026-12-05)

- Medido antes de cargar, con Jalisco en pruebas: 141,004 manzanas, 63 MB y 28 MB en el
  respaldo. El país se estimó en 13 a 17 veces eso; salió 1.2 GB y 561 MB
  (`../fuentes/geo-censo.md`, "Manzanas"). El respaldo queda en unos 2.9 GB, bajo el tope
  de 6 GiB.
- El perfil y las zonas que se parecen reparten la gente de cada AGEB por sus manzanas
  (`../producto/perfil.md`, "Cómo se estima una colonia o un dibujo"). En 1,166 colonias de
  Guadalajara, Zapopan y Tlaquepaque el error mediano pasó de 47 a 17 % entre 100 y 500
  habitantes, de 31 a 4 % hasta 1,500 y de 13 a 1 % hasta 5,000.
- **Error encontrado en la prueba:** `LEAST` de Postgres ignora los NULL, así que una AGEB
  sin manzanas con gente contaba entera en vez de caer al reparto por área.
- `cli.py` estaba en su tope: las fuentes ambientales pasaron a `cli_ambiental.py`.
- Las colonias comparables bajaron de 73,999 a 73,506: con la nueva cuenta, algunas quedan
  bajo 500 habitantes.
- El pipeline de colonias por direcciones (`../producto/colonias.md`) sigue sin hacerse:
  CONAPO ya da las colonias del país con polígono.

## 6. Predial de las metrópolis (2026-12-05)

- **Qué es:** la columna `tax` del dataset de vivienda (`../producto/dataset-vivienda.md`,
  "TAX: predial"). No cambia la base ni el respaldo: las tablas viven en
  `predial_tablas.csv`, que pasó de 78 a 174 tramos.
- **Leyes estatales:** en cuatro estados la tarifa no es municipal, y con ellas entran 259
  municipios de golpe: la CDMX (Código Fiscal, art. 130), el Edomex (Código Financiero,
  art. 109), Nuevo León (Ley de Hacienda Municipal, art. 21 bis-8) y Chihuahua (Código
  Municipal, art. 149). Esa tabla se guarda con la clave del estado; la de un municipio
  manda sobre ella.
- **Leyes municipales 2026:** Querétaro, Tijuana, León, Mérida, Puebla y Gómez Palacio.
  Torreón no publica la suya en línea y queda pendiente, igual que Lerdo y Matamoros y los
  municipios de las metrópolis que no son la capital.
- **Tarifas anuales:** Jalisco y la CDMX cobran por bimestre; las demás son anuales. Una
  columna `pagos` lo dice, y el cálculo salió de `dataset_vivienda.py` (que bajó de 600 a
  568 líneas) a `predial.py`.
- **Verificación:** todas las tablas cuadran tramo por tramo menos el primero de León, cuya
  ley imprime 0.234 % donde su cuota del segundo tramo implica 0.243 %; se usa la impresa.
  La CDMX se comprobó dos veces: la tarifa de la iniciativa es idéntica a la publicada en
  la Gaceta Oficial. En Querétaro, `pdftotext -layout` corrió la columna de cuotas un
  renglón y `-raw` la leyó bien.
- **Resultado:** por cada $10,000 de una casa de $1,000,000, de 13.49 al año en Juanacatlán a
  61.79 en la CDMX. Sin subsidios ni estímulos: los de la CDMX y el de Tijuana (2.46 en vez
  de 4.29 al millar en 2025) bajan mucho lo que de verdad se paga.

## 7. Rezago social y marginación en `/mapa` (2026-12-05)

- **Qué es:** el acetato "Rezago y marginación": el grado de 2020 de cada AGEB urbana, de
  CONEVAL o de CONAPO, uno a la vez (`../producto/escalas.md`, "Grados"). La ruta
  `/grados/ageb` de `mapo_core` (`grados.py`) da las AGEB de la zona con su grado del 1 al
  5; la que la fuente no publica trae `null`, nunca "muy bajo".
- **Pintura:** cinco clases fijas con la escala de siempre (`Escala.construir`, cortes
  manuales 1 a 4, naranja-rojo), así que el plano la pinta con el mismo código que la
  coropleta. La leyenda cuenta AGEB y gente por grado y las que no tienen dato.
- **Cita y enlace:** CONEVAL (`rezago`) o CONAPO (`imu`, nueva en el catálogo); `grado=` en
  la URL. La marginación entra a las fuentes citables y a la ayuda de Configuración.
- **Tamaño:** `mapa_tecnico.js` bajó de 871 a 829 líneas (los márgenes del plano pasaron a
  `margen_plano.js`); `cita.ex` de 504 a 477 (los `anio: nil` sobraban); la plantilla de
  `/mapa` de 202 a 188 (los botones de orden son un componente).
- **Verificación:** Guadalajara con rezago da 154 AGEB muy bajo, 265 bajo, 20 medio (74,250
  personas, el 5.4 % del perfil) y 3 sin dato; Iztapalapa trae los cinco grados; Juárez con
  marginación, 91 sin dato. Revisado en navegador en claro, oscuro y celular.

## 8. Estaciones de transporte masivo del país (2026-12-05)

- **Qué es:** el servicio "Estación de transporte masivo" de la accesibilidad, que era solo de
  la ZMG, en seis estados (`../producto/accesibilidad.md`, "Transporte masivo"). Un archivo
  del país (`transporte_masivo_mx.csv`, 965 puntos) que arma `transporte_masivo_mx.py`.
- **Fuentes:** la CDMX desde sus GTFS, que ya estaban: los conteos de OSM no cuadraban (245
  grupos de Metrobús contra 283 estaciones). Lo demás, de OSM, con una consulta por sistema,
  porque cada red etiqueta distinto (la Ecovía como áreas, el Tuzobús con sus alimentadoras
  bajo la misma red, RUTA con rutas comunes).
- **Regla:** un sistema entra completo y cotejado o no entra. Quedaron fuera Mexibús, RUTA,
  JuárezBús, SITT, Acabús, Optibús y ViveBús; Metrorrey sin sus líneas 4 y 6, que no abren.
- **Código:** `destinos` ya no avisa por estaciones de otro estado, nombra solo las redes del
  estado y si vienen de OSM o GTFS, y no junta andenes sin nombre. `accesibilidad_estados.sh`
  pasa el archivo y acepta `SERVICIOS` y `MODOS`.
- **Resultado:** a 15 minutos a pie, más lejos de una estación el 46.8 % de la gente de la
  Ciudad de México, 67.5 % de Monterrey, 66.5 % de Pachuca y 85.9 % de Campeche.

La sesión 33 queda cerrada. Lo que espera fuente (predial de Torreón, Lerdo, Matamoros y
municipios que no son capital, valor catastral, los sistemas de fuera) sigue en `steps.md`.
