# Sesión 43: calles en metros y alumbrado de la calle

Hecha el 2026-12-08. Lo que vio el censo en cada frente de manzana, ahora en metros con la
línea de cada frente del Marco Geoestadístico 2020, y el alumbrado de la calle con los dos
lados juntos. El conteo de árboles por cuadra se intentó y se descartó. Método y cifras en
`../producto/caminabilidad.md`, "Calles en metros".

## Lo que se hizo

- `scripts/crudos-ambientales.tsv`: los 32 zips del Marco Geoestadístico 2020 (`marco/2020`).
- `scripts/caminabilidad/calles.py --paso frentes`: por estado, el censo con las líneas de los
  frentes; por manzana, metros de calle y de cada elemento, y el alumbrado de la calle.
- `mapo_core`: tabla `fuente_frentes_manzana` (`esquema/14_calles.sql`), carga
  `--fuente frentes` (`calles.py`), indicador `alumbrado_calle` y la fuente `frentes` en el
  catálogo de `/datos`.
- `/mapa`: en "Calle a pie", el grupo "Calles en metros" con "Alumbrado en la calle, de
  cualquier lado", en cuatro clases con nombre; cita al censo y al Marco.

## Bugs y callejones

- **Árboles contados, descartado.** Contar la cima de cada copa de la altura de Meta y WRI a
  1 m en la banqueta de cada cuadra da una mediana de 0.38 árboles por 100 m en la ZMG (versión
  2), y encuentra 7 % de los árboles de banqueta de OSM a 3 m. Las copas de banqueta se juntan.
  De paso: la versión 1, la de la sesión 41, ve la mitad de copa que la 2 en las calles.
- Con pyogrio, el filtro `where` solo ve las columnas que se leen: sin `CVE_MUN` en
  `columns`, el filtro por municipio daba cero filas sin error.
- INEGI responde 200 con HTML a un archivo que no existe: los nombres de los 32 zips se
  comprobaron por sus primeros bytes (`PK`).
- Entre SSH y WSL, los `&` de una URL se pierden: las consultas con varios parámetros van en
  un guion copiado.

## Validación

- Empate del censo con el Marco: todos los frentes de calle tienen su línea salvo 368 de
  Hidalgo, 333 de Tlaxcala y 99 de Michoacán. 1,505,014 manzanas en el país.
- pytest: 2,629 (3 nuevas en `test_calles.py`). `mix precommit`: 670, con la prueba del
  alumbrado de la calle en `calle_test.exs`.
- Navegador real en pruebas (`scripts/capturas/alumbrado43.js`), escritorio y celular, claro y
  oscuro, sin errores: Guadalajara con 7,517 manzanas con todas sus calles alumbradas, contra
  2,121 con todos sus frentes en la lectura del censo tal cual.
- ZMG: con el alumbrado de la calle, 78.7 % de los metros de frente tienen alumbrado (55.9 %
  de su lado), y 45.7 % de las manzanas tiene todas sus calles alumbradas (18.4 %).
