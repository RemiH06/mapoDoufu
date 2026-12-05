# Geoestadístico y censo

## Corrección de arquitectura: Gaiarda vendorizado, no vivo (2026-08-24)

**Bug de arquitectura real, no de código**: `mapo_core` se había
construido con `gaiarda_client.py`, un cliente HTTP hacia un Gaiarda
corriendo aparte (`GAIARDA_API_URL`). Esto contradecía lo ya decidido
en `../arquitectura/stack.md` ("reutilizando Gaiarda tal cual... las
fuentes de datos", el mismo patrón que ya se había aplicado bien a
OSRM) y lo que el usuario aclaró explícito: *"todo lo que corre es
mapo, independientemente de gaiarda, lo único que se recicla es su
código."* `private/Gaiarda-main.zip` (gitignorada) está exactamente para sacar
ese código, no para tener un Gaiarda vivo al lado.

**Corregido, alcance de esta pasada: geoestadístico (estados,
municipios, AGEBs) + censo de población**, vendorizados de verdad:

- `mapo_core` ahora tiene sus propias tablas
  (`entidades`/`municipios`/`agebs`/`fuente_censo_poblacion`/
  `descargas_checkpoint`) en la **misma Postgres/PostGIS que ya usa
  `mapo`** (servicio `db`, base `mapo_dev`/`mapo_test`), con su propio
  cliente (`psycopg` v3, sin ORM, mismo estilo directo que el resto de
  `mapo_core`), sin pasar por Ecto. Los polígonos viven en una columna
  `geometry` real, no como ruta a un archivo como hace Gaiarda. El dibujo
  de AGEB y municipios va aparte en `geom_mapa`, simplificado por estado
  como cobertura (`ST_CoverageSimplify`, sesión 29e): simplificar cada
  polígono por su lado (`ST_Simplify`) abría huecos blancos entre vecinas
  al acercar. Se calcula al cargar (`cli agebs`, `cli municipios`) o con
  `cli cobertura`; Jalisco tarda unos 4 s. Si la cobertura de un estado no
  es válida (polígonos encimados), queda vacía y se simplifica al leer
- `mapo_core/geo_downloader.py` y `censo_downloader.py`: vendorizados
  de `gaiarda/src/gaiarda/{api,downloader}.py` y
  `fuentes/censo_poblacion/{api,downloader}.py`, preservando los
  gotchas reales ya documentados por Gaiarda (`'-'`/`''` como dato
  faltante, decodificación UTF-8 con fallback a Latin-1, el candado
  contra el bug real de delimitador equivocado en el CSV, checkpoint
  por entidad para poder retomar a medias)
- CLI nuevo (`python -m mapo_core.cli estados|municipios|agebs|censo_poblacion|status`),
  mismo patrón que el CLI de Gaiarda
- Rutas renombradas porque el prefijo `/gaiarda/` ya sería mentiroso:
  `/geo/estados`, `/geo/municipios`, `/geo/agebs` (nueva),
  `/censo/choropleth`. Actualizado el único punto del lado Elixir que
  las conocía (`mapo/lib/mapo/mapo_core.ex`)
- `/geo/estados` y `/geo/municipios` aceptan `geometria=false` para
  traer solo nombres y claves (2.8 KB contra 2.9 MB de los estados con
  polígono); es lo que usan los selects de `/mapa` y `/perfil`. Todas
  las geometrías salen con 5 decimales (1 m), ver
  `docs/historial/2026-10-rendimiento.md`
- `gaiarda_client.py` y `perfil_zona.py` (el viejo, basado en
  `GaiardaClient`) eliminados por completo, junto con sus tests
- **Las 6 fuentes (geoestadístico, censo, DENUE, ENIGH, ENOE, SESNSP)
  ya quedaron vendorizadas y con datos reales cargados**, ver sus
  secciones propias más abajo. `/perfil_zona` ya trae las 5 secciones
  reales (demografía, comercio, consumo, seguridad, laboral). No queda
  ninguna fuente pendiente de vendorizar de las que Gaiarda cubría
- **Probado con datos reales de INEGI, no solo mocks**: se corrió el
  CLI completo contra el estado 14 (Jalisco): 32 estados, 125
  municipios (mismo número que ya se había confirmado antes con
  Gaiarda directo), 4,932 AGEBs, 5,307 filas de censo. Coropletas
  (`valor_choropleth: 1433` real para una AGEB), coloreado
  (`color_indice` real), y perfil de zona (`pobtot: 1385629` para
  Guadalajara, consistente con la cifra oficial conocida) confirmados
  con `curl` directo contra datos reales, no simulados
