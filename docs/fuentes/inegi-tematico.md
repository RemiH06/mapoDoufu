# Climas y fisiografía de INEGI (1:1 000 000)

El tipo de clima, la humedad del suelo, la canícula, las isotermas, isoyetas y
evapotranspiración, y las provincias, subprovincias y topoformas del relieve. Responde:
**¿qué clima y qué relieve tiene esta zona, según la clasificación oficial?** Es el
marco que no cambia de un año a otro; lo que varía año con año está en ERA5 (`era5.md`).

```bash
python -m mapo_core.cli ambiental --crudos /crudos/ambiental --fuente inegi_tematico
```

Se ve en el papel "Clima y ambiente" de `/perfil` (`../producto/perfil.md`).

## De dónde sale

Conjuntos de datos vectoriales 1:1 000 000 de INEGI, bajados a mano a
`ambiental/inegi/clima/` y `ambiental/inegi/fisiografia/` (los de fisiografía traen el
shapefile dentro de otro zip): unidades climáticas (2008), temperatura media anual
(2007), precipitación media anual (2006), humedad del suelo (2005), evapotranspiración
(2004), canícula (2003), provincias, subprovincias y sistemas de topoformas.

En los crudos, sin cargar: los rásters de Climas 1902-2011 (17 TIF de canícula, clima,
época de lluvias, índice de Lang, mes más lluvioso y más seco...) y las estaciones de
índices de extremos climáticos (198 capas).

## Qué se guarda

`fuente_inegi_tematico`, un objeto por renglón con su capa, clave, nombre, valor y
atributos originales:

| Capa | Objetos | Clave / nombre / valor |
|---|---|---|
| `clima` | 1,692 | fórmula de Köppen modificada por García ("(A)C(w1)(w)") / tipo ("Templado subhúmedo") |
| `humedad_suelo` | 662 | meses de humedad ("8 meses") / cuáles ("J-E") |
| `canicula` | 21 | solo las áreas con canícula (la capa no trae intensidad) |
| `isoterma` | 2,316 líneas | valor: °C de temperatura media anual, de 2 a 30 |
| `isoyeta` | 492 líneas | valor: mm de precipitación media anual, de 100 a 4,500 |
| `evapotranspiracion` | 345 líneas | valor: mm, de 100 a 1,400 |
| `provincia_fisiografica` | 437 | I a XV / nombre ("EJE NEOVOLCÁNICO") |
| `subprovincia_fisiografica` | 527 | clave / nombre (86 subprovincias) |
| `topoforma` | 3,778 | clave / nombre ("Lomerío"), 185 sistemas |

Se omiten los polígonos de cuerpos de agua (`H2O`), los que no son provincia ("P/E",
"S/It") y las isoyetas sin valor ("CANEVA").

## Validación (2026-12-02)

- Las 15 provincias fisiográficas oficiales, de I (Península de Baja California) a XV
  (Cordillera Centroamericana).
- Guadalajara: clima (A)C(w1)(w) templado subhúmedo, 8 meses de humedad en el suelo,
  Eje Neovolcánico, subprovincia Guadalajara, lomerío.

## Límites

- Escala 1:1 000 000: un polígono de clima mide decenas de kilómetros; no ve la barranca
  ni la ladera.
- Son de 2003 a 2008: el clima de referencia, no el de los últimos años.
