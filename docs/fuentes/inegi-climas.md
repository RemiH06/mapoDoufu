# Climas 1902-2011 y extremos climáticos de INEGI

Dos productos de INEGI para el clima de largo plazo. Responden: **¿cuál es la normal de
temperatura y lluvia de esta zona, y cómo han cambiado sus extremos en las estaciones de
cerca?** Lo de los últimos años, mes por mes, está en ERA5 (`era5.md`); los tipos de clima y
el relieve, en `inegi-tematico.md`.

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente inegi_climas
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente inegi_extremos
```

Se ven en el papel "Clima y ambiente" de `/perfil`, dentro del clima de referencia
(`../producto/perfil.md`).

## De dónde sale

Del sitio de INEGI, bajados a mano a `ambiental/inegi/clima/` de los crudos (con
`MANIFIESTO.tsv`):

- **Climas 1902-2011** (`climas_1902-2011.zip`, 755 MB): un zip de 17 zips, cada uno un
  GeoTIFF nacional a 250 m (8"), en ITRF2008 (EPSG:8999, para esto igual a WGS84),
  calculados con el Atlas Climático Digital de México de la UNAM. Escala de referencia
  1:1 000 000.
- **Índices de extremos climáticos** (`extremos_climaticos_1m.zip`, 146 MB): 198
  shapefiles de puntos con los índices ETCCDI de 1,494 estaciones del SMN: promedios,
  tendencias y anomalías, anuales, estacionales y mensuales. Cada estación tiene su
  periodo de registro, de los años veinte a 2012.

Licencia: términos de libre uso de INEGI, con atribución.

## Qué se guarda

**Mapo no sirve rásteres públicos** (decisión de Remi, 2026-11-17, `../producto/plan-nacional.md`):
de los climas se guardan solo sus resúmenes por zona, como ERA5.

- `fuente_inegi_climas`: por estado y por municipio cargado (`entidades` y `municipios`), 15
  variables. Continuas, con promedio, mínimo y máximo de los pixeles cuyo centro cae dentro
  (`celdas`): temperatura media, del mes más cálido y del más frío (°C), lluvia anual, del
  mes más lluvioso y del más seco (mm), lluvia invernal (% del año) e índice de Lang
  (lluvia entre temperatura). Categóricas, con la parte de la zona en cada clase (`clases`):
  mes más cálido, más frío, más lluvioso y más seco, época de lluvias, oscilación térmica y
  marcha tipo Ganges (el mes más cálido llega antes del solsticio de verano). Se omiten el
  tipo de clima y la canícula, que ya están en vectorial (`inegi-tematico.md`). Una zona más
  chica que un pixel toma el más cercano (`celdas` = 0). La carga saca los TIFF a una
  carpeta temporal: 106 s para 32 estados y 902 municipios. Con más municipios cargados
  (sesión 33) hay que volver a correrla. Desde la sesión 50 cada zona va sin sus islas
  lejanas deshabitadas (Revillagigedo en Tecomán, las Marías en San Blas; "Islas lejanas"
  en `../producto/zona.md`), como ERA5.
- `fuente_inegi_extremos`: siete índices anuales por estación, con promedio, razón de
  cambio por año, cambio en todo el registro y significancia: días con máxima de más de
  25 °C (`su25`), noches con mínima de más de 20 °C (`tr20`), días en rachas de calor
  (`wsdi`), días con helada (`fdo`), la racha seca más larga (`cdd`), días con más de 20 mm
  (`r20mm`) y lluvia del año (`prcptot`).

## Cómo se leen los extremos

- `P_VAL` **no es un valor p**: es el valor de la prueba t, que INEGI compara con `T_CRIT`.
  `SIG_EST` dice el resultado: 1, con significancia; 2, sin. Cruzado en todos los índices,
  `SIG_EST` = 1 coincide con `P_VAL` mayor que `T_CRIT`. Se usa `SIG_EST` tal cual.
- `TEND_L` es el cambio por año y `VAR_PER` el de todo el registro (Calvillo: 0.2 días por
  año en 44 años, 8.8 días).
- INEGI marca significativas tendencias de índices que casi nunca pasan (noches de más de
  20 °C en Guadalajara: 0.9 al año) o que pasan casi todos los días (días de más de 25 °C
  en Puerto Vallarta: 361). **En pantalla, un índice con menos de 5 días al año (50 mm en
  la lluvia) o con más de 360 no lleva tendencia.**
- Ninguna tendencia de lluvia anual sale significativa en ninguna estación.

## Validación (2026-12-04)

- Guadalajara, normales: 20.4 °C de media (ERA5 1995-2024 da también 20.4), 928 mm al año,
  mayo el mes más cálido, enero el más frío, julio el más lluvioso y marzo el más seco.
- Las estaciones de Guadalajara (DGE y SMN), Tlaquepaque y Zapopan dan 298 a 308 días al
  año de más de 25 °C y unos 100 días de racha seca; Puerto Vallarta, 361 días y 170 noches
  de más de 20 °C.

## Límites

- Las normales son de 1902 a 2011, interpoladas a 250 m desde estaciones: no ven el calor
  de los últimos años ni la isla de calor de una ciudad.
- Por municipio o estado, no por colonia: una zona chica toma los de su municipio.
- Los extremos llegan hasta 2010 o 2012 en la mayoría de las estaciones, y cada estación
  cubre su propio periodo: no se comparan entre sí como si fueran el mismo.
