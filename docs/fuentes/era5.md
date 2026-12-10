# Clima de ERA5 (Copernicus)

Temperatura, lluvia y viento de cada estado y municipio, desde el reanálisis ERA5 del
Centro Europeo (ECMWF) que publica Copernicus. Responde: **¿cómo es el clima aquí a lo
largo del año y del día, y cómo cambió de un año a otro?** No responde cuánto llovió
exactamente en un lugar: es un modelo ajustado con observaciones, no una estación.

```bash
# en Pixilate, como trabajo de Bakery (necesita ~/.cdsapirc y la licencia aceptada)
uv run scripts/era5/bajar.py ~/srv/mapo-crudos/ambiental/clima/era5
# en mapo_core
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente era5
```

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

Del Climate Data Store de Copernicus por su API (`cdsapi`), con la llave de la cuenta y la
licencia de cada dataset aceptada en su página. Recortado a México (33° N a 14.5° N,
118.5° O a 86.5° O), un NetCDF por variable y año:

- **ERA5-Land, promedio mensual** (`reanalysis-era5-land-monthly-means`), 0.1° (~11 km),
  1995 a 2024: temperatura a 2 m, precipitación total, viento a 10 m (componentes u y v).
  120 archivos, 93 MB. Sobre el mar no hay dato. **La precipitación se pide del promedio
  por hora del día a las 00 UTC** (`monthly_averaged_reanalysis_by_hour_of_day`), no del
  promedio mensual: el mensual trae mal todas las variables acumuladas de septiembre de
  2022 a febrero de 2024, un problema conocido de ECMWF (cambio de centro de datos) que no
  se corrigió en el archivo: bajado otra vez el 2026-12-03, salió idéntico byte por byte.
  En los demás meses los dos productos dan el mismo valor.
- **ERA5, promedio mensual por hora del día**
  (`reanalysis-era5-single-levels-monthly-means`, `monthly_averaged_reanalysis_by_hour_of_day`),
  0.25° (~28 km), 2015 a 2024: viento a 10 m (u, v), ráfaga, temperatura a 2 m y nubosidad
  total (`total_cloud_cover`, desde el 2026-12-10). 50 archivos, ~300 MB. La primera carga
  (2026-12-02) corrió antes de que terminara la descarga y solo tomó el viento; la
  temperatura y la ráfaga se cargaron el 2026-12-03. Nubosidad y no radiación solar en
  superficie: la nubosidad es instantánea y la radiación es acumulada, el tipo de variable
  que ECMWF trae mal en los promedios mensuales (arriba).

El horario completo de todo el país serían decenas de GB; para el régimen del día basta el
promedio por hora de cada mes.

Licencia: la de los productos Copernicus, que permite uso comercial y pide atribución
("Contains modified Copernicus Climate Change Service information").

## Qué se guarda

- `fuente_era5_mensual`: por zona, variable, año y mes. Temperatura en °C (de kelvin);
  precipitación en mm del mes (ERA5-Land mensual la da como promedio diario en metros: se
  multiplica por 1,000 y por los días del mes); viento u y v en m/s.
- `fuente_era5_hora`: por zona, variable, mes y hora UTC, el promedio de los años con dato
  (`anios`). La nubosidad (`nubes`) va en % del cielo cubierto (ERA5 la da de 0 a 1). La mayor parte del país es UTC-6: las 21 UTC son las 15 h.

Zonas: los 32 estados y los 2,478 municipios (2,510 zonas desde el 2026-12-04; la carga
tarda unos 7 minutos). Cada zona promedia
las celdas cuyo centro cae dentro (`celdas`); una más chica que una celda usa la más
cercana y `celdas` vale 0 (Guadalajara tiene 2 celdas de ERA5-Land y 0 de ERA5).

**Sin islas lejanas deshabitadas** (sesión 50, `zona.sin_islas_sql`; ver "Islas lejanas"
en `../producto/zona.md`). ERA5-Land toma a Socorro como tierra, así que su celda era una
de las 7 de Tecomán: viento v de -4.9 m/s en 2020 contra -0.07 en tierra firme, y la mitad
de lluvia. Por eso el viento medio de Tecomán salía del norte y el de Armería y Manzanillo
del sur. Guadalupe sí entra en San Quintín (tiene gente): 2 de 323 celdas de ERA5-Land y 1
de 55 de ERA5. Cambiar la regla pide recargar ERA5 e INEGI Climas.

El viento se guarda en componentes: la velocidad de los promedios de u y v es menor que el
promedio de la velocidad cuando el viento cambia de dirección. Para dirección dominante
sirve; para velocidad media, es un mínimo.

## Validación (2026-12-02)

- **Lluvia contra la normal 1991-2020 del SINA por estado**
  (`ambiental/agua/sina/precipitacion_normal_estado_1991-2020.xlsx`): ERA5-Land
  1995-2020 da en mediana 1.14 veces la normal. El sesgo tiene forma: de más en las
  sierras del centro (Ciudad de México 1.55, Estado de México 1.52, Michoacán 1.49,
  Colima 1.46) y de menos en la península (Yucatán 0.66, Campeche 0.74). Sirve para
  estacionalidad, patrones y anomalías de un año contra otro, no para milímetros exactos.
- **Temperatura media 1995-2024:** Jalisco 19.9 °C, Guadalajara 20.4 °C, Cuauhtémoc
  16.1 °C.
- **Viento por hora en Guadalajara:** en abril, a las 15 h, del oeste (254°) a 2.9 m/s;
  en la madrugada, calma. Es el régimen de secas de `ambientales.md` ("Viento"), sacado
  antes de ERA5 horario solo para la ZMG.
- **Lluvia de 2023 contra el SMN** (2026-12-03): con el mensual dañado, 2023 salía en 0.36 de
  la media en la mediana de los estados; con el de las 00 UTC, en 0.79, lo mismo que el SMN
  para el país (589.9 mm contra 747.6 de promedio). Guadalajara 2023: de 398 a 708 mm. Los
  años secos que quedan fuera de esos meses son reales: Sonora 2023 y Baja California Sur
  2024.

- **Nubosidad por hora** (2026-12-10, promedio 2015-2024 por municipio): Guadalajara en
  junio, de 48 % al mediodía a 72 % a las 19 h (las tormentas de la tarde) y de 38 a 46 % en
  diciembre; Tijuana en junio, 56 a 57 % de 3 a 7 h por la neblina marina, que se va en la
  tarde (19 % a las 14 h); Hermosillo, 16 a 25 % en junio (en julio llega el monzón). Es lo
  que se espera de cada clima. Cargar ERA5 con las cinco variables tarda unos 15 minutos.

## Límites

- Reanálisis: una celda de 11 o 28 km no ve la barranca, la isla de calor ni el viento
  entre edificios.
- La lluvia exagera en el relieve del centro y se queda corta en la península (arriba).
