# Cómo citar y enlaces permanentes

Mapo quiere ser una referencia que se pueda citar. Cada capa ya trae fuente,
fecha y método en pantalla; esto agrega dos cosas: una URL que reconstruye lo
que se está viendo y un texto de cita listo para copiar. Hecho en la sesión 24
(`docs/historial/2026-11-citar.md`).

## Reglas

- **La fuente original va primero.** El autor de la cita es quien produjo el
  dato (INEGI, SEDATU, SHF, IIEG, Conagua...). Mapo aparece solo como "Procesado
  por Mapo", con lo que se vio y la versión de la tabla.
- **Nada inventado.** Si no se comprobó el año de publicación, va "s. f.";
  si no hay una liga estable de la fuente, se omite. El periodo de los datos va
  aparte ("Datos de 2025, segmento Media").
- **Lo de un equipo nunca va en el enlace de la cita.** "Tus datos" no tiene
  botón de cita. La sesión de marcas sigue en la barra de direcciones (ya iba,
  y la revisa el scope), pero el enlace permanente de la cita no la lleva.
- **Nada de la URL llega al SQL sin pasar por su catálogo.** Un valor fuera de
  catálogo se ignora sin error y la URL se corrige a lo que de verdad se ve.

## Qué guarda la URL

### `/mapa`

| Parámetro | Qué es | Se valida contra |
|---|---|---|
| `zona` | La zona del membrete, como clave de la zona común (`zona.md`): `zona=mun:14039,14120` | `zona.validar` de mapo_core; una que no resuelve se ignora |
| `ent`, `mun` | Enlaces de antes de la 29b: se leen como `mun:` o `ent:` y la URL se reescribe con `zona` | Dos y tres dígitos |
| `censo` | Indicador del acetato "Censo por AGEB" | `MapoCore.indicadores_censo/0` |
| `como`, `b` | Cómo se lee (`pct`, `mil`, `km2`, `ab`, `dif`, `cambio`; sin él, la primera de su lista) y el B de un combinado (`escalas.md`) | `MapoWeb.LecturaCenso.normalizar/1` |
| `censo2`, `como2`, `modo2` | Segundo indicador, cómo se lee y, con dos tasas, `modo2=altura` (sin él, 3x3) | Lo mismo |
| `esc`, `vesc` | Escala del censo y de vivienda: `paleta:metodo:clases[:inv]`, o con manual los cortes (`viridis:manual:10,20,30`) | `MapoWeb.Escala.de_url/1`; lo de fuera vuelve a la de omisión |
| `viv`, `anio`, `seg` | Indicador de vivienda, año y segmento del SNIIV | El catálogo de `/vivienda/catalogo` |
| `ficha` | Municipio con la ficha de vivienda abierta, por cvegeo (`14039`) | Cinco dígitos; los enlaces de antes de la 29d traen tres y se leen con el primer estado de la zona; mapo_core responde 404 si no existe |
| `negocios` | "Área por negocio" puesto, con su giro (vacío: todos) | Texto de hasta 60 caracteres; mapo_core lo pasa por la tabla de rubros o como parámetro |
| `municipios=1` | Acetato "Municipios" puesto | Solo `1` |
| `riesgos`, `cerca` | Acetato "Riesgos": claves separadas por coma y metros alrededor | Los peligros dibujables de `MapoWeb.Cotejo` y las cinco cercanías; lo demás se ignora |
| `alrededor` | Acetato "Riesgos": hasta cuántos km buscar sismos, volcanes y ciclones | 25, 100 o 200; 50 no se escribe; lo demás se ignora |
| `servicio`, `modo`, `umbral` | Acetato "Servicios" | Los servicios del modo, `pie` o `auto`, de 1 a 120 minutos; lo raro cae a centro de salud, a pie, 15 |
| `grado` | Acetato "Rezago y marginación": `rezago` (CONEVAL) o `marginacion` (CONAPO) | Esas dos; lo demás se ignora |
| `calle` | Acetato "Calle a pie": `banqueta`, `rampa`, `paso_peatonal`, `arboles`, `alumbrado`, `restriccion_peatones`, `recubrimiento`, `temperatura`, `dosel`, `altura`, `sombra_jun_09` a `sombra_dic_15`, `cruces`, `puntas`, `perimetro`, `mezcla` o `viento` | Esos veintiuno; lo demás se ignora |
| `edificios`, `viento`, `noche` | Edificios en 3D del acetato "Calle a pie", sus partículas de viento y la noche con el alumbrado (`caminabilidad.md`) | `1`; lo demás se ignora; sin `edificios=1` los otros dos no cuentan |
| `sol` | Temporada y hora del 3D, como `jun_1545` | Junio o diciembre, de 5 a 21 h en pasos de 5 minutos; lo demás cae a `dic_09` |
| `alcance` | Alcances en auto: `lat,lon,minutos`, hasta cinco separados por `;` (`isocronas.md`) | Lat 14 a 33.5, lon −119 a −85, de 1 a 120 minutos; uno que no pasa se salta |
| `ver` | Cinta abierta | Los acetatos de la pantalla, menos "Tus datos" |
| `meta`, `meta_val`, `meta_giro`, `meta_punto`, `meta_fuera` | Meta guiada: plantilla, valor de cada criterio (`id:valor`, vacío es lo de la zona), giro, punto y criterios apagados (`metas.md`) | `MapoWeb.Metas.de_url/1`; uno fuera de rango ignora la meta entera |
| `meta_orden`, `meta_ocultas` | La tabla de lugares de la meta: el criterio por el que va y lo oculto (`tablas.md`) | Un criterio de la meta; claves de AGEB o localidad, hasta 30 |
| `ocultos` | Municipios ocultos de la matriz abierta, de Riesgos o de Servicios (`tablas.md`) | Claves de cinco cifras, hasta 30; los que no son de la zona se sueltan |
| `cruce` | Con `meta=cruce`: los criterios de dos mapas, separados por `;`, y sus campos por `~` (`1~gente~pobtot~min~4000`); el primero es de qué mapa viene | `MapoWeb.Mapas.Cruce.de_texto/1`; uno que no se entiende ignora el cruce entero |
| `candidatas` | Acetato "Zonas candidatas": `rubro:CLAVE` o `sector:CLAVE` (`buscador.md`) | El catálogo de rubros; pide cuenta |
| `c_indicador`, `c_minimo`, `c_lejos`, `c_cerca`, `c_orden`, `c_ocultas`, `c_publicos` | Sus criterios y lo oculto: los mismos de `/buscador`, con `c_` porque `cerca` ya es de Riesgos | Los de `/buscador`, abajo |
| `sesion`, `capa` | Del equipo (ya existían) | El scope; no van en la cita |
| `mapa` | El mapa guardado que está abierto (`mapas-guardados.md`) | Que la cuenta lo pueda ver; no va en la cita |

