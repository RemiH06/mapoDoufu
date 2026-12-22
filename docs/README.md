# Documentación de Mapo

## Producto

- [vision.md](producto/vision.md): qué es Mapo, su relación con Gaiarda, modos de uso y preguntas que debe poder responder.
- [rubros.md](producto/rubros.md): enfoques temáticos con su fuente y los casos de ejemplo por rubro.
- [requisitos.md](producto/requisitos.md): requerimientos funcionales y no funcionales, con su estado.
- [buscador.md](producto/buscador.md): intenciones y parámetros del modo buscador, ordenar y comparar lugares por un dato, zonas candidatas y la tabla de rubros de DENUE.
- [tablas.md](producto/tablas.md): tablas ligadas al plano, elegir renglones en cualquiera de los dos y ocultar sin borrar.
- [mapas-guardados.md](producto/mapas-guardados.md): guardar lo puesto en el buscador o el mapa, abrirlo, compartirlo con un equipo, copiarlo, combinarlo con otro y hacer uno que lo siga.
- [buscador-modelo.md](producto/buscador-modelo.md): propuesta de un modelo chico que traduzca preguntas a la plantilla del buscador, medida con 102 preguntas y descartada (sesión 51).
- [actualizacion.md](producto/actualizacion.md): la revisión de cada mañana (5:00): qué fuentes se recargan solas, cómo se detecta un cambio (huella), los chequeos antes de reemplazar, el correo de avisos y el orden con el respaldo.
- [pipeline-datos.md](producto/pipeline-datos.md): dónde se rompe la obtención y lectura de cada fuente, cómo detectarlo sin una persona y qué hacer; base para automatizar.
- [dataset-vivienda.md](producto/dataset-vivienda.md): tabla tipo Boston Housing por AGEB de una zona metropolitana, equivalencias, método de cada columna y el pipeline de valor catastral.
- [sobrevivencia.md](producto/sobrevivencia.md): qué negocios de DENUE 2019 siguen en 2024 y si les va mejor juntos, en la ZMG y en los 32 estados; estudio en notebook, aparte de Mapo.
- [colonias.md](producto/colonias.md): cómo armar el polígono de una colonia en cualquier municipio (oficial, OSM, votación de direcciones sobre manzanas o dibujo del equipo), con el prototipo de López Cotilla.
- [plan-nacional.md](producto/plan-nacional.md): qué falta para tener el paquete ambiental y el dataset de vivienda en todo el país, y en qué orden.
- [vista-riesgos.md](producto/vista-riesgos.md): la tabla de Riesgos en `/mapa` (antes `/riesgos`, primera plantilla), cada peligro de una zona por separado con la gente dentro y cerca; lista, matriz por municipio y mapas chicos, qué dice cada celda y la iconografía.
- [comparacion-ciudades.md](producto/comparacion-ciudades.md): calor, dosel, NDVI, censo y marginación (2020, y 2010 en tablas) por AGEB de la ZMG y seis metrópolis más, y la entrega vigente en shapefile, solo 2020, de GDL, MTY y QRO, con la entrega para ArcGIS y Mapo y cómo comprobar cada número.
- [vista-vivienda.md](producto/vista-vivienda.md): acetato de vivienda en `/mapa`, un indicador de una sola fuente a la vez (por municipio, o el valor de suelo por AGEB) y la ficha con SHF, SNIIV, Intercensal y ENVI por separado.
- [precio-estimado.md](producto/precio-estimado.md): precio de vivienda estimado por AGEB como rango con cobertura medida; hecha la forma (catastro y rango conformal, validados por bloques), pendiente la escala de mercado.
- [citar.md](producto/citar.md): enlace permanente de `/mapa` y su tabla de Riesgos (qué parámetros guarda y cómo se validan) y "Cómo citar" con la fuente original primero, en APA y BibTeX, con la versión de la tabla.
- [accesibilidad.md](producto/accesibilidad.md): la tabla de Servicios en `/mapa` (antes `/accesibilidad`), cuánta gente vive a más de N minutos a pie, en auto o en transporte público (r5 con los GTFS) de cada servicio (salud, escuelas por nivel, supermercado, estaciones de transporte masivo de 13 sistemas del país), cada uno con su grupo de población; cómo se calcula por estado y por qué las escuelas solo desde AGEB.
- [escalas.md](producto/escalas.md): escala de color por clases (paleta, método, clases, invertir), lecturas del censo (conteo en círculos, tasas, combinados con su fórmula), dos indicadores (círculos, 3x3, altura) y la confianza como transparencia.
- [isocronas.md](producto/isocronas.md): alcances en auto apilados en `/mapa` (hasta cinco), con la gente dentro de cada uno, en todos y en alguno, y cómo se cuenta.
- [transporte.md](producto/transporte.md): acetato "Transporte público" en `/mapa` (rutas del GTFS con cada cuánto pasan en hora pico, o de OSM sin horarios) y las paradas como servicio en `/accesibilidad`.
- [perfil.md](producto/perfil.md): `/perfil` de cualquier zona: qué nivel tiene cada dato, cómo se estima una colonia (medido contra manzanas), cómo se buscan zonas parecidas sin puntaje y la ficha A4 para imprimir.
- [zona.md](producto/zona.md): la zona común de todas las vistas (estado, municipios, metrópoli, colonia, CP, dibujo o círculo), su clave en la URL, la zona guardada en la cuenta, cómo calcula cada vista con ella y las islas lejanas que no se dibujan.
- [logistica.md](producto/logistica.md): `/logistica`, rutas con flota mixta, varios depósitos, horario y vehículos permitidos por parada, combustible y casetas por ruta, y la zona de reparto (cuántos vehículos hacen falta, con tres sorteos).
- [marcas.md](producto/marcas.md): marcas del equipo en la sesión y en `/mapa`: las cinco formas y sus topes, la nota larga y el lápiz por persona.
- [datos-propios.md](producto/datos-propios.md): archivos del equipo (tabla, vectorial, ráster) como acetato, su cruce con fuentes públicas, la distancia entre capas y el valor de un ráster: formatos, límites, ubicación, procedencia, permisos y qué se guarda.
- [configuracion.md](producto/configuracion.md): `/configuracion` con barra lateral, modo sudo por apartado, seguridad (segundo factor, passkeys, sesiones, registro) y las preferencias de la cuenta (tema, menos movimiento, alto contraste, daltonismo, cifras y fechas): qué guarda cada una y dónde se aplica.
- [mapa-completo.md](producto/mapa-completo.md): exportar `/mapa` como lámina en PNG, PDF o SVG (carta, A4, tabloide, 1080x1350), en planta o explotada (una hoja por acetato): qué lleva, de dónde sale la leyenda, la atribución de OSM, el modo infografía con logo que no se sube y las tipografías servidas por Mapo.
- [metas.md](producto/metas.md): metas guiadas en `/mapa` (restaurante, sucursal, brechas de servicios, gente cerca de un peligro, transporte contra densidad, vivir sin auto, rentar, consultorio, guardería, personas mayores, biblioteca, agua, árboles, calle de noche, camino a la escuela): cada criterio por separado con sí, no o sin dato por lugar, la intersección que se arma prendiendo criterios y lo que dice cada plantilla de sus límites.
- [descargas.md](producto/descargas.md): los datos de los acetatos puestos en CSV, TSV, XLSX, GeoJSON, GeoPackage, Shapefile, GeoParquet o SQL, gratis por zona, con las fuentes dentro del archivo, y cómo se validó cada formato.
- [caminabilidad.md](producto/caminabilidad.md): qué llega a manzana (entorno urbano 2020 por frente, calor, dosel, altura de Open Buildings 2.5D y sombra sobre la banqueta), qué solo a AGEB (cruces, mezcla de DENUE, viento) y qué no se midió; desde la sesión 36, el entorno, la traza, la mezcla, el calor y el dosel en Mapo (acetato "Calle a pie", documento de `/perfil`, cargas y validación).
- [datos.md](producto/datos.md): `/datos`, qué fuentes hay en cada estado y municipio y qué parte de sus AGEB o manzanas cubren: plano pintado por una fuente elegida (nunca por un conteo de fuentes), ficha por tema que dice lo que falta, y cómo se recalcula tras cada carga.
- [mapa-sin-cuenta.md](producto/mapa-sin-cuenta.md): `/mapa` abierto sin cuenta: qué se puede, qué no (datos propios, marcas, descargas) y los topes de consultas por IP.

