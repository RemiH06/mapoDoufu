# Calidad del agua (Conagua, RENAMECA)

Sitios de la Red Nacional de Medición de la Calidad del Agua con lo que se midió
en cada uno y su calificación. Responde: **¿cómo está el agua de este río, presa o
pozo, en qué parámetro falla?** No responde si hay plaguicidas: la red no los mide.

```bash
docker compose exec mapo_core python -m mapo_core.cli ambiental --crudos /app/data/crudos-ambiental --fuente renameca
```

Unos 25 s. Reemplaza `fuente_renameca_sitios`.

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

Los dos Excel de `gob.mx/conagua` ("Calidad del agua superficial" y "subterránea",
2012 a 2025), primera hoja. Cada una trae además un diccionario y las escalas de
calificación, que se reproducen en `calidad_generalidades_2025.pdf` (en los crudos).
Licencia: datos abiertos del gobierno federal; citar "Conagua, RENAMECA".

## Qué se guarda

| Columna | Qué es |
|---|---|
| `tipo`, `clave` | `superficial` o `subterranea` y la clave del sitio |
| `cuenca` | En superficial, la cuenca; en subterránea, el acuífero |
| `cuerpo`, `subtipo` | Cuerpo de agua y tipo (río, presa, pozo, brote...) |
| `periodo` | `2012-2025`: **cada fila resume el periodo**, no es una medición |
| `semaforo` | Verde, amarillo o rojo, como lo publica Conagua |
| `parametros` | JSON: por medición, `valor` y `calidad` |

`valor` se guarda tal cual: `<2` quiere decir "bajo el límite de detección de 2",
no cero ni dos. Los sólidos disueltos subterráneos traen dos calificaciones (para
riego y por salinidad): la segunda va en `calidad_2`.

Superficial: DBO, DQO, SST, coliformes fecales, *E. coli*, enterococos, oxígeno
disuelto (superficie, medio y fondo) y toxicidad (*Daphnia* y *Vibrio*).
Subterránea: alcalinidad, conductividad, sólidos disueltos, fluoruros, dureza,
coliformes fecales, nitratos, arsénico, cadmio, cromo, mercurio, plomo, manganeso
y hierro.

## Validación (2026-11-19)

- 5,033 sitios superficiales y 2,875 subterráneos, los renglones de los dos Excel;
  todos con coordenada dentro de México.
- Las calificaciones quedan emparejadas con su medición: en los 3,367 sitios con
  DBO numérica, la calificación guardada es la que da la escala de Conagua para
  ese valor (DBO ≤ 3 excelente, ≤ 6 buena, ≤ 30 aceptable, ≤ 120 contaminada, más
  fuertemente contaminada) en el 100 %. Los 167 con `<` están todos en excelente.
- Semáforo: superficial 2,089 verde, 1,211 amarillo, 1,402 rojo, 331 sin; subterránea
  1,225, 502, 1,026 y 122. Conagua publica porcentajes por año (2023: 50.9 % de 450
  sitios superficiales en rojo); este archivo resume 2012 a 2025 y no se compara
  con un año.

## Todos los monitoreos, año por año (sesión 32)

```bash
uv run scripts/renameca/xlsb_a_csv.py TODOS_LOS_MONITOREOS.xlsb ~/srv/mapo-crudos/ambiental/agua/renameca_monitoreos
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente renameca_historico
```

Remi bajó de Conagua `TODOS LOS MONITOREOS.xlsb` (108 MB), con cada muestreo de 2012 a
2025: hojas SITIOS (7,906), RESULTADOS (126,070 muestreos, una columna por parámetro) y
SIMBOLOGÍA (487 parámetros con nombre y unidad). El script lo pasa a CSV en formato largo
(un renglón por muestreo y parámetro con valor) y `renameca_historico.py` lo carga en
`fuente_renameca_historico_sitios`, `fuente_renameca_parametros` y
`fuente_renameca_resultados` (5,726,843 resultados).

Un resultado es un número, un límite o un texto. "<0.0002" (bajo el límite de detección,
2 millones de resultados) y ">24196" (más bacterias de las que el método cuenta) guardan
el límite en `valor` y el signo en `censura`: no son mediciones y no se promedian como si
lo fueran. "AUSENTE", "PRESENTE" o un color van en `texto`.

**El monitoreo se desplomó desde 2019:**

| Años | Sitios por año | Muestreos por año |
|---|---|---|
| 2013-2018 | 4,563 a 4,680 | 16,295 a 18,475 |
| 2019-2020 | 3,818 y 4,284 | 4,453 y 4,285 |
| 2021-2025 | 1,005 a 2,269 | 1,202 a 2,682 |

Comparar un sitio entre años sirve; comparar el país entre 2015 y 2023 compara redes
distintas.

## Límites

- **La tabla resumida no es serie de tiempo** (cada fila resume 2012-2025); la serie está
  en `fuente_renameca_resultados` (arriba).
- **No mide plaguicidas.** Ninguna fuente abierta los mide; entran como datos
  propios de un equipo.
- Un sitio en rojo dice que algún parámetro incumple, no cuál: para eso está
  `parametros`.
- Hay sitios del mismo cuerpo con claves distintas a lo largo de los años.
