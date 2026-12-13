# Sesión 59, primera parte: tablas ligadas al plano y mapas guardados (diciembre 2026)

2026-12-13. Entregas 59a y 59b de cuatro; combinar mapas (59c) y logística (59d) siguen en
`steps.md`.

## Qué se hizo

- **59a, tabla ligada** (`65f7481`, `docs/producto/tablas.md`). Las zonas candidatas de
  `/buscador` se eligen en la tabla y se ven en el plano, y al revés. Lo elegido se puede
  ocultar: sale de los dos y queda en "Oculto". `mapo_core` manda ahora todas las candidatas,
  no solo 20.
- **59b, mapas guardados** (`77ba4c5`, `docs/producto/mapas-guardados.md`). "Guardar en mapa" en
  `/buscador` y `/mapa`, la lista en `/mapas`, compartir con un equipo, aviso si una fuente se
  recargó desde que se guardó. Migración `create_mapas`.
- **59b, acetato "Zonas candidatas" en `/mapa`** (`docs/producto/buscador.md`). Lo que se
  preguntó en el buscador sigue en `/mapa` con "Seguir en el mapa", junto a los demás acetatos.
  Lo oculto no se descarga, salvo que se pida.

## Por qué así

- **Se guardan parámetros, no resultados.** Es lo mismo que ya validaba el enlace; un mapa
  guardado no es una puerta nueva de entrada de datos.
- **Nada se guarda solo** (decisión de Remi): "Guardar los cambios" y "Guardar copia".
- **El acetato reutiliza el módulo del buscador**, no lo copia. `Candidatas.montar/2` recibe lo
  que cambia entre las dos vistas (qué se pide, cómo se escribe el enlace, el prefijo de sus
  parámetros), así un arreglo en la tabla sirve para las dos.
- **Prefijo `c_` en el enlace:** `/mapa` ya usa `cerca` para el radio de Riesgos.
- **La geometría viaja con el acetato.** En el buscador la pone la coropleta, que siempre está;
  en `/mapa` se puede quitar.
- **Sin isócrona por renglón en `/mapa`:** ahí existe "Alcance en auto".

## Bugs que salieron

- Un mapa sin parámetros se guardaba: `validate_change` no corre cuando el valor es el de
  omisión (`%{}`).
- Con siete secciones, el membrete se partía en tres renglones en un teléfono acostado.
- En el celular, dos enlaces en la cabeza de la respuesta empujaban "Ver todo" fuera del papel.

## Validación

- `mix precommit`: 706 pruebas y 15 doctests; `pytest` de `mapo_core`: 2732.
- En navegador, escritorio y celular, sin errores en la consola: `scripts/capturas/tabla59.js`,
  `guardar59.js` y `zonas59.js`. Florerías en Zapopan con mínimo 4,000: 32 de 540 AGEB en las dos
  vistas. El CSV baja 6 renglones y dice que faltan 2 ocultos; con "Incluir lo oculto", los 8.