## Arquitectura

- [stack.md](arquitectura/stack.md): por qué Elixir + Python + Postgres/PostGIS, OR-Tools para VRP, OSRM para isócronas, y lo que se descartó.
- [estructura.md](arquitectura/estructura.md): carpetas del repo y cómo se hablan `mapo`, `mapo_core` y la base.
- [decisiones.md](arquitectura/decisiones.md): Gaiarda vendorizado, sin puntaje único, solo español, identidad visual.

## Fuentes de datos

Una por fuente: de dónde sale, cómo se carga, sus problemas conocidos y las cifras reales con que se validó.

- [plano.md](fuentes/plano.md): el mapa base de todas las vistas (Protomaps recortado a México, servido por Mapo), cómo se extrae y sus licencias.
- [geo-censo.md](fuentes/geo-censo.md): marco geoestadístico (estados, municipios, AGEBs) y censo de población.
- [denue.md](fuentes/denue.md): negocios (comercio), desde la descarga masiva por estado.
- [enigh.md](fuentes/enigh.md): ingreso y gasto de hogares (consumo).
- [enoe.md](fuentes/enoe.md): ocupación y empleo (laboral).
- [sesnsp.md](fuentes/sesnsp.md): incidencia delictiva (seguridad), carga manual.
- [osrm.md](fuentes/osrm.md): ruteo por carretera, demo público contra servidor propio, y el perfil a pie por estado.
- [ambientales.md](fuentes/ambientales.md): agua, acuíferos, descargas, emisiones, uso de suelo, incendios y más, en crudo, y cómo recortarlas a una zona como paquete para SIG.
- [localidades.md](fuentes/localidades.md): las 189,432 localidades del Censo 2020 (ITER) de todo el país, con su punto, validadas contra los totales; destino de la distancia en Mapo.
- [entorno-urbano.md](fuentes/entorno-urbano.md): lo que vio el Censo 2020 en cada frente de manzana (banqueta, rampa, árboles...), los cruces de calles de OSM y la mezcla de DENUE por AGEB, el calor, el dosel, la altura y la sombra de edificios por manzana de 23 metrópolis, y el viento por AGEB: de dónde salen y cómo se cargan.
- [edificios.md](fuentes/edificios.md): huellas de edificios de Overture Maps (OSM, Microsoft y Google) recortadas a una caja, con su validación contra el censo por manzana y cuántos traen altura en México (1.7 %, casi todos en Tijuana).
- [iieg-oferta.md](fuentes/iieg-oferta.md): precios de oferta de vivienda del IIEG por anuncio y colonia, seis municipios de la ZMG; el MEDV del dataset de vivienda desde la v8.
- [shf.md](fuentes/shf.md): índice SHF de precios de la vivienda, trimestral desde 2005, por estado, 8 zonas metropolitanas y 74 municipios; qué municipios forman cada zona y con cuántos avalúos.
- [sniiv.md](fuentes/sniiv.md): créditos y subsidios para vivienda por municipio y año (SNIIV), por organismo, destino y segmento de valor.
- [eic2025.md](fuentes/eic2025.md): Intercensal 2025 por municipio, con su precisión: vivienda (tenencia, escrituras, servicios) y movilidad (tiempo y medio de traslado al trabajo y a la escuela).
- [acuiferos.md](fuentes/acuiferos.md), [renameca.md](fuentes/renameca.md), [repda.md](fuentes/repda.md), [retc.md](fuentes/retc.md), [siap.md](fuentes/siap.md), [firms.md](fuentes/firms.md), [uso-suelo.md](fuentes/uso-suelo.md), [anp.md](fuentes/anp.md), [sequia.md](fuentes/sequia.md), [defunciones.md](fuentes/defunciones.md): fuentes ambientales cargadas (sesión 22).
- [morbilidad.md](fuentes/morbilidad.md): incidencia por estado y edad de 14 enfermedades de origen hídrico (Anuario de Morbilidad de la DGE, 2010-2025), leída de PDF por posición de columna.
- [declaratorias.md](fuentes/declaratorias.md): declaratorias de emergencia y desastre de Protección Civil desde 2018, con los municipios de cada una empatados contra el catálogo nacional (exacto, parcial, aproximado).
- [riesgo-geologico.md](fuentes/riesgo-geologico.md): inventario de INEGI de sismos, movimientos en masa, volcanes, inundaciones, subsidencia y erosión de playas: lo observado, no la susceptibilidad.
- [ciclones.md](fuentes/ciclones.md): trayectorias de los ciclones del Atlántico y del Pacífico (HURDAT2 de NOAA) cada 6 horas, con categoría y toque en tierra.
- [inegi-tematico.md](fuentes/inegi-tematico.md): climas (Köppen-García, humedad del suelo, isotermas, isoyetas) y fisiografía (provincias, subprovincias, topoformas) de INEGI a 1:1 000 000.
- [sina.md](fuentes/sina.md): tablas del SINA de Conagua bajadas a mano: agua renovable, grado de presión, disponibilidad por cuenca, riego, precipitación por región, cloración por municipio y emergencias hidroecológicas.
- [marginacion-urbana.md](fuentes/marginacion-urbana.md): índice y grado de marginación urbana 2020 de CONAPO por AGEB, en la cédula de `/perfil` junto al rezago social y como acetato de `/mapa`.
- [inegi-climas.md](fuentes/inegi-climas.md): normales de Climas 1902-2011 de INEGI (rásters a 250 m, resumidos por estado y municipio) e índices de extremos climáticos de 1,494 estaciones del SMN con su tendencia.
- [era5.md](fuentes/era5.md): temperatura, lluvia y viento de ERA5 (Copernicus) por estado y municipio, mes a mes desde 1995 y por hora del día, con su sesgo medido contra el SINA.
- [sinaica.md](fuentes/sinaica.md): calidad del aire de las estaciones de SINAICA, datos horarios crudos resumidos por día, con su unidad y sin índice; cómo se bajan sin descarga masiva.
- [sep.md](fuentes/sep.md): escuelas del Catálogo de Centros de Trabajo de la SEP con su punto, nivel y turnos, también las del campo; destino de las escuelas en `/accesibilidad`, validado contra Principales cifras.
- [clues.md](fuentes/clues.md): establecimientos de salud de la DGIS con institución, tipo, estatus y coordenadas; qué es público y a quién atiende, y las coordenadas y claves mal capturadas.
- [imss.md](fuentes/imss.md): empleo formal del IMSS por municipio y grupo de actividad (puestos, salario de cotización), con la equivalencia de claves IMSS a INEGI; validado al puesto contra el IMSS y el IIEG.
- [envi.md](fuentes/envi.md): ENVI 2020, renta mensual y valor estimado de la vivienda por estado.
- [gtfs.md](fuentes/gtfs.md): los 17 GTFS abiertos de México (dónde se buscaron, productor y licencia de cada uno), cómo se cuenta la frecuencia en hora pico, la frecuencia de relleno, y las rutas de OSM de todo el país como respaldo.
- [censos-economicos.md](fuentes/censos-economicos.md): Censos Económicos 2024 por municipio y sector (unidades, personal, remuneraciones, ingresos, valor agregado de 2023), validados contra la monografía de INEGI.
- [efipem.md](fuentes/efipem.md): finanzas públicas municipales de INEGI, ingresos y egresos por capítulo y predial, 2019 a 2023.
- [rezago-social.md](fuentes/rezago-social.md): Grado de Rezago Social por AGEB urbana 2020 de CONEVAL, validado contra su comunicado; en `/perfil` y como acetato de `/mapa`.
- [cngmd.md](fuentes/cngmd.md): Censo Nacional de Gobiernos Municipales 2025: instrumentos de planeación territorial, catastro y predial y protección civil de cada municipio, validados contra los tabulados.
- [zonas.md](fuentes/zonas.md): Metrópolis de México 2020, las colonias de CONAPO y los polígonos de CP de SEPOMEX; por qué el CP de CONAPO no sirve, medido contra DENUE.
- [casetas.md](fuentes/casetas.md): tarifas vigentes de CAPUFE (del PDF oficial) y casetas de OSM, cómo se emparejan y cuándo una ruta cruza una.
- [combustible.md](fuentes/combustible.md): precio del litro por estado de lo que reportan las estaciones a la CRE, validado contra Profeco.
- [especies.md](fuentes/especies.md): plantas vasculares registradas en GBIF alrededor de una zona, con su estatus en México (Enciclovida) y el cruce con GRIIS, para elegir árboles nativos.
- [imagenes.md](fuentes/imagenes.md): compuestos de Sentinel-2 y Landsat y WorldCover por zona, desde el STAC de Planetary Computer.

