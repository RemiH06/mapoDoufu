# Fenómenos geológicos (INEGI)

Dónde se han registrado deslizamientos, sismos, volcanes, inundaciones, grietas por
hundimiento y erosión de playas. Responde: **¿qué ha pasado cerca de esta zona?** No
responde qué tan probable es que pase: son inventarios de lo observado, no mapas de
susceptibilidad ni un índice de riesgo.

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente geologia
```

## De dónde sale

Del sitio de INEGI (Geografía, geología), bajados a mano a `ambiental/inegi/geologia/`:

- **Inventario Nacional de Fenómenos Geológicos, tercera edición**
  (`inventario_fenomenos_geologicos_v3.zip`): movimientos en masa, sismos, aparatos
  volcánicos, inundaciones, sitios de información y subsidencia (líneas y puntos,
  actualizada a 2023).
- **Susceptibilidad al fenómeno de erosión costera 2012-2022**
  (`susceptibilidad_erosion_costera_250k.zip`): se toma la tasa de erosión de playas.

En Lambert y UTM de ITRF 2008, DBF en UTF-8; `crudos.shapefile_en_zip` los pasa a
grados. No se cargan el conjunto de movimientos en masa 2012-2022 ni la subsidencia de
2012 (el inventario de 2023 los incluye) ni los de infraestructura, geomorfología y
transectos costeros.

## Qué se guarda

`fuente_fenomenos_geologicos`, un renglón por registro, con su capa, tipo, clase,
magnitud, año y todos sus atributos originales (`atributos`, sin los "N/D"):

| Capa | Registros | Tipo / clase | Magnitud | Años |
|---|---|---|---|---|
| `sismo` | 172,423 | — / intensidad | magnitud | 1696-2020 |
| `movimiento_masa` | 32,375 | flujo, deslizamiento, caído, reptación / clase | — | 1970-2021 |
| `volcan` | 3,491 | domo, cono de ceniza, estratovolcán... / condición | — | — |
| `erosion_playa` | 3,253 | condición (acreción, erosión...) / calificación | tasa en m² por año | — |
| `subsidencia_linea` | 3,049 | causa / intensidad | — | 1945-2021 |
| `subsidencia_punto` | 2,100 | causa / intensidad | — | 1945-2018 |
| `inundacion` | 374 | factor / magnitud | — | 1629-2018 |

## Validación (2026-12-02)

- Sismos históricos en su lugar y con su magnitud: Jalisco 1932 (8.2), Michoacán
  1985-09-19 (8.1), Colima-Jalisco 1995 (8.0), Guerrero-Oaxaca 1899 (8.4, estimada).
- La tasa de erosión es superficie, no retroceso: el diccionario de INEGI la define en
  m² por año (mediana 1, percentil 90 de 2,465, máximo 503,892 en Punta La Disciplina,
  Campeche, condición "intensa").
- 1,777 epicentros caen fuera de México (en el mar o en Centroamérica): son del catálogo
  y se quedan.

## Límites

- **Los sismos de 2014 en adelante no traen magnitud:** INEGI los tomó del Servicio
  Sismológico Nacional sin ella ("N/D" en los 56,556 de 2017 y 2018, también los de
  septiembre de 2017). Para magnitudes recientes hace falta el catálogo del SSN o el de
  USGS.
- Un inventario registra lo que alguien reportó: donde nadie midió, no hay registro, y
  eso no quiere decir que no pase.