- 88 tests en `mapo_core` (conexión real a `mapo_test`, no mocks:
  fixture `conn`/`pool_de_una_conexion` en `conftest.py`, cada test en
  su propia transacción revertida al final, mismo espíritu que
  `Ecto.Adapters.SQL.Sandbox`), 229 tests en `mapo` (rutas renombradas,
  plantilla de `/perfil` actualizada al nuevo formato)
- Token de DENUE ya guardado en `mapo_core/.env` (gitignored, no se
  usa todavía) para cuando llegue esa fase
- **Bug real encontrado y corregido en el camino, de los que importan**:
  los tests de `mapo_core` estaban escribiendo en `mapo_dev` (la base
  con los datos reales recién descargados), no en `mapo_test`.
  `conftest.py` hacía `os.environ.setdefault("DATABASE_NAME",
  "mapo_test")`, pero `docker-compose.yml` ya trae `DATABASE_NAME:
  mapo_dev` fijado en el entorno del contenedor (para que el servidor
  de verdad sirva datos reales): `setdefault` nunca se activa si la
  variable ya existe. Se detectó rápido porque un test intentó
  insertar un "Jalisco" de prueba con `cve_ent='14'` y chocó con el
  Jalisco real recién descargado (`UniqueViolation`). Se verificó que
  los datos reales quedaron intactos (32/125/4,932/5,307 filas, sin
  cambios) antes y después del fix. Corregido con un override directo
  (`os.environ["DATABASE_NAME"] = "mapo_test"`, no `setdefault`) en
  `conftest.py`

## Los 32 estados (2026-12-04)

Desde la sesión 33 están cargados municipios, AGEB urbanas y censo por AGEB de todo el país:
2,478 municipios, 64,808 AGEB y 72,056 filas de censo, cuya suma de entidades da
126,014,024 personas, el total del Censo 2020. Los 22 estados que faltaban tardaron 7
minutos en producción, estado por estado:

```bash
for e in 01 02 03 ...; do
  for c in municipios agebs censo_poblacion; do python -m mapo_core.cli $c --estado $e; done
done
```

Crecieron la base unos 400 MB. Después hay que volver a correr las dos fuentes que se
resumen por polígono de municipio al cargar, ERA5 e INEGI climas (`cli ambiental --fuente
era5,inegi_climas`, unos 10 minutos); las demás cruzan los polígonos al consultar.

Las paradas de GTFS y OSM toman su estado y municipio por polígono al cargar el feed: las de
Aguascalientes, Baja California Sur, Michoacán, Oaxaca y Querétaro se habían quedado sin
estado. Se reubicaron con el mismo `UPDATE` de `transporte.py` (16,294 paradas); un feed
que se recarga ya lo hace solo.

La cobertura de municipios de Veracruz no es válida (polígonos encimados en la API de
INEGI): `geom_mapa` queda vacía y el dibujo se simplifica al leer, sin huecos visibles a
escala de estado.

## Manzanas (2026-12-05)

- `python -m mapo_core.cli manzanas --estado 01,02,...` (`manzanas.py`): API de INEGI
  `geo/mza/{ent}/{mun}`, un municipio por petición, tres a la vez. Trae el polígono del Marco
  Geoestadístico de diciembre de 2025 con la población y las viviendas habitadas del censo
  2020. Se guardan clave, AGEB, `pobtot`, `tvivhab` y polígono; lo demás del censo por
  manzana no se carga.
- Los 32 estados en unos 30 minutos: 2,539,214 manzanas, 2,397,758 con gente (97,939,422
  personas). 1.2 GB con índices; 561 MB en el respaldo.
- **Lo reservado:** INEGI no da la gente de las manzanas con pocas viviendas; queda NULL, no
  cero. Las manzanas posteriores a 2020 tampoco la tienen.
- 6,823 AGEB urbanas (1.3 millones de personas) no tienen ninguna manzana con gente; ahí
  el perfil reparte por área.
- Para volver a bajar un municipio, borrar su clave `manzanas:EEMMM` de
  `descargas_checkpoint`.
