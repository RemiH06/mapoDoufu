# Marginación urbana 2020 (CONAPO)

El índice y el grado de marginación urbana de CONAPO por AGEB urbana, con sus 11
indicadores del censo 2020 (educación, salud, vivienda y bienes). Responde: **¿cuánta gente
de esta zona vive en AGEB de marginación alta o muy alta?** En `/perfil`, en la cédula, junto
al rezago social de CONEVAL y sin juntarse con él (`../producto/perfil.md`).

```bash
uv run scripts/conapo/imu_a_csv.py imu_2020_ageb.zip imu_2020_ageb.csv   # el .xls a CSV
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente marginacion
```

## De dónde sale

`IMU_2020.zip` de los datos abiertos de CONAPO
(`https://conapo.segob.gob.mx/work/models/CONAPO/Datos_Abiertos/Marginacion/IMU_2020.zip`,
en `scripts/crudos-ambientales.tsv`; página: Índices de marginación 2020). Trae un `.xls`
de 40 MB; `mapo_core` no lee ese formato, así que `scripts/conapo/imu_a_csv.py` (pandas y
xlrd, con `uv`, fuera de la imagen) lo pasa a `marginacion/imu_2020_ageb.csv` en los
crudos. La clave de AGEB se lee como texto (trae letras y ceros a la izquierda).

## Qué se guarda

`fuente_marginacion_ageb`: por AGEB, la población, el índice (`IM_2020`), el grado (muy
bajo a muy alto) y los 11 indicadores en %, en `indicadores`. 50,790 AGEB del país: 9,292
muy bajo, 14,105 bajo, 13,209 medio, 8,274 alto y 5,910 muy alto.

## Cómo se cuenta en la zona

Como el rezago social (`perfil.por_grado`): de municipios enteros, la población que publica
CONAPO por grado; de una colonia, un CP o un dibujo, la de cada AGEB repartida por la parte
de su área dentro. Guadalajara: 18 % de la gente en AGEB de marginación muy baja, 49.5 %
baja, 31.8 % media y 0.8 % (10,432 personas en 4 AGEB) alta. Con el rezago social de
CONEVAL, el mismo municipio da 5.4 % en grado medio y ninguna AGEB alta: miden cosas
parecidas con indicadores distintos, y por eso van por separado.

## En `/mapa`

El acetato "Rezago y marginación" pinta el grado de CONAPO de cada AGEB de la zona en cinco
clases fijas (`../producto/escalas.md`, "Grados"); `grado=marginacion` en el enlace. Juárez
(Chihuahua): 129 AGEB muy bajo, 175 bajo, 226 medio, 31 alto, 18 muy alto y 91 sin dato.

## Límites

- Solo AGEB urbanas: la gente del campo no entra.
- Es un índice compuesto de CONAPO: Mapo lo muestra por grado como lo publica, no lo
  recalcula ni lo junta con otros.
