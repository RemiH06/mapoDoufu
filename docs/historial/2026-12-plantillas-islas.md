# Sesión 50: pulido de las plantillas e islas lejanas

Hecha el 2026-12-09. Cierra los pendientes que dejó la 49 al volver `/riesgos` y
`/accesibilidad` tablas de `/mapa`, y el encuadre de los municipios con islas.

## Lo que se hizo

- **Descargar las tablas.** Con la tabla de Riesgos abierta, "Descargar" suma la gente por
  peligro (`riesgos_gente`: un renglón por peligro y lugar, sin geometría, con las fuentes de
  la tabla aunque el acetato no pinte nada). Con la de Servicios, las AGEB y localidades con
  `minutos_<servicio>` de todos (`servicios_minutos`, 725 renglones y 11 servicios en
  Zapopan), en lugar de la tabla del acetato con claves cortas. Las dos salen de lo que ya
  manda el servidor a los mapas chicos (`tablasDeTabla` en `mapas_chicos.js`).
- **Círculo en el plano**, en el selector de zona junto a "Dibujar en el plano": clic en el
  centro, clic en el borde, de 0.1 a 25 km, redondeado a 100 m (10 m bajo 1 km).
- **Otro servicio sin consultar.** Con la tabla de Servicios abierta, el plano grande pinta
  con los minutos de todos que ya llegaron a los mapas chicos; el servidor guarda solo las
  cifras por servicio, sin geometría, para rehacer la escala (`servicios_minutos`, se suelta
  al cerrar la tabla). En Zapopan, de centro de salud a supermercado: 126 ms, sin pedir nada
  a mapo_core. Antes eran segundos por consulta.
- **Islas lejanas** (`zona.sin_islas_sql`, "Islas lejanas" en `../producto/zona.md`): una parte
  de un municipio o estado fuera de la caja de su parte más grande ampliada medio grado y sin
  localidades del ITER no se dibuja, no encuadra y no entra en los promedios de ERA5 e INEGI
  Climas. Tecomán ya no se encuadra con Revillagigedo.

## Lo que se encontró

- **Socorro contaminaba el clima de Tecomán.** ERA5-Land toma la isla como tierra: su celda
  era 1 de las 7 de Tecomán, con viento v de -4.9 m/s (2020) contra -0.07 en tierra firme y
  un tercio de la lluvia. El viento medio de Tecomán salía del norte (v = -0.22) y el de
  Armería y Manzanillo del sur (+0.24, +0.17). ERA5 por hora (0.25°) no tenía el problema:
  su única celda es de tierra firme. Recargado en pruebas sin las islas: Tecomán queda con
  6 celdas, viento v de +0.31 (del sur, como sus vecinos), lluvia de 97 mm al mes (antes 89)
  y temperatura de 25.5 °C (antes 25.3). Manzanillo pasa de 12 a 11 celdas sin cambio en
  sus promedios (la de San Benedicto era mar). La recarga tardó 12.6 min en pruebas.
- **Guadalupe tiene gente:** 113 personas en el ITER (Tepeyac, Campamento Oeste). Se queda en
  San Quintín, que por eso se sigue encuadrando hasta -118.4°; pesa 2 de 323 celdas de
  ERA5-Land. Cedros (1,845) se queda en Ensenada.
- **Por caja, no por distancia:** la distancia exacta contra la costa de Ensenada tardaba 9 s
  al resolver la zona; la caja ampliada, 0.2 s. Con 1° en vez de 0.5° San Blas perdía dos de
  las cuatro Islas Marías y se quedaba con las otras dos.
- **Tipo de los mapas chicos:** los de Riesgos son `peligros`, no `riesgos`; la descarga los
  buscaba con el id del acetato y no encontraba nada.

## Producción

Desplegado `dab73f5` el 2026-12-09, salud bien. ERA5 (848 s) e INEGI Climas (164 s)
recargados en producción con 2,510 zonas cada una. Tecomán queda con 6 celdas de ERA5-Land y
viento v de +0.32 en 2020; Manzanillo con 11. La tabla de Riesgos de la ZMG abre sin cuenta
con 80 renglones de gente; la de Servicios cambia de servicio en 230 ms sin consultar.
