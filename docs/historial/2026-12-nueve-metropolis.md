# Sesión 57: nueve metrópolis más

Hecha el 2026-12-12. Calor, dosel, altura, sombra (edificios, árboles y relieve), 3D y noche en
La Laguna, Mexicali, Saltillo, Chihuahua, Culiacán, Cuernavaca, Morelia, Villahermosa y Cancún:
22 metrópolis y 749,493 manzanas. Cifras en `../producto/caminabilidad.md` ("Nueve metrópolis
más"); cómo sumar otra, en "Agregar una metrópoli".

Desplegada (`9217922`) y cargada en producción el mismo día: 749,493 manzanas en las tres tablas,
los tres mosaicos, las paradas de los siete estados y el inventario de `/datos`.

## Lo que se hizo

- **`scripts/caminabilidad/metropolis.sh`:** toda la cadena en un script que se puede relanzar, de
  los rásteres a las tres teselas. Antes eran seis scripts sueltos y juntar los CSV a mano.
- **Husos horarios:** Culiacán (`America/Mazatlan`) y Cancún (`America/Cancun`) en `edificios.py` y
  en `sol.js`. Sin eso, la sombra de las 9 h saldría corrida una hora.
- **Mínimo de manzanas** de las tres cargas, de 300,000 a 600,000: un CSV con solo las trece de
  antes ya no pasa.
- **Paradas:** "cualquier parada" se mide también a las 10 frecuentes más cercanas. Salía a más
  minutos que la frecuente en 332 de 16,302 lugares de siete estados
  (`../producto/accesibilidad.md`).

## Lo que creció

| | Antes | Ahora |
|---|---:|---:|
| Manzanas | 567,775 | 749,493 |
| `edificios.pmtiles` | 763 MB | 967 MB |
| `arboles.pmtiles` | 331 MB | 436 MB |
| `alumbrado.pmtiles` | 93 MB | 118 MB |

En la base son unos 110 MB más, de 24 GB.

## Bugs

- **Memoria en Mexicali:** la mediana de los tres NDVI mensuales se hacía con la caja completa y
  pasó el tope de 3 GB. Ahora va por franjas de 512 renglones; en Culiacán da lo mismo celda por
  celda.
- **18 manzanas de menos:** al quitar del CSV anterior las ciudades que se van a juntar, el
  filtro buscaba `,25.2.01,` en todo el renglón, y el punto de una expresión regular también casa
  con una coma: borraba manzanas de Guadalajara con 25 píxeles y 2.01 de dosel. Salió porque el
  CSV de calor y los de sombra no sumaban lo mismo. Ahora solo mira la segunda columna.
- **CRLF:** los `.sh` copiados con tar desde Windows no corren en Pixilate. `sincronizar.sh` ya lo
  resuelve; copiados a mano, hay que convertirlos.

## Validación

- Las claves de las 749,493 manzanas son las mismas en los tres CSV, y la sombra de edificios de
  la sesión 37 y la de "todo junto" no difieren en ninguna de las nuevas.
- El sol de `sol.js` contra pvlib en Cancún, Culiacán y Mexicali: centésimas de grado.
- Paradas recalculadas en pruebas: en Jalisco, de 58 lugares imposibles a 4, por 3 segundos o
  menos (redondeo del ruteo). En producción, los siete estados pasan de 332 a 22 (18 en la CDMX),
  por 7 segundos como mucho.
- En navegador, con los datos cargados en pruebas: sombra en Cancún, temperatura en Mexicali,
  dosel en Culiacán, altura en Chihuahua, la libreta de Torreón y Villahermosa, y el 3D de Cancún.
  Las nueve tienen edificios, copas y alumbrado en el mosaico de su centro.
- En producción, sin errores: sombra en Culiacán, temperatura en Morelia, 3D en Cancún y
  Cuernavaca, y Guadalajara como antes.

## Lo que no hay

- Temperatura en 3,909 manzanas de Cancún (26 %), la mayoría por huecos del compuesto de Landsat.
- Viento en 218 AGEB de La Laguna: hueco del Global Wind Atlas sobre Torreón.
