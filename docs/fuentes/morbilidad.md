# Enfermedades de origen hídrico (Anuario de Morbilidad, DGE)

Incidencia por estado y grupo de edad de las enfermedades que se transmiten por agua o
alimentos contaminados, de 2010 a 2025. Responde: **¿cuántos casos de diarrea, hepatitis
A o tifoidea se notifican aquí por cada 100 mil habitantes, y cómo ha cambiado?** No dice
la causa de cada caso ni es por municipio. Sustituye al módulo "Salud" del SINA, cuyo
servidor no responde.

```bash
uv run scripts/morbilidad/pdfs_a_csv.py ~/srv/mapo-crudos/ambiental/salud/morbilidad \
  ~/srv/mapo-crudos/ambiental/salud/morbilidad/morbilidad.csv
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente morbilidad
```

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

[Anuario de Morbilidad 1984-2025](https://epidemiologia.salud.gob.mx/anuario/html/index.html)
de la Dirección General de Epidemiología, sección "Incidencia por enfermedad, grupo de
edad y entidad federativa": un PDF por enfermedad y año en
`anuario/{año}/incidencia/enfermedad_grupo_edad_entidad_federativa/{clave}.pdf`. El
servidor deja bajar con un programa. Se bajaron 14 enfermedades de 2010 a 2025 (212 PDF;
no todas existen cada año): 001 cólera, 002 amebiasis intestinal, 003 absceso hepático
amebiano, 004 ascariasis, 005 shigelosis, 006 fiebre tifoidea, 007 giardiasis, 008
infecciones intestinales por otros organismos y mal definidas, 009 intoxicación
alimentaria bacteriana, 010 enterobiasis, 037 hepatitis A, 068 meningoencefalitis amebiana
primaria, 177 otras salmonelosis, 178 paratifoidea.

## Cómo se lee el PDF

Cada PDF es una tabla con un renglón por estado y uno de "TOTAL GLOBAL" (clave `00`): 11
grupos de edad y la incidencia total, por 100 mil habitantes. El texto plano no basta: los
miles van con coma o con espacio según el año ("29 980.17" en 2012) y a veces el PDF parte
un número en dos ("1 58.36"). `pdfs_a_csv.py` lee las palabras con su posición y junta las
piezas a menos de 4 puntos (entre columnas hay unos 20). Si un PDF no da los 32 estados y
el total, se detiene.

- "A/N" (ausencia de notificación), "S.N." (sin notificación: Quintana Roo en
  intoxicación alimentaria 2012 y 2013) y "N.A." quedan como nota con la tasa vacía,
  nunca cero.
- Cólera y meningoencefalitis de 2010 traen además una página de casos confirmados de los
  Sistemas Especiales de Vigilancia; se salta, porque los demás años solo traen casos
  probables de la notificación semanal y la serie debe ser la misma.
- El nombre de la enfermedad se guarda como lo da cada año: la paratifoidea cambió de
  A01.1-A01.4 a solo A01.1.

## Validación (2026-12-02)

83,952 renglones (212 PDF × 33 renglones × 12 columnas), sin repetidos. Infecciones
intestinales a nivel nacional: 4,542 por 100 mil en 2010, 4,235 en 2019, 2,020 en 2020 (la
caída de la pandemia, menos consultas) y 2,994 en 2025. Hepatitis A en Jalisco: de 32.6
en 2012 a 1.7 en 2025.

## Límites

- Casos probables notificados, no confirmados: cambian con la intensidad con que se
  busca y se consulta (2020).
- Por estado, no por municipio.
- Tasas: no se suman entre estados ni entre grupos.
