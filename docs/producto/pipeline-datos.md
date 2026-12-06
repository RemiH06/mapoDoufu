# Pipeline de datos: dónde se rompe

Mapo arma datasets con fuentes públicas que nadie diseñó para leerse por
máquina. Todo lo de esta página se encontró con datos reales al armar el dataset
de vivienda (`dataset-vivienda.md`) y el paquete ambiental
(`../fuentes/ambientales.md`, `../fuentes/imagenes.md`) en noviembre de 2026.

Cada punto es un supuesto que hoy se cumple y que un pipeline automático no debe
dar por hecho. Lo que ya se revisa solo cada mañana está en `actualizacion.md`. Para cada uno: qué pasa, cómo se detecta sin una persona y qué
hacer. La regla general: **un paso que no puede comprobar su resultado debe
fallar en voz alta**, no dejar un vacío silencioso ni un número plausible y falso.

## Obtener

| Fuente | Qué pasa | Cómo se detecta | Qué hacer |
|---|---|---|---|
| Catastro de Guadalajara | `catastro.guadalajara.gob.mx` no responde (desde Aerilate ni desde Pixilate, 2026-11-15) | Conexión rechazada o tiempo agotado | Wayback: `archive.org/wayback/available?url=...` y bajar con `id_` en la URL (sin la barra de Wayback). Anotar la fecha de la copia |
| Wayback | Descarga truncada: la primera bajada del PDF de GDL se cortó en 1 MB exacto | Tamaño contra el `length` del CDX, o el PDF no abre | `curl -C -` para reanudar; comparar tamaño o sha256 |
| Wayback | "Temporarily Offline" con código 200 y una página HTML | El archivo empieza con `<html` o `<!DOCTYPE` | Revisar los primeros bytes de todo lo descargado (`scripts/crudos-ambientales.sh` ya lo hace) |
| Transparencia de Guadalajara | Responde una página HTML en vez del PDF a clientes que no son navegador | Primeros bytes no son `%PDF` | Wayback (`TasasTarifasImpuestoPredial21.pdf` sí está) |
| Biblioteca Virtual del Congreso de Jalisco | Sin listado de carpeta (403) y el buscador `ingresos.cfm` da error de ColdFusion. Los archivos llevan un sufijo con la fecha de carga (`-300126`) que no se puede adivinar para otros años | 403, 404 | Probar el sufijo conocido del año; si falla, buscar el nombre exacto en un buscador. Guardar la URL encontrada en el registro de fuentes |
| INFOLEJ (Congreso de Jalisco) | Los expedientes de tablas de valores y leyes de ingresos están en `documentos/estados/R_<número>.pdf` con números consecutivos por fecha de entrada, sin índice público; el buscador (`result_busqueda.php`) no responde a peticiones directas | Pedir solo encabezados (`curl -I`) de un rango y leer la primera página de los que pesan más de 3 MB | Barrido por rango (R_58840 a R_59230 tiene las tablas 2026). El OCR del Congreso viene muy dañado: buscar el nombre del municipio en las primeras 10 páginas, y no confiar en "tabla" (también aparece en leyes de ingresos) |
| Expedientes de tablas | Cada municipio arma el suyo: Tonalá mete los planos después de su ley de ingresos (página 233 en adelante); Tlajomulco no pone nombres de calle en sus planos; Guadalajara 2026 e Ixtlahuacán ponen coordenadas UTM en los bordes | Tamaño de página: los planos van en tabloide (1224 × 792) | Localizar las páginas de planos por tamaño; elegir la forma de ubicar según lo que traiga el plano (calles, colonias, coordenadas) |
| Leyes de ingresos 2020 | No aparecieron en línea para la ZMG; las de 2026 sí | — | Usar el año disponible común a todos los municipios y decirlo (`tax_anio`) |
| `info.jalisco.gob.mx/.../leyes/<municipio>_<año>.pdf` | El patrón existió hasta 2013; ya no | 404 en todos | No depender de él |
| `datos.jalisco.gob.mx` | El dominio ya no resuelve | Error de DNS | Fuente perdida; buscar el dato en la dependencia federal |
| Zapopan, bucket de geomática | Lista pública y nombres de archivo que cambian cada año (`tablasvalor/` contra `tablasvalor/2026/`, con y sin acentos) | Listar el bucket (`?prefix=`) antes de bajar | Elegir por patrón, no por nombre fijo |
| Overpass | 502 y 504 cuando está saturado, con el cuerpo en texto | Cuerpo que no empieza con `{` | Reintentos con espera creciente (20, 40, 80 s…) o un espejo |
| Planetary Computer | Las URL firmadas caducan en cerca de una hora, y odc-stac firma al armar el cálculo (`patch_url`), no al leer: una mediana de una hora pierde lo que lee al final | `WarpOperationError` a los ~50 min; o, con `fail_on_error=False`, un hueco sin aviso (22 % del primer compuesto de Autlán) | Bloques que se calculan en minutos, `fail_on_error=True` con reintentos, y medir el porcentaje sin dato del producto final. Mirar una vista en color: la cifra de sin dato no ve un archivo sin `nodata` declarado |
| SEP, Principales cifras | El servidor no manda su certificado intermedio | `CERTIFICATE_VERIFY_FAILED` en Python (curl en Windows sí pasa) | Validar contra el almacén del sistema (`truststore`). Nunca `verify=False` |
| SEP, Principales cifras | Solo abre por municipio el ciclo vigente; con un ciclo anterior la lista de estados queda vacía | Lista `DDLEntidad` con una sola opción | Usar el ciclo vigente y guardar `ptratio_ciclo`. Para series, bajar cada año mientras está vigente |
| SEP, Principales cifras | Formulario en cascada: cada lista reinicia a las de abajo | El encabezado del resultado dice "ENTIDAD: TODAS" aunque se eligió una | Orden fijo: ciclo, escolaridad, nivel, control, estado, municipio. Comprobar el encabezado del resultado |
| Base de producción | Leerla desde una sesión de agente pide permiso explícito | — | Usar la base de desarrollo, que tiene los mismos datos cargados |
| INEGI, archivos | Una ruta que no existe responde 200 con HTML, y `HEAD` responde 200 con HTML y tamaño 0 aun cuando el archivo sí existe | `content-type` que no es `application/...` en un `GET` | No adivinar rutas: tomar el `contentUrl` del JSON-LD de la página del programa (`inegi.org.mx/programas/<programa>/<año>/`). Así salieron la EIC 2025 y la ENVI 2020 |
| SNIIV | El dominio cambió de `sniiv.conavi.gob.mx` (ya no resuelve) a `sniiv.sedatu.gob.mx` | Error de DNS | Usar el nuevo; el índice SHF sale de su API `ShfPriceAPI`, que solo aparece en el script de la página de precios |
| IMSS, datos abiertos | `datos.imss.gob.mx` responde 503 con una página de Incapsula a todo cliente que no sea un navegador con persona (curl, httpx, Chromium sin ventana; desde Aerilate y Pixilate, 2026-11-21) | Código 503 y `Incapsula incident ID` en el cuerpo | No saltar el filtro. Bajar en un navegador o usar la copia del Archive con `id_` (solo enero y diciembre de 2024 están completas: comparar el `length` del CDX, las demás pesan menos de 1 MB) |
| IMSS, asegurados | Claves de municipio propias, sin clave de INEGI, y claves nuevas (`Z60`, `Z62`...) que no están en el catálogo de 2019 | El cargador imprime las claves que quedan en `000` con sus puestos | Emparejar por nombre (`scripts/imss/equivalencia.py`) y asignar una clave nueva solo cuando una cifra publicada por municipio la cuadre (IIEG para Jalisco) |
| SEP, catálogo de centros de trabajo | `repodatos.atdt.gob.mx` (donde datos.gob.mx guarda el CSV nacional y los 32 estatales) responde 403 "Access Denied" de Akamai a curl desde Pixilate (2026-12-02) | Código 403 y `Access Denied` en el cuerpo | No saltar el filtro. Bajar en un navegador desde `datos.gob.mx/dataset/catalogo_centros_trabajo_sep` |
| SNIIV, financiamientos | El año en curso viene a medias (2026: hasta agosto) | Consulta nacional con `anio,mes` | Guardar los meses publicados por año (`meses`) |