El año del SNIIV se escribe aunque se haya pedido "último completo": el enlace
dice 2025 y sigue diciendo 2025 cuando salga 2026. La URL se reescribe con cada
cambio (`push_patch` con `replace`, sin llenar el historial) y se lee una sola
vez, al conectar. El orden de las capas en la pila no se guarda, ni el color de las
rutas. `piel` (la piel fijada, hasta la 29d) se ignora: la mesa de `/mapa` es neutra.

### La tabla de Riesgos en `/mapa` (antes `/riesgos`)

Desde la sesión 49, `/riesgos` redirige a `/mapa` (`vista-riesgos.md`) y la tabla escribe en
el enlace de `/mapa` `tabla=` (`1`, o `lista`, `matriz` o `mapas` si se eligió una vista),
`peligro=` (el abierto) y `fijas=`; la zona, la cercanía y el alrededor son los de `/mapa` y
del acetato. El círculo es `zona=cir:lon,lat,radio`. Al abrirlo se consulta igual que con el
botón, con el mismo límite de 60 por hora. `peligro` y una vista que no existen se ignoran. Las zonas fijas van en `fijas=clave~clave` (hasta cuatro, `~` entre claves
porque las de un dibujo ya usan `;` y `,`; igual en la tabla de Servicios): al abrir el enlace
se consultan junto con la principal, en paralelo, cuentan contra el mismo límite y llegan en
el orden del enlace; mientras, la matriz dice cuántas faltan. Una zona
que no resuelve no consulta. Los enlaces de `/riesgos`, también los de antes de la 29b
(`modo=municipio&ent=&mun=` y `modo=circulo&lat=&lon=&radio=`), siguen abriendo: la
redirección los traduce y suelta lo que no vale (un radio fuera de 0.1 a 25 km, una cercanía
que no es de la lista). `alrededor=` (km para sismos, volcanes y ciclones; sesión 32) solo se
escribe si no es 50.

### La tabla de Servicios en `/mapa` (antes `/accesibilidad`)

Desde la sesión 49, `/accesibilidad` redirige a `/mapa` (`accesibilidad.md`): la tabla
escribe `stabla=` (`1`, `lista`, `matriz` o `mapas`) y `fijas=`; el servicio, el modo y los
minutos son los del acetato. La redirección lee `zona=&modo=&umbral=&servicio=&vista=` y
`ent` y `mun` de antes de la 29b; un modo que no es `pie` o `auto` o un umbral fuera de 1 a
120 caen al valor inicial (a pie, 15). La
cita de cada servicio trae tres referencias: la fuente de los destinos (CLUES, DENUE u
OSM), el censo y OSM como red, con la fecha del cálculo como versión.

