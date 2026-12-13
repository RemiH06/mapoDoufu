# Descarga de datos (pestaña Datos de "Descargar")

Desde el 2026-11-29. En "Descargar" (rótulo de `/mapa`; en el celular, al final
de la charola), la pestaña **Datos** baja lo que está puesto en el plano: una
tabla por acetato, en la zona elegida, tal como se dibujó. La pestaña **Mapa**
es la lámina (`mapa-completo.md`).

## Qué se baja

- Los GeoJSON que el plano tiene de cada acetato puesto (`acetatosMapo()` del
  hook `MapaTecnico`): si un acetato trae varios (transporte: rutas y paradas;
  riesgos: un peligro por tabla), cada uno es una tabla.
- Las propiedades de cada objeto como columnas: un nivel de anidado se vuelve
  `a_b`; listas y lo más hondo, JSON. Lo interno de Mapo (lo que empieza con
  `_`) no sale. Si una propiedad choca con un nombre que el formato ya usa
  (`geometria`, `geom`, `fid`...), se le agrega `_dato`.
- La geometría simplificada con que se dibuja: sirve para análisis por zona,
  no para medir bordes finos (para eso, el marco geoestadístico de INEGI).
- Las fuentes de cada acetato con su versión (`Cita.armar/2`, campo `corta`),
  siempre dentro del archivo, más la atribución de OpenStreetMap.
- **Lo oculto de una tabla no** (`tablas.md`), salvo con "Incluir lo oculto". La lista de
  fuentes de esa tabla dice cuántos renglones eran.
- **"Tus datos" no:** el plano solo tiene su ubicación y el equipo ya tiene el
  archivo completo en su página.

### En /riesgos, /accesibilidad y /logistica

Lo de la zona completo, aunque no esté prendido en el plano (decisión de Remi,
2026-11-30). Sale de `laminaMapo.tablas()` del plano de cada vista:

- **`/riesgos`** (hasta la sesión 48): la zona consultada y una tabla por peligro
  consultado. Desde la 49 es la tabla de Riesgos de `/mapa`; desde la 50, con la tabla
  abierta, "Descargar" suma a lo del acetato la **gente por peligro** (`riesgos_gente`): un
  renglón por peligro y lugar, la zona y cada municipio, con las cifras de su medida y sin
  geometría (`vista-riesgos.md`).
- **`/accesibilidad`** (hasta la sesión 48): la zona; sus AGEB y localidades con `tipo`,
  `clave`, `poblacion` y `minutos_<servicio>` de cada servicio calculado; y los destinos de
  todos los servicios (`servicio`, `nombre`). Desde la 50, con la tabla de Servicios abierta
  en `/mapa`, "Descargar" saca esa misma tabla (`servicios_minutos`) en lugar de la del
  acetato, más los destinos.

Las dos salen del hook de los mapas chicos (`tablasDeTabla` en `mapas_chicos.js`): lo que
manda el servidor al abrir la tabla ya trae todo.
- **`/logistica`:** paradas (etiqueta, demanda, horario, ruta, si no entró),
  rutas (vehículo, km, minutos, si es línea recta o ya no corresponde) y, en la
  zona de reparto, las entregas sorteadas, el depósito y la zona.

Gratis por zona (decisión de Remi, 2026-11-29): lo que llega ya respeta los
topes de cada vista (5,000 km² donde los hay). Todo el país o muchas zonas de
un jalón queda para la parte de paga (API y descargas masivas).

## Formatos

| Formato | Archivo | Qué trae |
|---|---|---|
| CSV, TSV | zip | Una tabla por acetato (UTF-8 con BOM para Excel), geometría en WKT, `LEEME.txt` |
| XLSX | `.xlsx` | Una hoja por acetato y la hoja `fuentes`; geometrías de más de 32,767 caracteres no caben en una celda y lo dicen |
| GeoJSON | zip | Uno por acetato, EPSG:4326 |
| GeoPackage | `.gpkg` | Una capa por acetato y la tabla `fuentes`, en un archivo |
| Shapefile | zip | Uno por acetato y tipo de geometría (el formato no los mezcla), `.prj` y `.cpg`; si un nombre de campo pasa de 10 caracteres, `<tabla>_campos.csv` da la equivalencia |
| GeoParquet 1.1 | zip | Uno por acetato, geometría WKB, metadatos `geo` (sin `crs`: es WGS 84) y las fuentes en `mapo_fuentes` |
| SQL | zip | `CREATE TABLE` con `geometry(Geometry, 4326)`, `INSERT` en EWKB, índice GiST, todo en una transacción |

Validados con GDAL (`ogrinfo`, imagen `ghcr.io/osgeo/gdal:ubuntu-full`) sobre
una descarga real de Guadalajara: GeoPackage, Shapefile y GeoParquet abren con
sus conteos y en WGS 84.

## Cómo funciona

1. El navegador arma `{zona, fecha, enlace, tablas: [{nombre, titulo, fuentes, objetos}]}`.
2. `POST /mapa/descarga?formato=...` (`DescargaController`, con sesión y token
   CSRF) lee el cuerpo crudo con tope de 50 MB y lo pasa sin tocar a
   `mapo_core`, `POST /exportar` (`exportar.py`).
3. `mapo_core` valida (hasta 30 tablas y 200,000 objetos, GeoJSON legible) y
   escribe el formato. Sin pandas ni GDAL: shapely, openpyxl, pyshp, pyarrow y
   sqlite3 (el GeoPackage sigue la especificación de la OGC a mano).

## Cuidados

- **Fórmulas en hojas de cálculo:** en CSV, TSV y XLSX, un texto que empieza con
  `=`, `+`, `-` o `@` (y no es número) lleva un apóstrofo delante, para que
  Excel no lo ejecute. En SQL las comillas se duplican.
- Lo que manda el navegador es lo que la persona ya tiene en pantalla: el
  archivo es suyo y no se guarda nada en el servidor.