## Leer

| Fuente | Qué pasa | Cómo se detecta | Qué hacer |
|---|---|---|---|
| INEGI, datos abiertos | La codificación cambia por producto: la EIC 2025 viene en latin-1 y la ENVI 2020 en UTF-8, aun dentro del mismo tipo de ZIP | `UnicodeDecodeError` en UTF-8 estricto, o "Ã" en los nombres | Fijar la codificación por fuente en el cargador y probarla con un nombre acentuado |
| INEGI, CNGMD 2025 | Estatus en lugar de cifra (`NA`, `NSS`, `ND`, `NP`) y uno que el readme no lista, `NS`, en el predial | Un texto que no es cifra ni estatus conocido detiene la carga | Agregar el estatus a `cngmd.ESTATUS` con lo que significa en los catálogos, nunca cero |
| INEGI, CNGMD 2025 | Cifras de miles de millones mal capturadas (predial esperado de Santiago, N.L.: 28,939 millones) | Lo cobrado entre lo esperado contra el porcentaje que declara el mismo municipio | No sumar esa cifra entre municipios; mostrarla con aviso |
| INEGI, encuestas | Celdas `MI` (muestra insuficiente) y `NA` (no aplica) entre los números | Valores no numéricos | Nulo con su marca, nunca cero |
| Tablas de valores en PDF | Un municipio publica mapas vectoriales (GDL 2020) y otro un escaneo (Zapopan 2026: JPEG por hoja, sellos encima, sin texto) | Contar spans de texto por página: un escaneo solo tiene el encabezado | Adaptador por formato (`pdf_mapa`, `pdf_raster`), declarado en `scripts/catastro/fuentes.csv` |
| Tablas de valores escaneadas (OCR) | El OCR confunde `5` con `$` o `S` y `0` con `O`, pega ruido a los números (`9/2100`) y pega las palabras (`RIOLERMA`); los textos en diagonal se le escapan | Valores fuera de 3 a 6 cifras; calles que no empatan | Tabla de confusiones, corrida de dígitos más larga, llave de calle compacta. Contar cuántos valores salen por hoja y revisar las que den cero |
| Tablas de valores escaneadas (OCR) | El separador de miles parte los números ("38,400" quedaba en 400) y los números de manzana con cero a la izquierda ("080") parecen valores | Muchos valores bajos donde el mapa dice lo contrario | Quitar el separador antes de leer; un número que empieza en 0 es clave. Reglas en `clasificar()`, que `--reclasificar` vuelve a aplicar sin repetir el OCR |
| Tablas de valores escaneadas (OCR) | Números de manzana sin cero a la izquierda ("551") con letra tan grande como un valor | Proporción de múltiplos de 50: 91 % en valores reales, 8.5 % en los menores de 1,000 | `--valores-validos 100,50000,50` en `ubicar_pdf_mapa.py` |
| Tablas de valores, Zapopan | Los números de manzana se repiten en cada zona: no sirven para comparar hojas | — | Sin control por claves; solo el error contra OSM |
| Tablas de valores, años | Los aumentos anuales de cada municipio no se publican completos | — | No normalizar con un factor incompleto; año nominal y efecto fijo por municipio al modelar |
| RapidOCR | `opencv-python` pide `libGL`, que un servidor sin escritorio no tiene | `ImportError: libGL.so.1` | Sustituirlo por `opencv-python-headless` con `override-dependencies` de uv, sin instalar paquetes del sistema |
| Tablas de valores, GDL | El tamaño de letra distingue valor de zona (12 pt) y de calle (7.9 y 6 pt; 6 en el Centro por densidad) | Histograma de tamaños de las etiquetas de valor | El umbral es propio de cada atlas (`--zona-desde-tamano`); revisarlo con cada edición nueva |
| Tablas de valores, GDL | Valor y calle en el mismo span (`$ 2530 PASEO DE LOS LEONES`); claves de manzana pegadas (`D66A0922D66A0923`) | — | Separar por patrón en la extracción |
| Leyes de ingresos | Al extraer el texto, las columnas de las tablas del predial se mezclan y la tasa queda desplazada un renglón | La aritmética no cuadra: la cuota fija de un tramo debe ser la del anterior más el ancho por la tasa | Verificar cada tabla con esa regla (`test_tablas_de_predial_cuadran_tramo_a_tramo`) |
| Leyes de ingresos | Erratas en la ley misma: Ixtlahuacán empieza un tramo en 820,936.01 tras uno que acaba en 820,933.00; Tlaquepaque escribe `10.410.87`; Acatlán imprime "25%" en la columna "al millar" | La regla de continuidad, y tasas fuera de rango | Transcribir lo que dice la ley, anotar la lectura en la columna `nota` |
| Leyes de ingresos | La primera tabla con "Límite inferior" no siempre es la del predial: en Juanacatlán y Zapotlanejo es la de transmisiones patrimoniales; en Ixtlahuacán, la de incentivos por empleo | — | Anclar en la sección "Del Impuesto Predial" y en "se causará" |
| Leyes de ingresos | Dos formas: tarifa progresiva por tramos, o tasa al millar con cuota fija; bimestral o anual | — | Columnas `tipo` y `pagos` en `predial_tablas.csv` |
| Leyes de ingresos | Con `pdftotext -layout`, la columna de cuota fija de Querétaro sale corrida un renglón (2026-12-05) | La regla de continuidad | Leer la tabla con `pdftotext -raw`, que respeta el orden de cada renglón |
| Leyes de ingresos | La tarifa no siempre es municipal: la fijan el Código Fiscal de la CDMX, el Código Financiero del Edomex, la Ley de Hacienda Municipal de Nuevo León y el Código Municipal de Chihuahua | — | Clave de estado (2 cifras) en `predial_tablas.csv`; la de municipio manda sobre ella |
| Censo 2020 | Las `VPH_*` se cuentan sobre `VIVPARH_CV`, no sobre `VIVPAR_HAB`: con el segundo, 5 % de las AGEB pasan de 100 % | Porcentajes mayores que 100 | Denominador correcto, y una prueba de rango |
| Censo 2020 | `*` es dato reservado y `N/D` no disponible | — | Vacío, nunca cero |
| Censo 2020 | Los cuartos se agrupan en "3 o más" | `rm` casi constante | Columnas de proporción además del promedio |
| DENUE | `cve_ageb` viene vacío a veces | — | Asignar la AGEB por geometría |
| DENUE, API | La paginación de `BuscarEntidad` no es estable: la misma página trae otro orden y otros negocios. En Jalisco llegaron 401,813 registros con 6,109 repetidos, y faltaron otros tantos | Ids distintos menos que registros recibidos | No paginar: cargar la descarga masiva (un CSV por estado), y negarse a cargar si un id se repite. Medición y script en `../fuentes/denue.md` |
| DENUE, masiva | La edición 11_2026 cambió los encabezados a mayúsculas (`ID`, `TIPOCENCOM`) y 45 nombres de clase (SCIAN 2023) | El estado de cada renglón sale vacío (`cve_ent` no existe); la carga avisa de clases sin rubro | Encabezados a minúsculas al leer; las clases nuevas, a `clases.csv` con el rubro de la anterior (`../fuentes/denue.md`) |
| DENUE, masiva | El CSV viene en Latin-1 | "Zúñiga" mal leído; clases que no empatan con `clases.csv` | Leer en Latin-1; la CLI avisa de clases sin rubro |
| DENUE, ediciones viejas | La codificación cambia por edición (2017_11 en UTF-8 con BOM, las demás en Latin-1), y la carpeta interna también (`denue_14_csv/conjunto_de_datos/` en 2016 y 2017) | `KeyError: 'id'`: el BOM queda pegado al nombre de la primera columna | Detectar el BOM antes de leer; buscar el CSV por `conjunto_de_datos/` en cualquier carpeta |
| DENUE, ediciones viejas | El servidor de INEGI contesta 200 con una página HTML cuando el archivo no existe | El "ZIP" empieza con `<!DO` | Revisar que empiece con `PK`. Las ediciones van de `AAAA_MM/denue_NN_MMAA_csv.zip` (2016 a 2025); las de 2010 a 2015 usan otro nombre |
| DENUE, ediciones | `clee` no existe antes de 2022_11 y cambia aunque el negocio siga | Mismo `id` con otra `clee` | Empatar ediciones por `id` |
| DENUE, ediciones | Entre ediciones normales casi nadie desaparece; las bajas llegan con cada Censo Económico | Persistencia de 99 % contra 62 % o 71 % | Medir sobrevivencia de un corte censal al siguiente (`sobrevivencia.md`) |
| DENUE 2019_11 | 12 negocios de la zona metropolitana de Guadalajara con coordenadas de otros estados | Distancias de miles de kilómetros | Filtrar por la caja de la zona |
| RETC | El encabezado está entre los renglones 7 y 10 según el año; coordenadas como texto `20°41'27"`; columnas distintas por año | — | Buscar el renglón que dice latitud; parser de grados, minutos y segundos |
| REPDA | Coordenadas en seis columnas de grados, minutos y segundos, longitud sin signo; el CSV viene en UTF-8 y un nombre de archivo trae una Á mal codificada | Longitudes positivas | Negar la longitud en México; buscar el archivo por prefijo |
| ITER | Coordenadas `104°21'48.123" W`; renglones de totales (`LOC` 0, 9998, 9999) | — | Quitar totales antes de sumar |
| Defunciones | El archivo de datos cambia de carpeta según el año (2023 no usa `conjunto_de_datos/`) | — | Tomar el miembro más grande del zip |
| PTAR de Conagua | Sin coordenadas y en cp850 | Caracteres como `¢` en vez de `ó` | Empatar por nombre de municipio normalizado |
| RENAMECA | Cada fila resume 2012 a 2025: no es serie de tiempo | Columna `AÑO` con un rango | Decirlo en el diccionario |
| OSM, parques | `leisure=nature_reserve` incluye reservas de miles de hectáreas (La Primavera, 30,415 ha) | Parques de 313 ha en un círculo de 314 | Separar parques urbanos de reservas |
| OSM, transporte | Cada red etiqueta sus estaciones distinto; Mi Macro Calzada solo como andenes de su relación de ruta, y `network=Mi Macro` aparece en más de mil paradas comunes | Conteo de estaciones por red contra el número real (27 en Calzada) | Estaciones por red más andenes de relaciones de ruta (`scripts/vivienda/transporte_masivo.py`); en el país, solo los sistemas cuyo conteo cuadra, y la CDMX desde su GTFS (`transporte_masivo_mx.py`) |
| Sentinel-2 mensual en temporal de lluvias | De junio a octubre quedan de 2 a 8 % sin dato aunque nada falle: hay días nublados sin escena limpia | Aviso de hueco solo en meses de lluvia, en manchas, no en franjas | Es nubosidad, no error: decirlo; usar compuestos de varios meses si hace falta cobertura |
| GeoPackage | No distingue mayúsculas en nombres de campo (`LONGITUD` y `longitud` chocan) | `FieldError` al escribir | Nombres distintos (`lon_dec`) |
| Sentinel-2 | Desde la línea base 04.00 (enero de 2022) ESA suma 1000 a la reflectancia | Saltos en NDVI en 2022 | Restar por escena según `s2:processing_baseline` |
| Sentinel-2 en `uint16` | En agua, la reflectancia queda negativa al restar el desplazamiento de la línea base; convertida a `uint16` da la vuelta | Manchas de colores o negras en presas en la vista en color | Recortar a 1..65,535 antes de convertir (el 0 es sin dato) |
| TROPOMI | Valores de relleno (9.97e36) y píxeles con nubes | `qa_value` | Solo `qa_value > 0.75`; descartar el relleno |