### `/perfil`

`zona=` (y `parecidas=` si se buscaron parecidos); ver `perfil.md`. Cada uno de
los ocho documentos tiene "Cómo citar" al pie, junto a las notas del equipo. Cita
solo las fuentes que el documento de verdad muestra para esa zona (el anexo de
rezago social, el precio de oferta o la tenencia de la Intercensal entran si
salieron), con el periodo que trae el perfil (año de SESNSP y de EFIPEM, mes del
IMSS, trimestre de la ENOE). Un documento sin datos no cita nada. El enlace va
al documento: `/perfil?zona=mun:14039#doc-demografia`. El reparto de fuentes por
documento está en `MapoWeb.PerfilLive.Citas`.

### `/buscador`

La URL lleva la pregunta, la zona, la plantilla resuelta y, en las zonas candidatas,
los criterios que se movieron y lo oculto (`buscador.md`). La
respuesta tiene "Cómo citar" al pie, con las fuentes de su intención (DENUE, el
censo y OSM según el caso, la ENOE en "dónde contratar") y el IMSS si salió el
empleo formal del rubro. El enlace es el de lo resuelto, con la plantilla.

### `/logistica`

| Parámetro | Qué es | Se valida contra |
|---|---|---|
| `paradas` | Cada una `lat,lon` y `d1` si es depósito, o su demanda, su horario en minutos del día (`540-780`) y quién puede llegar (`moto+van`); separadas por `;` | El recuadro de México, 50 paradas, 5 depósitos y los tipos de vehículo; lo que no se entiende se salta |
| `flota` | Cada grupo `tipo,cuántos,capacidad,km por litro,depósito` | Los tipos, 10 vehículos en total y los depósitos del plan |
| `jornada`, `servicio`, `cuotas=no` | Las opciones del cálculo | De 4 a 12 h; de 0 a 120 min |
| `modo=zona`, `zona`, `deposito` | Zona de reparto y su depósito | La zona común y el recuadro |
| `entregas`, `fuente`, `rubro`, `tipo`, `cap`, `rend`, `max_veh`, `jornada_h`, `sin_cuotas` | Su formulario | Lo mismo que al escribirlo a mano |
| `rutas=1` | Estaba calculado: al abrir se vuelve a calcular | Solo `1` |
| `mapa` | El mapa guardado abierto | Que la cuenta lo pueda ver |

`/logistica/juntos` solo lleva `mapa`: son los planes de ese mapa guardado.

## El texto de la cita

Botón "Cómo citar" en la cinta de cada acetato público puesto y en cada bloque
de la tabla de Riesgos. La cita se arma al tocarlo, así que la fecha de consulta y el
enlace son los de ese momento. Trae dos formatos con su botón de copiar:

```text
INEGI. (2021). Censo de Población y Vivienda 2020: principales resultados por AGEB
y manzana urbana [Conjunto de datos]. https://www.inegi.org.mx/programas/ccpv/2020/
Datos de 2020. Procesado por Mapo: Población total por AGEB, Jalisco; tabla cargada
en Mapo el 2026-08-28. Consultado el 21 de noviembre de 2026 en
https://mapo.remlam.dev/mapa?zona=ent:14&censo=pobtot&ver=coropleta
```

```bibtex
@misc{inegi_censo2020_mapo_20261121,
  author = {{Instituto Nacional de Estadística y Geografía}},
  title = {{Censo de Población y Vivienda 2020: principales resultados por AGEB y manzana urbana}},
  year = {2021},
  note = {Datos de 2020. Procesado por Mapo: ... Fuente original: https://...},
  url = {https://mapo.remlam.dev/mapa?zona=ent:14&censo=pobtot&ver=coropleta},
  urldate = {2026-11-21}
}
```

En el BibTeX se escapan `\ { } & % $ # _ ^ ~` del texto (un giro escrito puede
traer cualquier cosa); el `url` va tal cual, como lo lee biblatex.

La ficha de vivienda de un municipio junta cuatro fuentes: su cita trae una
referencia por cada una (SHF, SNIIV, Intercensal y ENVI) además del indicador
puesto.

## Versión de lo citado

- **Precio de oferta por AGEB:** la versión de la tabla del estudio (`v2`,
  columna `version` de `fuente_precio_estimado`), que mapo_core manda en el
  `meta` de `/vivienda/municipios`.
