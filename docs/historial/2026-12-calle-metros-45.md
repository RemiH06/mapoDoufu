# Sesión 45: la copa revisada en producción y lo demás de la calle en metros

Hecha el 2026-12-08. Método en `../producto/caminabilidad.md`, "Calles en metros".

## Lo que se hizo

- **Copa en producción, fuera de Jalisco** (`scripts/capturas/copa45.js`, sin cuenta, contra
  la URL pública): Monterrey, Cuauhtémoc, Nezahualcóyotl y Guadalajara, escritorio y celular,
  claro y oscuro, sin errores. Las clases cuadran con lo que se sabe de cada lugar: en la
  Cuauhtémoc, 471 manzanas con más de la mitad de su banqueta bajo copa (Roma, Condesa,
  Hipódromo) y el Centro pálido; en Nezahualcóyotl, ninguna manzana pasa de la mitad.
- **`/mapa`:** en "Calles en metros", banqueta, rampa, paso peatonal, árboles y paso
  restringido en metros de frente, de su lado, en cuatro clases con nombre y con la cita del
  censo y del Marco. En `mapo_core`, los indicadores `<elemento>_metros` sobre
  `fuente_frentes_manzana`, ya cargada en la sesión 43: no hubo que recalcular ni cargar.

## Bugs y callejones

- Las capturas contra producción por `127.0.0.1:1865` no conectan LiveView (el servidor
  revisa el origen): van por `https://mapo.remlam.dev`.
- En tema oscuro las rampas secuenciales van al revés (más es más claro, `escala.ex`): una
  captura oscura parece invertida y no lo está.

## Validación

- pytest: 2,630 (1 nueva en `test_calles.py`). `mix precommit`: 671 (1 nueva en
  `calle_test.exs`).
- Navegador real en pruebas (`scripts/capturas/calle45.js`), Guadalajara, escritorio y celular,
  claro y oscuro, sin errores: banqueta en todo su frente en 10,739 manzanas de 13,832; paso
  restringido en ninguna parte de su frente en 11,855.