## Ubicar y calcular

| Paso | Supuesto | Cómo se comprueba | Si falla |
|---|---|---|---|
| Planos escaneados sin calles legibles | Tlaquepaque rotula colonias pero sus calles no se leen ni a 400 dpi; Tlajomulco solo trae el cuadrante | Mediana de calles emparejadas por hoja en 0, escala global pegada al límite del rango | Otra forma de ubicar: marcas de coordenadas (`ubicar_por_marcas.py`), plano índice, o tablas por colonia. Sin eso, el municipio queda sin `medv` y se dice |
| Marcas UTM leídas por OCR | Una marca mal leída (un dígito cambiado) mueve toda la hoja cientos de metros | Residuo de la marca contra el ajuste | Quitar la de mayor residuo mientras pase de 15 m; aceptar solo con dos marcas por eje |
| Georreferencia de hojas (`ubicar_pdf_mapa.py`) | Todas las hojas del atlas comparten escala y orientación | Error mediano por hoja contra OSM y escala dentro de 10 % de la global (`hojas.csv`) | La hoja no se acepta; sus valores no entran |
| Emparejar calles con OSM | Los nombres coinciden tras normalizar (sin acentos, sin tipo de vía, abreviaturas expandidas) | Inliers por hoja | Ampliar la tabla de abreviaturas; las hojas de orilla con pocas calles quedan fuera |
| OSM | Es una foto del día de la descarga; las calles cambian | — | Guardar la fecha (`osm3s.timestamp_osm_base`) |
| Control de la georreferencia | Las claves de manzana repetidas en dos hojas marcan el mismo lugar | `control.csv`: mediana 25 m en GDL | Una clave puede rotularse dos veces en la misma hoja: comparar la ocurrencia más cercana |
| MEDV | Un valor de zona representa la AGEB donde cae | `medv_n` | Nunca rellenar con vecinas; `medv_metodo` dice por qué falta |
| Años | Censo 2020, predial 2026, escuelas 2025-2026, MEDV de GDL 2020 y de Zapopan 2026 | Columnas `*_anio` y `*_ciclo` | Deflactar antes de mezclar valores en pesos de años distintos |
| Imágenes | Una mediana de pocas escenas despejadas basta | Celdas sin dato en el resultado | Elegir por mosaico MGRS, no las más despejadas en total: si no, un mosaico se queda sin escenas |

## Herramientas locales

- **Git Bash** convierte `/app/data/...` en una ruta de Windows al pasarla a
  `docker compose exec`: anteponer `MSYS_NO_PATHCONV=1`.
- **argparse** toma `-104.65` como una opción: escribir `--caja=-104.65,...`.
- **pdftotext** de Git Bash es xpdf 4 y no tiene `-bbox`: usar PyMuPDF.
