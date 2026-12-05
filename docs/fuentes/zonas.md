# Zonas: metrópolis, colonias y códigos postales

Las fuentes de la zona común (`../producto/zona.md`) que no son el Marco Geoestadístico
(`geo-censo.md`): de qué metrópoli es cada municipio, el polígono de cada colonia y el de
cada código postal.

## Metrópolis de México 2020

SEDATU, CONAPO e INEGI, *Metrópolis de México 2020*, edición 2024
([PDF](https://www.gob.mx/cms/uploads/sedatu/MM2020_06022024.pdf)). Delimita 92
metrópolis: 48 zonas metropolitanas, 22 metrópolis municipales y 22 zonas conurbadas, con
sus municipios. Solo existe en PDF.

- Tabla: `mapo_core/src/mapo_core/metropolis_2020.csv` (clave, nombre, municipio),
  sacada de los cuadros del documento en la sesión 22 para la comparación de ciudades
  (`scripts/ambiental/metropolis_2020_municipios.csv`). La clave es estado, tipo (1 zona
  metropolitana, 2 metrópoli municipal, 3 zona conurbada) y número: `14.1.01` es la de
  Guadalajara.
- **Faltaba una:** al cruzar las claves de la tabla con las del PDF (con `pdftotext`)
  salió que no estaba Los Cabos (`03.2.02`, metrópoli municipal, municipio 03008). Se
  agregó en la sesión 29b; la tabla de la sesión 22 sigue sin ella, pero ninguna de las
  siete ciudades comparadas es esa.
- Carga: `python -m mapo_core.cli metropolis` (reemplaza todo; se niega si no son 92).
  Validado: 92 metrópolis, 421 municipios (345, 22 y 54 por tipo), como el documento.
- **Corregida el 2026-12-05** (sesión 33): la tabla traía 423 porque las tres metrópolis
  municipales de Tamaulipas (Ciudad Victoria, Matamoros, Nuevo Laredo) tenían de más a
  Nogales, Sonora (26043), y a Tulancingo le faltaba Santiago Tulantepec (13056). Salió al
  ver «Ciudad Victoria · Sonora, Tamaulipas» en las zonas que se parecen; se cotejó cada
  metrópoli contra el cuadro 5.2 y el anexo del PDF.
- La ZMG oficial de 2020 son 7 municipios (Guadalajara, Zapopan, Tlaquepaque, Tonalá,
  Tlajomulco, El Salto y Juanacatlán). El dataset de vivienda usa 10 (con Ixtlahuacán de
  los Membrillos, Zapotlanejo y Acatlán de Juárez, de delimitaciones anteriores): no son
  la misma zona.
- Una metrópoli puede cruzar estados (Puerto Vallarta con Bahía de Banderas, en Nayarit):
  si un municipio no está cargado, la zona queda sin él y lo dice (`faltan`, `aviso`).

## Colonias de CONAPO

Cartografía del Índice de marginación urbana 2020 de CONAPO, la única fuente nacional
con polígono de colonia (`../producto/colonias.md`).

- URL: `https://conapo.segob.gob.mx/work/models/CONAPO/Datos_Abiertos/Colonia/imc2020_shp.zip`
  (38 MB, sha256 `69d73b5b…a278426`, bajado el 2026-11-22). En
  `mapo_core/data/colonias/` (gitignorada).
- Shapefile en Lambert ITRF 2008 (EPSG 6372), UTF-8: 74,226 colonias con clave
  (`CVE_COL`, como `14098_0135`), nombre, CP, municipio, localidad, población estimada,
  componentes e índice de marginación, y su clasificación (Colonia, Fraccionamiento,
  Barrio, Pueblo...; `-` en las localidades que cuenta enteras, que Mapo muestra como
  "Asentamiento").
- Carga: `python -m mapo_core.cli colonias /app/data/colonias/imc2020_shp.zip` (todo el
  país, reemplaza todo; unos 3 minutos en Aerilate). Se reproyecta a 4326 y se repara con
  `ST_MakeValid`: 74,226 cargadas, ninguna inválida. Se guarda el nombre sin acentos para
  buscar.
- Los nombres vienen sin acentos y a veces con mayúsculas raras ("Lopez Cotilla",
  "Guadalupana Ii Seccion"): se muestran tal cual.

### El CP de CONAPO no sirve como polígono de CP

Se probó armar el polígono de cada CP con las colonias de CONAPO que lo declaran, y se
midió contra DENUE, que trae el CP de cada negocio (Jalisco, 401,707 negocios con
coordenadas y CP):

- Solo 68.7 % de los negocios ubicados en una colonia cae en una con el mismo CP que
  declara. En 55,463 coincide hasta el nombre de la colonia y aun así el CP es otro.
- En las colonias con 5 negocios o más (3,392), el CP de CONAPO coincide con el de la
  mayoría de los negocios en 2,201 (65 %); en 941 una mayoría clara (60 % o más) dice
  otro.
- En los casos que se pueden comprobar, DENUE acierta: Americana es 44160 (CONAPO dice
  44100), Moderna 44190 (44150), Jardines del Bosque 44520 (44320), Chapalita de
  Guadalajara 44500 (45510).
- La causa de fondo: un polígono de CONAPO junta varias colonias de SEPOMEX. La
  "Americana" de CONAPO tiene 996 negocios con 44160, 219 con 44130 y 180 con 44600. En
  Jalisco salen 673 CP de CONAPO contra 1,631 que declara DENUE: 932 CP de DENUE no tienen
  ninguna colonia.
- Los CP de la Ciudad de México vienen sin el cero de la izquierda (`9700` es 09700, 1,340
  colonias) y 1,051 colonias traen CP `0`.

Por eso la tabla `colonias` no guarda el CP y el detalle de una colonia no lo muestra.

## Códigos postales de SEPOMEX

Correos de México publica en datos.gob.mx "Códigos postales por entidad federativa": un
shapefile por estado con solo `d_cp` y el polígono. Se actualiza cada semestre; la versión
cargada es la de **octubre de 2026** (32 estados, 35,616 CP), y esa fecha va en la fuente
de cada zona de CP (`zona.FUENTE_CP`). Licencia CC BY 4.0 según quienes lo han usado:
confirmarla en la ficha al bajarlo.

- **Se baja a mano:** `repodatos.atdt.gob.mx` y la API de datos.gob.mx responden 403 de
  Akamai a los programas (2026-11-22 y 2026-12-01), y el Internet Archive no tiene copia.
  Desde el navegador, los 32 zips a `~/srv/mapo-crudos/zonas/sepomex-AAAA-MM/` en
  Pixilate. No entra en la revisión automática diaria: se carga a mano cada semestre.
- **Cómo vienen (octubre de 2026):** nombre por abreviatura (`CP_Jal.zip`, `CP_CDMX.zip`,
  `CP_Qroo.zip`), no por clave. Proyección Lambert con los parámetros de INEGI (paralelos
  17.5 y 29.5, origen 12, meridiano -102, falso este 2,500,000) pero con datum
  "D_unknown" sobre el elipsoide WGS84 en vez de ITRF 2008; con esos parámetros la
  diferencia es de milímetros, así que se lee como EPSG:6372. Un polígono por CP.
- Carga: `python -m mapo_core.cli codigos_postales /crudos/*.zip`. El estado sale del
  nombre (clave o abreviatura; `sepomex.ABREVIATURAS_ESTADO`) y se reemplaza entero; un CP
  partido en varios polígonos se une; acepta WGS84 o la Lambert de INEGI reconocida por
  sus parámetros, y se niega con otra proyección; rellena el cero de la izquierda. Al
  terminar dice cuántos negocios de DENUE del estado caen dentro del polígono del CP que
  declaran.
- **Validado con datos reales (2026-12-01):** los centroides de 06000, 44160, 45010,
  64000 y 97000 caen en el Zócalo, el centro de Guadalajara, Zapopan, Monterrey y Mérida;
  el 44160 en el plano sigue Vallarta, Federalismo, La Paz y Colonias. Ninguna geometría
  inválida; ningún CP de Jalisco tiene su punto interior fuera de Jalisco. De 401,707
  negocios de DENUE en Jalisco, el 76.6 % cae dentro de su CP; de los que no, 51,165
  están a menos de 500 m (la orilla del CP es la calle donde se ubica el negocio), 14,847
  a más de 2 km (CP mal declarado en DENUE) y 7,628 declaran un CP que no existe.
