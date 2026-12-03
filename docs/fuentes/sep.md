# Escuelas (Catálogo de Centros de Trabajo de la SEP)

Todas las escuelas y oficinas del sistema educativo con su punto, nivel, turnos y
sostenimiento. Responde: **¿dónde están las escuelas públicas de cada nivel, también las
del campo?** Es el destino de las escuelas en `/accesibilidad` desde la sesión 32: DENUE
trae casi solo las de las ciudades.

```bash
python -m mapo_core.cli ambiental --crudos /crudos --fuente sep   # la carpeta de crudos completa
```

## De dónde sale

`cnct2026.csv` del conjunto "Catálogo de Centros de Trabajo SEP" en
[datos.gob.mx](https://www.datos.gob.mx/dataset/catalogo_centros_trabajo_sep), 198 MB,
UTF-8. El servidor (`repodatos.atdt.gob.mx`) responde 403 a los programas: se baja en un
navegador y va a `~/srv/mapo-crudos/sep/` de Pixilate. 366,205 claves de centro de
trabajo: escuelas, planteles de media superior, CONAFE, supervisiones, bibliotecas y
oficinas.

## Qué se guarda

`fuente_sep_escuelas`, una fila por clave (CCT): nombre, estado (los dos primeros
caracteres de la clave), municipio y localidad por nombre (el catálogo no trae sus
claves), ámbito (urbano o rural), sostenimiento, tipo, nivel (preescolar, primaria,
secundaria, media superior y otros), subnivel, turnos (de 1 a 3) y punto. 1,971
coordenadas caen fuera de México y quedan sin punto.

Para `/accesibilidad` cuentan las de tipo "escuela" o "plantel (media superior)",
públicas y con punto; las claves en el mismo punto (varios turnos o niveles en un edificio)
son un solo destino (`sep_escuelas.destinos`).

## Validación (2026-12-02)

Escuelas públicas de básica contadas por turno, como cuenta la SEP, contra "Principales
cifras" del ciclo 2025-2026 (`../producto/accesibilidad.md`):

| Municipio | SEP, Principales cifras | Catálogo (por turno) | DENUE |
|---|---|---|---|
| Guadalajara | 873 | 857 | 801 |
| Zapopan | 779 | 764 | 649 |
| Puerto Vallarta | 246 | 246 | 217 |
| Arandas | 171 | 171 | 46 |
| Bolaños | 80 | 79 | 3 |
| Mezquitic | 218 | 218 | 5 |

En el país, públicas con punto: 89,145 primarias, 75,016 preescolares, 37,915
secundarias y 13,587 planteles de media superior.

## Límites

- El catálogo no dice si la escuela tiene alumnos este ciclo: una escuela registrada que
  ya no opera cuenta como destino.
- Municipio y localidad vienen por nombre, sin clave.
- Las coordenadas las captura cada estado; unas caen fuera de su estado y se descartan
  al calcular (se dice en los avisos de la carga).
