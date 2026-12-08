# Sesión 41: sombra con árboles y relieve

Hecha entre el 2026-12-07 y el 2026-12-08, desplegada (`4451ecb`) y cargada en producción
la madrugada del 8 (las trece metrópolis, 567,775 manzanas, por una cadena nocturna en
Pixilate: de 12:52 a 3:21). La sombra de la banqueta por manzana suma la de los
árboles (altura de copa de Meta y WRI, 1 m) y la del relieve (Copernicus GLO-30), cada una por
separado y todo junto. Método y cifras de la ZMG en `../producto/caminabilidad.md`, "Sombra con
árboles y relieve".

## Lo que se hizo

- `scripts/caminabilidad/arboles_relieve.py`: pasos `relieve`, `copa` y `sombra`; usa las
  alturas y funciones de `edificios.py` (a `_sombra` se le pasa la resolución, para los cerros
  a 30 m).
- `mapo_core`: tabla `fuente_sombra_total_manzana`, carga `--fuente sombra_total`
  (`sombra.cargar_total`), indicadores `copa` y `sombra_{arboles,relieve,total}_{hora}` y la
  fuente `sombra_total` en el catálogo de `/datos`.
- `/mapa`: en "Calle a pie", "Sombra de" al elegir una hora y "Banqueta bajo copa de árboles";
  la sombra de todo junto cita a sus tres fuentes.

## Bugs y callejones

- Los mosaicos de Meta no tienen reducciones y vienen en tiras del ancho del mosaico: leerlos
  por cuadros bajaría las mismas tiras muchas veces. Se leen por franjas del ancho de la ciudad.
- Copernicus es modelo de superficie: sin la apertura, los edificios contarían dos veces.

## Validación

- La sombra de edificios recalculada es idéntica a la de la sesión 37 en las 61,499 manzanas
  de la ZMG.
- `pytest` (pruebas nuevas de lectura y de la capa) y `mix precommit` (667), con una prueba del
  selector, la clave pedida, las tres citas y el enlace.
- En producción, Guadalajara da 13,416 manzanas con dato en la sombra de todo junto, las
  mismas que en la de edificios.
