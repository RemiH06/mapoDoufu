# Ciclones tropicales (HURDAT2, NOAA)

La trayectoria de cada ciclón tropical del Atlántico (desde 1851) y del Pacífico
nororiental (desde 1949), un punto cada 6 horas con su viento, presión y estado.
Responde: **¿qué ciclones han pasado cerca de esta zona, con qué fuerza y cuándo tocaron
tierra?** No dice qué daños hubo: eso está en las declaratorias de emergencia y desastre.

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente ciclones
```

Se ve en `/riesgos` ("Lo que ha pasado cerca") y en el acetato "Riesgos" de `/mapa`, a
25, 50, 100 o 200 km de la zona, medido por tramo (`../producto/vista-riesgos.md`).

## De dónde sale

HURDAT2, la base oficial de "mejor trayectoria" del Centro Nacional de Huracanes de NOAA
(`nhc.noaa.gov/data/hurdat/`), dominio público. Se usa la versión más reciente de cada
cuenca (en 2026-12-02: `hurdat2-1851-2025-092326.txt` y
`hurdat2-nepac-1949-2025-092926.txt`; el sufijo es la fecha de publicación, en MMDDAA).
En los crudos (`ambiental/riesgo/ciclones/`) también está IBTrACS de las dos cuencas, que
junta las agencias de todo el mundo; no se carga.

## Qué se guarda

`fuente_ciclones_puntos`: un renglón por punto, con la clave del ciclón (`EP231997`),
nombre, cuenca, fecha y hora UTC, estado (`TD` depresión, `TS` tormenta, `HU` huracán,
`EX` extratropical, y otros), viento máximo sostenido en nudos, presión central (nulo si
no se midió, `-999` en el archivo) y la marca del registro (`L` = toque en tierra). La
categoría Saffir-Simpson (1 a 5) se calcula del viento solo cuando el estado es huracán
(64, 83, 96, 113 y 137 nudos).

## Validación (2026-12-02)

87,584 puntos: 1,988 ciclones del Atlántico (1851-06-25 a 2025-11-01) y 1,262 del
Pacífico (1949-06-11 a 2025-10-29).

- Patricia (2015): 185 nudos y 872 mb de pico; tocó tierra en Jalisco el 2015-10-23 como
  categoría 4.
- Roslyn (2022): tocó tierra el 2022-10-23 como categoría 3, la fecha de las
  declaratorias de emergencia y desastre de Jalisco del SINA.
- Gilberto (1988): categoría 5 al tocar Yucatán el 1988-09-14 y 3 en Tamaulipas el
  1988-09-16.

## Límites

- El toque en tierra cae sobre la línea de costa y a veces fuera del polígono del estado
  (Roslyn y Gilberto en Yucatán): buscar ciclones de una zona por distancia, no por
  "dentro".
- Un punto cada 6 horas: entre dos puntos la trayectoria es una línea recta.
- Antes de los satélites (1966) faltan ciclones que nunca tocaron tierra ni barcos, y las
  intensidades son menos precisas.