## Guías

- [replicar.md](guias/replicar.md): rehacer el paquete ambiental o el dataset de vivienda para otra zona, con la procedencia de cada dato, y subirlos a Mapo.
- [Prueba de carga del buscador](guias/carga.md)

## Desarrollo

- [desarrollo.md](desarrollo.md): levantar, probar, cargar datos y problemas de Docker/Phoenix ya resueltos.
- [despliegue.md](despliegue.md): compose de producción, secretos, acceso por Tailscale, correo a mano, migraciones, primera carga de datos, respaldos y OSRM propio.

## Historial

Qué se construyó en cada etapa, por qué así y qué bugs reales aparecieron.

- [Fase 0: fundación](historial/fase-0-fundacion.md)
- [Fase 1: autenticación](historial/fase-1-autenticacion.md)
- [Fase 2: equipos y colaboración](historial/fase-2-equipos-y-colaboracion.md)
- [Fase 3: mapo_core, OSRM y VRP](historial/fase-3-mapo-core.md)
- [Fase 4: isócronas](historial/fase-4-isocronas.md)
- [Fase 5: modo técnico](historial/fase-5-modo-tecnico.md)
- [Pulido de interfaz, agosto 2026](historial/2026-08-pulido.md)
- [Pantalla de logística, septiembre 2026](historial/2026-09-logistica.md)
- [Limpieza de código, octubre 2026](historial/2026-10-limpieza.md)
- [Rendimiento, octubre 2026](historial/2026-10-rendimiento.md)
- [Concepto visual, octubre 2026](historial/2026-10-concepto-visual.md)
- [Rediseño del núcleo, octubre 2026](historial/2026-10-rediseno-nucleo.md)
- [Rediseño del resto, octubre 2026](historial/2026-10-rediseno-resto.md)
- [Capa "Tus marcas", octubre 2026](historial/2026-10-tus-marcas.md)
- [Revisión contra anti-vibecode, octubre 2026](historial/2026-10-anti-vibecode.md)
- [Preparar el hosteo, octubre 2026](historial/2026-10-hosteo.md)
- [Primer despliegue, octubre 2026](historial/2026-10-despliegue.md)
- [Fase 6a: intenciones y rubros, noviembre 2026](historial/2026-11-intenciones.md)
- [Fase 6b: buscador, noviembre 2026](historial/2026-11-buscador.md)
- [Fase 7: casos por rubro, noviembre 2026](historial/2026-11-casos-rubro.md)
- [Recomendaciones: zonas candidatas, noviembre 2026](historial/2026-11-zonas-candidatas.md)
- [Datos propios, noviembre 2026](historial/2026-11-datos-propios.md)
- [Cruce de datos propios, noviembre 2026](historial/2026-11-cruce.md)
- [Pasada final de diseño, noviembre 2026](historial/2026-11-diseno-final.md)
- [Pasada de seguridad, noviembre 2026](historial/2026-11-seguridad.md)
- [Fuentes ambientales y vista de riesgos, noviembre 2026](historial/2026-11-fuentes-ambientales-riesgos.md)
- [Patrones por rubro, noviembre 2026](historial/2026-11-patrones-rubro.md)
- [Distancia entre capas, noviembre 2026](historial/2026-11-distancia-capas.md)
- [Frontera agrícola y ráster con valor por píxel, noviembre 2026](historial/2026-11-raster-valores.md)
- [Fechas, marginación y colonias, noviembre 2026](historial/2026-11-fechas.md)
- [Fuentes de vivienda, noviembre 2026](historial/2026-11-fuentes-vivienda.md)
- [Vista de vivienda y especies nativas, noviembre 2026](historial/2026-11-vista-vivienda-especies.md)
- [Precio estimado: forma y rango, noviembre 2026](historial/2026-11-precio-estimado.md)
- [Cómo citar y enlaces permanentes, noviembre 2026](historial/2026-11-citar.md)
- [Empleo formal del IMSS, noviembre 2026](historial/2026-11-empleo-imss.md)
- [Accesibilidad a servicios, noviembre 2026](historial/2026-11-accesibilidad.md)
- [Transporte público, noviembre 2026](historial/2026-11-transporte.md)
- [Fuentes económicas y municipales, noviembre 2026](historial/2026-11-fuentes-municipales.md)
- [Plano común con MapLibre y mapa base propio, noviembre 2026](historial/2026-11-plano-maplibre.md)
- [Selector de zona común, noviembre 2026](historial/2026-11-zona-comun.md)
- [Buscador sin mapa, autocompletado y menú de rubros, noviembre 2026](historial/2026-11-buscador-sin-mapa.md)
- [Organización de `/mapa`: mesa neutra, pila arrastrable, alcances apilados y rutas con color, noviembre 2026](historial/2026-11-organizacion-mapa.md)
- [Escalas y dos indicadores, noviembre 2026](historial/2026-11-escalas.md)
- [Marcas, segunda vuelta, noviembre 2026](historial/2026-11-marcas.md)
- [Zonas metropolitanas y avalúos del SHF, noviembre 2026](historial/2026-11-shf-zonas.md)
- [Riesgos y servicios legibles, noviembre 2026](historial/2026-11-cotejo.md)
- [Perfil de cualquier zona y zonas que se parecen, noviembre 2026](historial/2026-11-perfil-zona.md)
- [Logística: flota mixta, depósitos, casetas y zonas de reparto, noviembre 2026](historial/2026-11-logistica.md)
- [Configuración, seguridad de la cuenta y equipos, noviembre 2026](historial/2026-11-configuracion.md)
- [Mapa completo e infografía, noviembre 2026](historial/2026-11-mapa-completo.md)
- [Metas guiadas, noviembre 2026](historial/2026-11-metas.md)
- [Pulido final de diseño: IBM Plex, cinta en columna, foto de perfil, descargas en las tres vistas, buscador con zona, noviembre 2026](historial/2026-11-pulido-final.md)
- [Modularidad: un módulo por acetato, un router por dominio y avisos de tamaño, diciembre 2026](historial/2026-12-modularidad.md)
- [Última pasada de seguridad: topes de memoria, tiempo y consultas por cuenta, diciembre 2026](historial/2026-12-seguridad.md)
- [`/mapa` sin cuenta, con tope de consultas por IP, diciembre 2026](historial/2026-12-mapa-sin-cuenta.md)
- [Códigos postales de SEPOMEX de los 32 estados, octubre de 2026, diciembre 2026](historial/2026-12-sepomex.md)
- [Fuentes automáticas: revisión diaria, DENUE 11_2026 y respaldo al prender, diciembre 2026](historial/2026-12-fuentes-automaticas.md)
- [Sesión 32: pendientes técnicos, diciembre 2026](historial/2026-12-pendientes-tecnicos.md)
- [Sesión 33: el resto del país, diciembre 2026](historial/2026-12-resto-del-pais.md)
- [Sesión 34: vista explotada, ficha A4 y altura de edificios, diciembre 2026](historial/2026-12-visuales-archimap.md)
- [Sesión 35: estudio de caminabilidad y ambiente por manzana, diciembre 2026](historial/2026-12-caminabilidad.md)
- [Sesión 36: caminabilidad en Mapo, diciembre 2026](historial/2026-12-calle-a-pie.md)
- [Sesión 37: edificios en 3D, sombra y viento, diciembre 2026](historial/2026-12-edificios-sombra-viento.md)
- [Sesión 38: calor, dosel y sombra en seis metrópolis más, diciembre 2026](historial/2026-12-seis-metropolis.md)
- [Sesión 39: `/datos`, qué datos hay en cada estado y municipio, diciembre 2026](historial/2026-12-datos.md)
- [Sesión 41: sombra con árboles y relieve, diciembre 2026](historial/2026-12-sombra-total.md)
- [Sesión 43: calles en metros y alumbrado de la calle, diciembre 2026](historial/2026-12-calles-metros.md)
- [Sesión 44: copa de árboles con CHMv2 y en clases con nombre, diciembre 2026](historial/2026-12-copa-v2.md)
- [Sesión 45: la copa revisada en producción y lo demás de la calle en metros, diciembre 2026](historial/2026-12-calle-metros-45.md)
- [Sesión 46: sombra y viento de los edificios en 3D, diciembre 2026](historial/2026-12-sombra-3d.md)
- [Sesión 47: hora del día y clima de esa hora en 3D, diciembre 2026](historial/2026-12-hora-3d.md)
- [Sesiones 48 y 49: el catálogo en /datos, "Añadir capa" y /riesgos y /accesibilidad como plantillas de /mapa, diciembre 2026](historial/2026-12-catalogo.md)
- [Sesión 50: descargar las tablas, círculo en el plano, servicio sin consultar e islas lejanas, diciembre 2026](historial/2026-12-plantillas-islas.md)
- [Sesión 51: el buscador medido con 102 preguntas y el analizador ampliado, diciembre 2026](historial/2026-12-buscador-lectura.md)
- [Sesión 52: árboles en 3D que tapan el sol, diciembre 2026](historial/2026-12-arboles-3d.md)
- [Sesión 53: la noche con el alumbrado del censo, diciembre 2026](historial/2026-12-noche-alumbrado.md)
- [Sesión 54: nubes de ERA5 en la sombra del 3D, diciembre 2026](historial/2026-12-nubes-3d.md)
- [Sesión 55: destinos del estado vecino en la accesibilidad, diciembre 2026](historial/2026-12-accesibilidad-vecinos.md)
- [Sesión 56: viajes en transporte público con r5, y lo revisado de silla de ruedas, piso táctil y ciclovías, diciembre 2026](historial/2026-12-transporte-publico.md)
- [Sesión 57: calor, dosel, sombra y 3D en nueve metrópolis más, y paradas que salían lejos, diciembre 2026](historial/2026-12-nueve-metropolis.md)
- [Sesión 57, después: el botón de 3D acerca a donde vive gente, diciembre 2026](historial/2026-12-centro-3d.md)
- [Sesión 58: tres puntos habitados por AGEB en las zonas candidatas, diciembre 2026](historial/2026-12-puntos-ageb.md)
- [Sesión 59: tablas ligadas al plano, mapas guardados y combinados, diciembre 2026](historial/2026-12-tablas-mapas-guardados.md)
- [Sesión 60: ordenar y comparar lugares en el buscador, y diez metas más, diciembre 2026](historial/2026-12-preguntas-metas.md)
- [Sesión 61: mapas ligados, uno que sigue a otro, diciembre 2026](historial/2026-12-mapas-ligados.md)
- [Sesión 62a: la cadena lista para el resto del país, y el horario de verano de la frontera, diciembre 2026](historial/2026-12-pais-al-detalle.md)
- [Sesión 62b: calor, dosel, sombra y 3D en las 92 metrópolis, diciembre 2026](historial/2026-12-metropolis-92.md)
- [Sesión 62c: las 311 ciudades de 15 mil habitantes o más fuera de metrópoli, diciembre 2026](historial/2026-12-localidades-311.md)
- [Sesión 62c, etapas D y E: las otras 2,825 localidades, diciembre 2026](historial/2026-12-localidades-2825.md)

## Gaiarda

- [referencia.md](gaiarda/referencia.md): resumen de Gaiarda 0.3.0, sus fuentes y lecciones.
- [rutas.md](gaiarda/rutas.md): cómo calcula rutas de turismo (TSP), base de la logística de Mapo.
