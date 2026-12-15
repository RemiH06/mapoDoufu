# Sesión 61: mapas ligados (diciembre 2026)

2026-12-15. Un mapa guardado puede seguir a otro en una sola dirección. Cómo se usa, en
`docs/producto/mapas-guardados.md`, "Mapas ligados".

## Qué se hizo

- Pantalla para ligar (`/mapas/ID/seguir`), con las partes que se siguen.
- Aviso al abrir el mapa y en la lista cuando el original cambió, con qué partes.
- En "Guardar en mapa": "Traer los cambios", cómo va cada parte, "Volver a lo del original" y
  "Dejar de seguirlo".
- Migración `add_sigue_to_mapas`: dos columnas nuevas, ninguna existente cambia.

## Por qué así

- **Aviso con botón, por partes, gana lo propio y se queda con lo último** (decisiones de Remi).
  La automática queda fuera: rompería que nada se guarda solo.
- **Mezcla de tres y no una marca de "propio".** Se guarda cómo estaba el original al traerlo y se
  compara. Con eso se sabe qué se tocó sin vigilar cada cambio, y deshacerlo a mano vuelve a seguir.
- **Ligar siempre hace un mapa nuevo.** Así un ciclo no se puede formar ni por cadena, y no hay que
  buscarlo. Ligar uno que ya existe obligaría a decidir cada diferencia desde el principio.
- **Lo oculto es una parte aparte.** Junto a su acetato, ocultar algo en la versión limpia habría
  soltado los criterios, que es justo lo que esa versión quiere seguir.
- **Solo entre mapas de la misma vista.** Un plan de reparto que siga las zonas de un mapa pide
  decidir cómo una zona se vuelve paradas; es otra función.

## Bug que salió

- "Volver a lo del original" en una parte que ya se seguía tronaba: el error se leía como si fueran
  parámetros. Lo encontró una prueba.

## Validación

- `mix precommit`: 785 pruebas y 15 doctests. `mapo_core` no cambió.
- En navegador, `seguir61.js` (ligar, cambiar el original, traer, tocar, volver y borrar el original)
  en escritorio claro y en celular claro y oscuro; `ciudades61.js` en escritorio: los criterios de
  Zapopan seguidos desde Guadalajara, en `/buscador` y `/mapa`. Sin errores de la página. La consola
  deja el "Error" de MapLibre al cambiar de página, que ya salía en la 59.
