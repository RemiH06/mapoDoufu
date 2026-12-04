# Declaratorias de emergencia y de desastre (Protección Civil)

Cada declaratoria de emergencia (desde 2018) y de desastre (desde 2019) publicada en el
DOF, con el fenómeno, el evento y los municipios que cubre. Responde: **¿cuántas veces y
por qué se ha declarado emergencia o desastre en este municipio?** Es lo que sí pasó;
los ciclones (`ciclones.md`) y las susceptibilidades dicen lo que puede pasar.

```bash
python -m mapo_core.cli ambiental --crudos /crudos --fuente declaratorias   # la carpeta de crudos completa
```

Se ve en `/riesgos` ("Lo que ha pasado cerca", con su liga al DOF y cómo se empató cada
municipio), en la matriz como conteo sin color y en el acetato "Riesgos" de `/mapa`
(`../producto/vista-riesgos.md`).

## De dónde sale

Los dos CSV de la Coordinación Nacional de Protección Civil (SSPC) en
[datos.gob.mx, gestión de riesgos](https://www.datos.gob.mx/dataset/gestion_riesgos):
`declaratorias_emergencia_4to_trim_2025.csv` (193 declaratorias; trae población afectada,
insumos entregados y costo) y `declaratorias_desastre_4to_trim_2025.csv` (122). datos.gob.mx
bloquea a los programas: se bajan en un navegador a `ambiental/riesgo/declaratorias/` de
los crudos. Están en UTF-8 bien formado.

## Qué se guarda

- `fuente_declaratorias`: una por declaratoria (`emergencia-12`, `desastre-7`): estado,
  año, fenómeno, evento, la celda de municipios tal cual, cuántos dice que son, fecha y
  liga del DOF, y en las de emergencia la población afectada y el costo total.
- `fuente_declaratorias_municipios`: un renglón por municipio cubierto, con la clave si
  empató y cómo (`empate`).

Los municipios vienen por nombre en una celda ("Las Choapas; Acayucan; ... y
Tlaco-talpan"). Se separan por `;` o `,` y se empatan contra el catálogo nacional del
CNGMD 2025 (los 2,478, los mismos que tienen polígono en Mapo desde el 2026-12-04), en este orden:

1. **exacto**, sin acentos ni puntuación, también sin el guion de un corte de palabra;
2. **parcial**, el único del estado que empieza con el nombre o lo contiene ("Cintalapa"
   de Figueroa, "Heroica Ciudad de Juchitán de Zaragoza");
3. **aproximado**, el único con parecido de 0.88 o más (errores de captura: "Puerta
   Vallarta", "Simojobel", "Tzimín");
4. si nada, partido en " y ".

Más una tabla corta de equivalencias comprobadas (`declaratorias.EQUIVALENCIAS`): los
homónimos de Oaxaca por distrito (San Juan Mixtepec 208 y 209, San Pedro Mixtepec 318 y
319), Solidaridad (hoy Playa del Carmen), Villa de Tututepec y Tezoatlán, cuyo nombre
oficial lleva una coma. Un nombre repetido dentro de un estado no empata por nombre.

La emergencia 183 (Oaxaca, 2022) trae "Oaxaca de Juárez" en la columna del año: el año se
toma del boletín (`BDE-006-2022`).

## Validación (2026-12-02)

314 declaratorias, 3,077 municipios cubiertos: 2,987 empates exactos, 23 parciales, 45
aproximados (revisados uno por uno: todos son el municipio correcto; "Mazatlán" en
Sonora es Mazatán) y 22 sin empatar (0.7 %): homónimos sin distrito, nombres pegados
sin separador ("Atoyac de Álvarez Benito Juárez Coyuca de Benítez...") e ilegibles. En
19 declaratorias el número de municipios que dice el CSV no es el de los empatados.

## Límites

- Una declaratoria cubre el municipio entero: no dice qué parte se afectó.
- Antes de 2018 (emergencias) y 2019 (desastres) no hay; la serie larga está en el
  sistema de consulta de CENAPRED, que se pide por correo.
- Los empates aproximados se guardan como tales (`empate`): si una cifra importa,
  revisarlos.
