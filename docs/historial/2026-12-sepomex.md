# Códigos postales de SEPOMEX, los 32 estados (2026-12-01)

Remi bajó desde el navegador los 32 shapefiles de "Códigos postales por entidad
federativa" (Correos de México, versión de octubre de 2026). Cargados en pruebas y en
producción: 35,616 CP. Se actualizan cada semestre y se cargan a mano
(`../fuentes/zonas.md`); no entran en la revisión automática diaria.

## Lo que el archivo real tenía distinto

El cargador se había probado con un shapefile sintético, y el real no pasaba:

- **Nombre:** `CP_Jal.zip`, no `CP_14.zip`. Ahora el estado sale de la clave o de la
  abreviatura (`sepomex.ABREVIATURAS_ESTADO`).
- **Proyección:** la Lambert de INEGI con datum "D_unknown" sobre WGS84, no "ITRF_2008".
  Se reconoce por sus seis parámetros y se lee como EPSG:6372; otra Lambert se rechaza.

El cargador pasó de `zona.py` a `sepomex.py` (el aviso de tamaño no dejaba crecer
`zona.py`).

## Validación

Centroides de cinco CP en su ciudad, el 44160 en el plano siguiendo sus calles, ninguna
geometría inválida, ningún CP de Jalisco fuera de Jalisco, y el 76.6 % de los 401,707
negocios de DENUE de Jalisco dentro del CP que declaran (el resto, sobre todo a menos de
500 m de la orilla). Detalle en `../fuentes/zonas.md`. En producción, el selector de zona
encuentra y pone el 45010 y el 97000. Pruebas: 2,405 de `pytest`. Revertir el código con
`deploy-20261201d`; los CP se quitan con `DELETE FROM codigos_postales`.
