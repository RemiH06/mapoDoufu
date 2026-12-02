# Combustible (CRE)

Precio del litro para el costo de combustible de `/logistica` (sesión 29i,
[../producto/logistica.md](../producto/logistica.md)). Código:
`mapo_core/src/mapo_core/combustible.py`, lectura copiada de Gaiarda
(`gaiarda/fuentes/cre/api.py`).

## Fuente

La Comisión Reguladora de Energía publica, sin llave y por el Acuerdo A/041/2018, dos XML
nacionales que se actualizan varias veces al día:

- Estaciones: `https://publicacionexterna.azurewebsites.net/publicaciones/places` (punto
  y permiso de cada una).
- Precios: `https://publicacionexterna.azurewebsites.net/publicaciones/prices` (último
  precio reportado de regular, premium y diésel).

Se unen por `place_id`. Es lo que cada estación reporta, no una encuesta.

## Qué se guarda

`cli combustible` baja los dos, une, ubica cada estación en su estado (Marco
Geoestadístico) y guarda por estado y producto la mediana y los cuartiles 25 y 75 y
cuántas estaciones, más el nacional (`cve_ent` = '00'), en
`fuente_combustible_precios`, con la fecha de la descarga. No se guardan las estaciones:
la logística solo necesita cuánto cuesta el litro por ahí, y el cuartil dice cuánto varía.

Precios fuera de 10 a 60 pesos son errores de captura (0, 2.5, 245) y no entran.

`/logistica` usa el estado del depósito; si ese estado no tiene estaciones con el
producto, el nacional.

## Validación (2026-11-26)

- 13,840 estaciones con precio, todas con punto; 13,835 ubicadas en un estado (las otras
  cinco no caen dentro de ninguno del Marco y solo cuentan en el nacional).
- Medianas nacionales: regular $23.99, premium $28.79, diésel $27.00.
- Profeco, promedio nacional al 13 de noviembre de 2026: regular $23.69, diésel $26.97.
  La mediana de la regular queda arriba del promedio porque la mayoría de las estaciones
  vende justo en el tope voluntario de $24 (en Jalisco, 863 estaciones con mediana y
  cuartiles de $23.99).

## Carga

```bash
docker compose exec mapo_core python -m mapo_core.cli combustible
```

Reemplaza la tabla. Desde la sesión 31 se recarga sola cada mañana
(`../producto/actualizacion.md`); el comando queda para hacerlo a mano.
