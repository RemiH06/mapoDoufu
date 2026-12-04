# Calidad del aire (SINAICA, INECC)

Las estaciones de monitoreo de calidad del aire del país (Sistema Nacional de
Información de la Calidad del Aire) y lo que miden cada hora: ozono, partículas,
óxidos de nitrógeno, monóxido de carbono, dióxido de azufre y meteorología.
Responde: **¿qué mide la estación más cercana a esta zona, y cómo ha estado día por
día?** No responde con un índice ni con un "bueno o malo": cada contaminante va con su
unidad, y la norma de cada uno se compara aparte.

```bash
# en Pixilate, como trabajo de Bakery (horas: una consulta por segundo)
python3 scripts/sinaica/bajar.py ~/srv/mapo-crudos/ambiental/aire/sinaica --estado 14
# en mapo_core
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente sinaica
```

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

SINAICA no tiene descarga masiva. Su sitio (`sinaica.inecc.gob.mx`) pide los datos de
una estación, un parámetro y un rango a la vez y los regresa dentro de una página
(`pags/datGrafs.php`, `var dat = [...]`, hasta dos años por consulta). Es lo mismo que
hace el paquete de R `rsinaica` (Diego Valle-Jones), de donde salieron el servicio y
las unidades. El catálogo sale de `lib/libd/cnxn.php`: `infoEstacion` (nombre, red,
estado, municipio, coordenadas, elevación), `getParamsPorEstAjax` (qué mide) y
`getFechasLimiteEstacionAjax` (primer y último día con datos).

`scripts/sinaica/bajar.py` (solo biblioteca estándar) recorre las estaciones desde la 1
hasta 80 claves seguidas sin estación, guarda `estaciones.json` con todo el país, y para
las del estado pedido baja cada parámetro en bloques de dos años desde 2015
(`<id>/<param>_<inicio>.csv.gz`). El bloque que llega a hoy se llama `_parcial` y se
vuelve a pedir en cada corrida; los completos no. Una consulta por segundo y
reintentos con espera creciente: se puede cortar y relanzar.

El certificado del sitio valida con `httpx` normal (2026-12-02); rsinaica apaga la
verificación, aquí no.

**Datos crudos.** Lo que se baja es lo que mandan las estaciones, sin la validación de
INECC: los validados (`tipoDatos=V`) llegan con años de atraso (la estación Centro de
Aguascalientes no tenía ninguno de 2024 a 2026). Los crudos traen horas imposibles con
las mismas banderas (`bandO`, `val`) que las buenas: ozono de 2.16e35 ppm en Centro de
Guadalajara el 2024-09-30 a las 21 h, PM2.5 de 985 µg/m³ repetido (saturación del
monitor), negativos de calibración. Las banderas no sirven para separarlas.

Cada bloque de dos años trae también el primer día del siguiente: el cargador junta los
bloques de cada estación y parámetro y quita las horas repetidas. El NO llega con más
historia de la pedida (desde 2000).

## Qué se guarda

- `fuente_sinaica_estaciones`: todas las estaciones del país, con su punto (nulo si la
  coordenada cae fuera de México), red, `cve_ent` y `cve_mun` como los da SINAICA,
  elevación, fechas de datos y la lista de parámetros.
- `fuente_sinaica_diario`: por estación, parámetro y día, cuántas horas quedaron dentro
  del rango físico del parámetro (de 24), su promedio, mínimo y máximo, cuántas de ellas
  fueron cero (`horas_cero`) y cuántas quedaron fuera de rango (`horas_fuera`, no
  entran al promedio). La unidad va en cada fila: ppm para gases, µg/m³ para PM10 y
  PM2.5, °C, %, m/s, mm. Las horas de una estación se reemplazan solo si la estación
  está en la carpeta: bajar otro estado no borra lo que ya había.

Rangos (`sinaica.RANGOS`): ozono 0 a 0.5 ppm; CO 0 a 50; NO, NO2, NOx y SO2 0 a 2;
PM10 y PM2.5 de 0 a menos de 985 µg/m³ (los monitores miden hasta 1,000 y 985 es la
marca de saturación); temperatura -30 a 55 °C; humedad 0 a 100 %; viento 0 a 60 m/s;
dirección 0 a 360°; lluvia 0 a 200 mm/h; radiación 0 a 1,500 W/m²; presión 400 a
800 mmHg; índice UV 0 a 20. Sin rango propio, solo se quitan los negativos.

## Validación (2026-12-02)

Jalisco, 13 estaciones (las 10 de la red de la ZMG desde 1997 y Country, Santa Margarita
y Santa Anita desde 2024), 2015 a hoy: 12.2 millones de horas, 499,312 días por
estación y parámetro. Fuera de rango, poco: 3,532 de 865,440 horas de ozono y 11,852 de
390,556 de PM2.5 (casi todas en Centro y Miravalle, con meses de negativos).

- El día de más PM10 de 2024 es Las Pintas, 2024-01-19 (303.8 µg/m³ de promedio en 24
  horas), el mismo día y estación que la [numeralia IMECA de Jalisco](https://aire.jalisco.gob.mx/info/numeraliaimeca.pdf)
  da como máximo del año (184 IMECA). Los siguientes son de Santa Fe a principios de
  diciembre, cuando la Semadet activó contingencia ahí.
- PM10 de 2024 por estación: Santa Fe 92.0 y Las Pintas 80.6 µg/m³ las más altas,
  Centro 23.6 la más baja. Ozono: promedios de 0.02 a 0.035 ppm, máximos horarios de
  0.08 a 0.2 ppm.

### Todo el país (2026-12-02)

La descarga de las 363 estaciones terminó en 4 horas: 92.8 millones de horas en 11,128
archivos (624 MB); 175 estaciones traen datos. Cargadas: 4,719,933 días por estación y
parámetro, en 7 minutos. PM2.5 de 2024, promedios anuales más altos (con 200 días o más de
18 horas): Las Pintas (Jalisco) 47.3, La Mesa (Tijuana) 44.6, UABC (Mexicali) 42.3,
Velódromo (Puebla) 41.6, ITD (Durango) 35.9 µg/m³.

**La calidad de los crudos cambia mucho por estado:** de PM2.5 queda fuera de rango el 3 %
de las horas en Jalisco, el 13 % en Hidalgo, el 17 % en Baja California, el 27 % en Durango
y el 59 % en Sonora. Leer `horas_fuera` antes de comparar estaciones.

**Ciudad de México incompleta:** el ozono máximo horario de 2024 en SINAICA es 0.134 ppm,
por debajo de los picos que activaron contingencias ese año. Para la Ciudad de México la
fuente es la red de la propia ciudad (SIMAT), no SINAICA.

## Límites

- Promedio de las horas que hubo: un día con 3 horas no es un día con 24. Leer `horas`
  antes que el promedio. Las normas (NOM-020 para ozono, NOM-025 para partículas) se
  definen sobre promedios móviles de 8 o 24 horas con un mínimo de horas válidas: no se
  calculan aquí con datos crudos.
- Los ceros entran al promedio y se cuentan en `horas_cero`: muchas horas en cero
  seguidas son un equipo apagado, no aire limpio.
- Los rangos quitan lo imposible, no lo improbable: un pico horario de 900 µg/m³ de PM10
  queda. Para decir si un día rebasó la norma hacen falta los datos validados.
- Una estación describe su entorno inmediato, no la ciudad: en la ZMG son unas cuantas.
