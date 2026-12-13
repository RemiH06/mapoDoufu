# Tres puntos por AGEB en las zonas candidatas (sesión 58, 2026-12-13)

**Problema.** Los minutos al negocio más cercano salían de un punto por AGEB
(`ST_PointOnSurface`), que podía caer en un coto, un parque o un baldío. La AGEB 1193 de
Zapopan daba 5.4 minutos a la florería más cercana; desde todas sus manzanas habitadas son 3.9.

**Qué se hizo.** `consultas.puntos_habitados` da tres puntos por AGEB en manzanas con gente,
repartidos por población, y `zonas.minutos_a_negocios` se queda con el de minutos medianos y con
su ubicación, de donde sale la isócrona de "ver zona". El cruce de datos propios usa la misma
función, así que sus minutos también cambian. `minutos_por_calle` no se tocó: la accesibilidad
guardada de los 32 estados sigue igual.

**Cómo se decidió.** Contra las 13,973 manzanas habitadas de Zapopan (minutos medianos por
población), con florería, farmacia y supermercado:

| | Un punto (antes) | Uno habitado | Tres | Cinco |
|---|---|---|---|---|
| Error medio, en minutos | 0.45 a 0.48 | 0.33 a 0.34 | 0.21 a 0.22 | 0.13 a 0.15 |
| AGEB con más de 1 minuto de error (de 540) | 53 a 66 | 26 a 34 | 10 a 12 | 4 a 6 |
| Candidatas equivocadas (sobran más faltan) | 27 a 42 | 23 a 41 | 12 a 22 | 10 a 18 |

Mover el punto a una manzana habitada, sin agregar más, casi no corrige las candidatas de
florería ni de supermercado. Cinco puntos mejoran poco más que tres y en Jalisco tardan unos 4
segundos más.

**Cuánto tarda ahora** la primera vez (después queda en memoria, 20 ms o menos): Zapopan 2 s, la
zona metropolitana de 5 a 7 s, Jalisco entero de 10 a 12 s. Phoenix espera hasta 60 s. El lote
sigue siendo de 25 orígenes, ahora puntos, así que el tope de celdas de `osrm-routed` no cambia.

**Detalles.**
- Una manzana muy poblada puede llevar dos o los tres puntos: quitar las repeticiones le
  restaría el peso que le toca.
- Con dos puntos con ruta cuenta el de menos minutos: la mediana siempre es un punto medido, no
  un promedio entre dos lugares.
- Sin manzanas con gente (354 AGEB de Jalisco) se queda el punto de antes, y la pantalla lo dice.

**Pruebas.** `test_un_coto_no_arrastra_a_su_ageb` y `test_los_puntos_van_donde_vive_la_gente`.

## La isócrona del buscador no se dibujaba

Salió al revisar en el navegador. Desde los alcances apilados de `/mapa` (`8e67039`), el plano
espera una lista `isocronas`, y `/buscador` seguía mandando un solo polígono: "Ver" en una zona y
"¿cuántos hay cerca?" daban las cifras, pero el mapa fallaba en la consola y no dibujaba nada. Las
pruebas no lo veían porque comprobaban la forma vieja del mensaje.

- Las capas de la respuesta viven ahora en `BuscadorLive.Capas`, con la forma que dibuja
  `_isocrona` y su prueba (`capas_test.exs`).
- El plano no se acerca más de zoom 15 a una isócrona: con 2 minutos puede ser casi un punto y
  dejaba la vista a 50 m de escala, sin contexto.

Revisado en pruebas con `scripts/capturas/puntos58.js`, en escritorio y celular, sin errores de
consola.

## En producción

Desplegada (`29a64a8`) el 2026-12-13. La API da lo mismo que en pruebas: 78 candidatas para florería y
43 para farmacia en Zapopan, la AGEB 1193 a 4.13 minutos, de 2.3 a 2.8 s la primera vez y 10 ms
después. `/mapa` con uno y dos alcances, sin cuenta, en escritorio y celular, sin errores de consola
(`scripts/capturas/prod58.js`). En `/buscador`, que pide cuenta, Remi
comprobó que "Ver" dibuja la isócrona.