- **Lo demás:** la fecha de la última carga de la tabla en Mapo, por estado si
  la tabla es por estado. La da `GET /fuentes/carga?tabla=&cve_ent=` de
  mapo_core (`max(actualizado)`, en UTC), con un catálogo cerrado de tablas:
  `censo`, `denue`, `municipios`, `eic2025`, `sniiv`, `shf`, `envi`, `precio`.
  DENUE cambia cada semestre con el mismo nombre: su cita dice "edición vigente
  en INEGI al cargarla en Mapo el ...".
- **Tabla de Riesgos:** el periodo que trae cada bloque (`fecha_dato`), que ya dice de
  qué corte es cada fuente.

## Catálogo de referencias

En `mapo/lib/mapo_web/cita.ex`. Una entrada por fuente con autor corto (para el
texto), autor largo (para BibTeX), año comprobado o `nil`, título y liga.

| Clave | Autor | Año | Liga |
|---|---|---|---|
| `censo` | INEGI | 2021 | Programa del Censo 2020 |
| `marco` | INEGI | s. f. | Servicio `wscatgeo/v2` |
| `denue` | INEGI | s. f. | Descarga masiva |
| `clues` | DGIS, Secretaría de Salud | s. f. | Página del catálogo CLUES |
| `eic2025` | INEGI | 2026 | Zip de datos abiertos |
| `envi` | INEGI | s. f. | Zip de datos abiertos |
| `sniiv` | SEDATU | s. f. | Datos abiertos del SNIIV |
| `shf` | Sociedad Hipotecaria Federal | s. f. | API del SNIIV |
| `iieg` | IIEG | 2024 | Página del sector inmobiliario |
| `osm` | Colaboradores de OpenStreetMap | s. f. | Página de derechos (ODbL) |
| `renameca` | Conagua | s. f. | sin liga (dos archivos: superficial y subterránea) |
| `repda` | Conagua | s. f. | Zip de concesiones de los datos abiertos de Conagua |
| `acuiferos` | Conagua | 2023 (DOF) | Zip de disponibilidad de los datos abiertos de Conagua |
| `retc` | SEMARNAT | s. f. | Zip del RETC 2004-2022 en SINAT |
| `firms` | NASA FIRMS | s. f. | Sitio de FIRMS |
| `sequia` | SMN, Conagua | s. f. | Monitor de Sequía |
| `anp`, `uso_suelo` | CONANP, INEGI (copias de CONABIO) | s. f. | Geoportal de CONABIO |
| `siap` | SIAP, SADER | s. f. | Cierre agrícola |
| `defunciones` | INEGI | s. f. | Programa EDR |
| `rezago` | CONEVAL | s. f. | Página del GRS por AGEB 2020 |
| `imu` | CONAPO | 2020 | Zip `IMU_2020.zip` de los datos abiertos de CONAPO |
| `enigh` | INEGI | s. f. | Programa ENIGH 2024 |
| `enoe` | INEGI | s. f. | Programa ENOE (15 años y más) |
| `sesnsp` | SESNSP | s. f. | Datos abiertos de incidencia delictiva (gob.mx) |
| `imss` | IMSS | s. f. | Portal de datos abiertos |
| `efipem` | INEGI | s. f. | Programa EFIPEM |
| `cngmd` | INEGI | s. f. | Programa CNGMD 2025 |
| `censos_economicos` | INEGI | s. f. | Programa CE 2024 |

Las ligas de la sesión 32 se comprobaron el 2026-12-01 por el título de cada
página; la del IMSS responde 503 a los programas (bloquea clientes que no son
navegador), pero es la raíz de las descargas que usa Mapo.

Las ligas de REPDA, acuíferos y RETC (2026-12-04) son las de `scripts/crudos-ambientales.tsv`,
de donde se bajaron los archivos que usa Mapo. Siguen sin liga la RENAMECA (son dos archivos)
y lo que se bajó a mano de páginas de INEGI y del SINA que no dan ligas fijas: climas,
fenómenos geológicos, extremos, normales del SINA. Ponerlas cuando haya una página estable.

## Límites

- **El enlace de `/mapa` abre sin cuenta** (`mapa-sin-cuenta.md`), con tope de
  consultas por IP. Los de las demás vistas piden iniciar sesión; quien abre uno
  sin cuenta pasa por el inicio de sesión y vuelve a la vista.
- **Reconstruye la vista, no los datos de ese día.** Si una tabla se recarga, el
  enlace muestra la versión nueva; la cita dice qué versión se consultó.
- **Sin página `/metodo/<indicador>`.** El método va en la cinta y en
  `docs/`; hacerla si alguien necesita enlazar el método largo.
