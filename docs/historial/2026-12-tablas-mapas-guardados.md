# Sesión 59: tablas ligadas al plano, mapas guardados y combinados (diciembre 2026)

2026-12-13. Desplegada (`ff4a53a`) y cargada en producción el mismo día: 754,965 manzanas de 23
metrópolis en las tres tablas, los tres mosaicos y el inventario. Revisado ahí sin cuenta: copa y 3D de
Campeche, altura de Saltillo y copa de Guadalajara, sin errores.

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
- **59c, combinar dos mapas** (`docs/producto/mapas-guardados.md`). Agregar (los acetatos de los
  dos, preguntando donde chocan) y cruzar (los criterios de los dos, por lugar).
- **59d, logística** (`docs/producto/logistica.md`). El plan va en el enlace y se guarda; dos
  planes se ven juntos, cada uno con su flota, o se recalculan en uno. El cálculo se cancela.
- **59e, la tabla ligada en las demás** (2026-12-15, `docs/producto/tablas.md`). Los lugares de una
  meta o de un cruce, que solo tenían cifras por criterio; los municipios de las matrices de Riesgos
  y de Servicios; y en `/perfil`, enlaces de las zonas parecidas al mapa.
- **El viento del 3D cubre toda la vista** (`4093ca9`, `docs/producto/caminabilidad.md`): era un
  cuadro de 1 km que se quedaba donde se prendió.

- **Campeche con calor, dosel, altura, sombra y 3D** (`docs/producto/caminabilidad.md`,
  "Campeche"): 23 metrópolis y 754,965 manzanas.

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

- **El cruce es una meta.** `metas.py` ya evaluaba criterios por separado sobre los mismos
  lugares; solo le faltaban los dos de las zonas candidatas, que reutilizan sus minutos
  guardados (`zonas.minutos_de_agebs`). El plano, la cinta y la cita son los de las metas.
- **No se hicieron varias copias de un acetato.** Dos giros a la vez pedían cambiar el plano, la
  mesa y el enlace; con el cruce se contestan sin eso.
- **Cerca o lejos se pregunta** en servicios y riesgos: el acetato pinta los dos lados, y escoger
  uno en silencio cambiaría la respuesta.

- **Recalcular juntos se midió antes de ofrecerlo** (Remi quería las dos): de 6 a 14 s con hasta
  150 paradas. Lo que lo limita es el tope de la hoja, no el tiempo.
- **"Ver juntos" es otra vista, no otro modo de la hoja:** la hoja edita un plan; ahí no se edita
  nada y cada plan conserva su flota.
- **Abrir un plan lo recalcula.** Un mapa guarda parámetros, y los precios cambian.

- **Un municipio oculto se tapa con papel,** no se filtra: los peligros no dicen de qué municipio
  son y sus polígonos cruzan de uno a otro. El papel da lo mismo en todos los acetatos.
- **Las zonas parecidas, con enlace y no con plano al lado:** salen de todo el país, y un plano
  con 12 municipios sueltos dice poco. En `/mapa` ya se comparan con sus acetatos.

## Bugs que salieron

- **59e:** el renglón elegido de la matriz pintaba sus celdas, cuyo color es la cifra, y dejaba
  texto blanco sobre rosa. Las pruebas pasaban; salió en la captura.

- Un mapa sin parámetros se guardaba: `validate_change` no corre cuando el valor es el de
  omisión (`%{}`).
- Con siete secciones, el membrete se partía en tres renglones en un teléfono acostado.
- En el celular, dos enlaces en la cabeza de la respuesta empujaban "Ver todo" fuera del papel.

- El viento no seguía al plano: la sombra y la rejilla de obstáculos solo se rehacían al llegar
  mosaicos nuevos, y al moverse sobre los ya cargados no llega ninguno.

- **Al abrir `/mapa` con una cinta, la zona no se recentraba** y la consola decía `Invalid LngLat
  (NaN, NaN)`. El encuadre de la zona no dice `maxZoom`, y `maxZoom: undefined` en `fitBounds` no es
  lo mismo que no ponerlo: MapLibre lo vuelve NaN. Venía de la sesión 58.
- **Cero donde no había dato.** La copa de Campeche salía en 25 % de las manzanas, contra 84 % en
  Mérida. La fuente (CHMv2) trae una máscara de lo que no vio y se leía como "sin árboles"; y
  8,889 manzanas alejadas no tenían mosaico de edificios y salían con 0 edificios. Corregido en
  las 23 con `arboles_relieve.py --paso mascara`: solo cambian celdas que se quedan vacías.

## Validación

- 59e en producción (`7ad6520`, 2026-12-15), sin cuenta: elegir y ocultar en la meta, en Riesgos y en
  Servicios. La descarga y `/perfil` no se revisaron ahí.
- 59e: `mix precommit`, 766 pruebas y 15 doctests; `pytest`, 2779. En navegador,
  `tabla59e.js` y `similares59e.js`, y otra vez `zonas59.js` y `combinar59.js`, que dieron lo mismo
  que antes. ZMG, meta "escuela": 306 lugares; el CSV sin 2 ocultos. Sin Zapopan ni Tlaquepaque,
  las descargas con permiso bajan de 486 a 265.

- Planes: `scripts/capturas/planes59.js`, en escritorio y celular. Guadalajara 52.6 km y Zapopan
  30.4 km por separado; recalculados en uno, 72.2 km. En escritorio la consola deja dos "Error" de
  MapLibre justo al cambiar de página; no se siguió de dónde salen.
- Cruce de Zapopan con los criterios de las florerías: las mismas 78 AGEB que da el buscador, una
  por una. En navegador, `scripts/capturas/combinar59.js` y `viento59.js`, en escritorio y celular.

- `mix precommit`: 706 pruebas y 15 doctests; `pytest` de `mapo_core`: 2732.
- En navegador, escritorio y celular, sin errores en la consola: `scripts/capturas/tabla59.js`,
  `guardar59.js` y `zonas59.js`. Florerías en Zapopan con mínimo 4,000: 32 de 540 AGEB en las dos
  vistas. El CSV baja 6 renglones y dice que faltan 2 ocultos; con "Incluir lo oculto", los 8.
