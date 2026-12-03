# Fenómenos geológicos (INEGI)

Dónde se han registrado deslizamientos, sismos, volcanes, inundaciones, grietas por
hundimiento y erosión de playas. Responde: **¿qué ha pasado cerca de esta zona?** No
responde qué tan probable es que pase: son inventarios de lo observado, no mapas de
susceptibilidad ni un índice de riesgo.

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente geologia
python3 scripts/sismos/bajar_usgs.py ~/srv/mapo-crudos/ambiental/riesgo/sismos
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente sismos_usgs
```

Sismos (los dos catálogos por separado), movimientos en masa, grietas y hundimientos y
volcanes se ven en `/riesgos` ("Lo que ha pasado cerca") y en el acetato "Riesgos" de
`/mapa` (`../producto/vista-riesgos.md`).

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

- **Sismos de USGS** (ComCat, API FDSN, dominio público), magnitud 2.5 o más en el
  recuadro de México (14° a 33.5° N, 119° a 86° O), desde 1900, un CSV por año en
  `ambiental/riesgo/sismos/` (`scripts/sismos/bajar_usgs.py`). Completan las magnitudes
  que el inventario de INEGI no trae de 2014 en adelante.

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
| `sismo_usgs` | 54,975 | tipo de magnitud (mww, mb...) / revisado o automático | magnitud | 1900-2026 |

Cada carga reemplaza solo sus capas: recargar el inventario no borra los de USGS ni al
revés. De los 55,836 eventos que da USGS, 861 no son sismos (voladuras de cantera,
explosiones) y no se cargan.

## Validación (2026-12-02)

- Sismos históricos en su lugar y con su magnitud: Jalisco 1932 (8.2), Michoacán
  1985-09-19 (8.1), Colima-Jalisco 1995 (8.0), Guerrero-Oaxaca 1899 (8.4, estimada).
- La tasa de erosión es superficie, no retroceso: el diccionario de INEGI la define en
  m² por año (mediana 1, percentil 90 de 2,465, máximo 503,892 en Punta La Disciplina,
  Campeche, condición "intensa").
- USGS: Michoacán 1985-09-19 (8.0; el SSN lo da en 8.1), Tehuantepec 2017-09-08 (8.2),
  Puebla 2017-09-19 (7.1), Michoacán 2022-09-19 (7.6); 12,662 sismos de 2014 en adelante.
- 1,777 epicentros caen fuera de México (en el mar o en Centroamérica): son del catálogo
  y se quedan.

## Límites

- **Los sismos del inventario de 2014 en adelante no traen magnitud:** INEGI los tomó del
  Servicio Sismológico Nacional sin ella ("N/D" en los 56,556 de 2017 y 2018). Para
  magnitudes recientes, la capa `sismo_usgs`. USGS solo registra desde 2.5 y su magnitud
  puede diferir unas décimas de la del SSN; los dos catálogos no se suman (el mismo
  sismo está en los dos).
- Un inventario registra lo que alguien reportó: donde nadie midió, no hay registro, y
  eso no quiere decir que no pase.
