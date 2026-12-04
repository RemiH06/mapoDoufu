# Tablas del SINA (Conagua)

Lo que el Sistema Nacional de Información del Agua publica en tablas y no está en otra
fuente que ya tengamos: agua renovable por estado, grado de presión, disponibilidad de
agua superficial por cuenca, unidades de riego, distritos de temporal tecnificado,
precipitación por región hidrológica, eficiencia de cloración por municipio y emergencias
hidroecológicas. Responde: **¿cuánta agua hay aquí, cuánta está comprometida, y qué tan
desinfectada llega?**

```bash
python -m mapo_core.cli ambiental --crudos /crudos --fuente sina   # la carpeta de crudos completa
```

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

`sinav30.conagua.gob.mx/Estadistico` está detrás de Incapsula y no deja bajar a los
programas: Remi los bajó en el navegador (2026-12-02), módulo por módulo, a
`ambiental/agua/sina/` de los crudos, con `MANIFIESTO.tsv`. Los cinco archivos de
precipitación anual se llamaban igual y se renombraron con su año (2017 a 2021).

| Tema | Nivel | Años | Qué trae |
|---|---|---|---|
| `agua_renovable` | estado | 2017-2021 | agua renovable (hm³/año), población, per cápita |
| `grado_presion` | región hidrológico-administrativa | 2019-2023 | volumen concesionado, agua renovable, grado de presión (%) |
| `disponibilidad_cuenca` | cuenca (757) | publicación vigente | escurrimiento, extracciones, disponibilidad media anual y clasificación |
| `unidades_riego` | región | ciclos 2018-2019 a 2022-2023 | superficie sembrada y cosechada, producción, rendimiento, valor |
| `temporal_tecnificado` | distrito | 2020-2024 | superficie y usuarios |
| `precipitacion` | región y nacional | 2017-2021 | lluvia mensual y anual (mm) |
| `precipitacion_normal` | región y estado | 1991-2020 | normal mensual y anual (mm) |
| `cloracion` | municipio | 2010 y 2023 | eficiencia de cloración (%) |
| `emergencia_hidroecologica` | municipio | 2018-2024 | cada evento: mortandad de peces, derrames, cuerpo de agua |

No se carga la disponibilidad por acuífero: es la misma publicación del DOF
(2023-11-09) que ya está en `fuente_acuiferos` (`acuiferos.md`). La normal nacional
mensual tampoco: está en la de región. El módulo "Salud" no responde; lo cubre
`morbilidad.md`.

## Qué se guarda

`fuente_sina`, formato largo: tema, nivel, clave, nombre, año, variable (el encabezado del
SINA en minúsculas y sin acentos) y valor; lo que no es número, en `atributos`. Los
municipios de cloración y de emergencias vienen por nombre y se empatan con el catálogo
del CNGMD como en las declaratorias (`declaratorias.md`). El SINA pone municipios
mexiquenses (Toluca, Ecatepec, Atlacomulco) bajo "Ciudad de México": si no empatan ahí se
buscan en el Estado de México y se anota en `atributos.estado_corregido`. Sin clave
quedan los dos San Juan y San Pedro Mixtepec, homónimos que el SINA no distingue.

## Validación (2026-12-02)

- 757 cuencas, las que reconoce Conagua.
- Agua renovable nacional (suma de los estados): 451,585 hm³/año en 2018 y 2019; 461,640
  desde 2020, cuando Conagua la revisó.
- Grado de presión 2023: Aguas del Valle de México 128.7 % (más concesionado que
  renovable), Península de Baja California 89.7 %.
- Cloración en Guadalajara: 81.8 % en 2010 y 93.4 % en 2023.
- Precipitación: es la referencia con que se midió el sesgo de ERA5-Land (`era5.md`).

## Límites

- Agregados por región hidrológico-administrativa (13) o por estado, salvo cloración y
  emergencias.
- Emergencias hidroecológicas: solo las que registró Conagua.
