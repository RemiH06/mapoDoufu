# `/datos`: qué datos hay en cada lugar

Una página para saber, antes de consultar nada, qué fuentes tiene Mapo cargadas en un
estado o un municipio y qué parte cubren. Sale del catálogo de `mapo_core/inventario.py`
y de la tabla `datos_cobertura`.

## Qué se ve

- **Plano:** los 32 estados o, al elegir uno, sus municipios. Se pinta por **una fuente
  elegida** ("¿dónde hay predial?"), nunca por cuántas fuentes hay en cada lugar: un conteo
  de fuentes sería un puntaje único y mezclaría cosas que no se comparan.
- **Ficha del lugar:** todas las fuentes del catálogo, agrupadas por tema, cada una con lo
  que tiene ahí o lo que le falta. Tocar el nombre de una fuente la pinta en el plano.
- **Dónde se usa:** cada fuente con dato en el lugar dice qué vistas la leen ("Se usa en
  Perfil · Mapa: vivienda"), con enlace que abre la vista ya en ese estado o municipio
  (`zona=ent:14` o `zona=mun:14039`; en el país, sin zona). Logística y el buscador abren sin
  zona: logística arma su propia zona de reparto y el buscador pide una pregunta. La lista
  vive en `mapo/lib/mapo_web/live/inventario_live/usos.ex`, sacada de qué módulos de
  `mapo_core` leen la tabla de cada fuente; la metrópoli, el código postal y el CNGMD de
  gobierno no tienen vista (sirven para elegir zona o solo se citan).
- **Debajo del municipio no hay otro plano:** la ficha dice qué parte de sus AGEB urbanas o
  manzanas tiene dato cada fuente.
- **Navegación:** México › estado › municipio, con un clic en el plano o en las migas. La
  URL guarda la fuente y el lugar: `/datos?fuente=denue&lugar=14039` (`lugar` de dos cifras
  es un estado; de cinco, un municipio; sin él, el país).

## Tres formas de leer el catálogo (sesión 48)

La hoja tiene tres pestañas; el plano es el mismo en las tres. La URL guarda cuál
(`ver=fuentes` o `ver=capas`; "El lugar" es la de omisión y no se escribe) y el tema
elegido (`tema=Agua`); un valor fuera de catálogo se ignora.

- **El lugar:** un papel plegable por tema, con su tinta e ícono, y cada fuente plegada en
  un renglón con lo que tiene aquí. Al abrirla: quién la publica y cuándo se cargó, los
  botones "Pintar el plano" y "Abrir en" cada vista que la lee (solo si tiene dato aquí), y
  las capas de `/mapa` que la leen.
- **Tabla de fuentes:** las 60 en una tabla (fuente, tema, nivel, lo de aquí, capas), con
  cuántas no tienen capa en el mapa. Tocar el nombre pinta el plano; "Abrir en el mapa"
  despliega, capa por capa, los mapas que la dibujan (ver abajo).
- **Tabla de capas:** las 37 capas que hoy se pueden poner en `/mapa`, en cuatro grupos (los
  12 acetatos, los 8 peligros y los 6 eventos de Riesgos, los 11 servicios), cada una con su
  ícono y las fuentes que lee. Una fuente sin dato aquí sale en gris; solo en parte, con
  borde punteado. Es el mismo catálogo de "Añadir capa" en la charola de `/mapa`.
- **Abrir en el mapa (sesión 49):** en cada capa y en cada fuente con capa. Si solo `/mapa`
  la dibuja, es un enlace directo; si no, un menú (`<details>`, sin JS) con los mapas que la
  leen, ya en el lugar: los peligros y eventos, `/mapa` y `/riesgos?peligro=` (ese peligro
  solo en el plano); los servicios, `/mapa` y `/accesibilidad?servicio=`; los acetatos
  Riesgos y Servicios, también `/riesgos` y `/accesibilidad`. Desde la sesión 49 esos dos
  redirigen a `/mapa` con la tabla del acetato abierta. En la tabla de fuentes el menú
  va por capa. Abre el mapa con esa capa; no la suma a la lámina que se tenía (en `/mapa`,
  eso lo hace "Añadir capa"). /perfil y /logística leen fuentes pero no dibujan capas: no entran.
  Los mapas de cada capa salen de `MapoWeb.Catalogo.mapas/2` (campo `otras`).
- **Filtro por tema:** un botón por tema (con su ícono) arriba de las tres; en celular van en
  una tira que se desliza de lado. En la tabla de capas deja las que leen alguna fuente del
  tema.

En celular las tablas se vuelven tarjetas, con el nombre de cada columna encima del dato.

## Colores e íconos

No hay un color por fuente: 60 tintas no se distinguen. Cada **tema** lleva la tinta de un
enfoque (`--f-*`, la misma de los acetatos, con sus variantes de daltonismo y alto
contraste); son 13 temas y 7 tintas, así que algunos la comparten y los distingue el ícono,
que va siempre junto al nombre. El texto nunca va sobre la tinta pura (el naranja de
movilidad en claro da 3.4:1, suficiente para un ícono pero no para letra): va sobre la tinta
mezclada con el papel.

| Tema | Tinta | Ícono |
|---|---|---|
| Población y territorio | demografía | peatón (Temaki) |
| Vivienda, Gobierno y finanzas | urbanismo | casa, palacio municipal (Maki) |
| Economía y empleo, Suelo, campo y naturaleza | comercio | tienda (Maki), planta (Temaki) |
| Calle a pie, Movilidad | movilidad | zapato, autobús (Maki) |
| Clima y aire | consumo | manga de viento (Temaki) |
| Agua, Riesgos | laboral | ondas (propio), peligro (Maki) |
| Salud, Educación, Seguridad | seguridad | médico, escuela, policía (Maki) |

Los peligros y servicios conservan sus íconos de `/riesgos` y `/accesibilidad`; los
acetatos tomaron el de su tema o uno propio (auto para el alcance, bandera para la meta,
maletín para tus datos, cuadro para los municipios). Todos son CC0 y viven en
`MapoWeb.Iconos`. El catálogo de capas y la tinta de cada tema están en
`MapoWeb.Catalogo` (`mapo/lib/mapo_web/catalogo.ex`).

## Qué dice cada renglón

| Nivel de la fuente | En un municipio | En un estado | En el país |
|---|---|---|---|
| AGEB o manzana | "431 de 434 AGEB urbanas (99 %)" | lo mismo, sumado en el estado | en cuántos estados hay |
| Municipio | "Hay" | "120 de 125 municipios" | en cuántos estados hay |
| Registros sueltos (negocios, escuelas, estaciones...) | cuántos hay ahí | cuántos hay en el estado | en cuántos estados hay |
| Estado (ENOE, ENIGH, ENVI...) | "Del estado entero" | "Hay, del estado entero" | en cuántos estados hay |
| Nacional (uso de suelo, ANP, ciclones...) | "Capa de todo el país" | igual | igual |

Lo que falta se dice y no se quita de la lista:

- **"No cargada en este estado":** la fuente no tiene nada en el estado.
- **"Sin dato aquí; sí hay en el estado":** la fuente está cargada en el estado, pero este
  municipio no tiene AGEB, registros o filas en ella (un municipio rural sin AGEB urbanas,
  uno sin estaciones de calidad del aire).

Cada renglón lleva quién publica la fuente y la fecha de la última carga en ese lugar.

En el plano: con marco (AGEB, manzanas o los municipios de un estado visto desde el país)
la tinta va por la parte cubierta (menos de la mitad, la mitad o más, 90 % o más, todo);
sin marco, solo hay o no hay. Sin dato, borde punteado.

## Cómo se calcula

`inventario.CATALOGO` tiene una entrada por fuente: clave, nombre, tema, quién la publica,
nivel y un SELECT de cuatro columnas (`cve_ent`, `cve_mun`, unidad, fecha de carga) al nivel
más fino. `recalcular` arma con él, por SQL:

1. Una fila por municipio: si hay dato (nivel municipio), cuántas AGEB o manzanas del marco
   tienen dato y cuántas hay (`agebs`, `manzanas`), o cuántos registros distintos.
2. Una fila por estado (`cve_mun = ''`): municipios con dato de los del estado, unidades
   sumadas contra todas las del estado, o registros del estado (cuentan también los que
   no traen municipio válido).
3. Una fila para el país (`cve_ent = ''`) en las fuentes nacionales.

Las claves se cruzan contra `municipios`: los `'000'`, `'999'` y nulos de algunas fuentes no
cuentan como municipio. Una clave de AGEB que no está en el marco no suma. Casos aparte:

- **Escuelas (SEP):** la SEP da el municipio por nombre; se empata sin acentos dentro del
  estado. Cruzar los 366 mil puntos contra los polígonos tardaba más de diez minutos. En la
  base de pruebas empataron 365,887 de 366,205; las demás cuentan solo en el estado.
- **Calidad del aire (SINAICA):** el `municipioId` que da SINAICA no es la clave de INEGI
  (en producción no empataba ninguno); el municipio sale de dónde cae la estación.
- **Códigos postales:** la tabla solo trae el estado. En un municipio se muestran como dato
  del estado ("1,295 códigos postales en el estado") y el plano de un estado los pinta
  parejo; antes de esto salían "sin dato aquí" en todo municipio.
- **Predial:** sale de `predial_tablas.csv`, no de una tabla; una tarifa de ley estatal
  cuenta para todos los municipios del estado.
- **Accesibilidad:** cuenta las AGEB con minutos a algún servicio.
- **Registros con punto y sin claves** (RETC, RENAMECA, piezometría, extremos de INEGI):
  el municipio sale de dónde cae el punto; son pocos miles.

**Cuándo:** al terminar cada comando de carga del CLI (todos menos `status`, `cobertura` e
`inventario`) se recalcula todo; tras cada recarga de la revisión diaria, solo lo suyo
(DENUE, GTFS y rutas, combustible, SHF, SNIIV). A mano:
`python -m mapo_core.cli inventario`. Todo el catálogo tardó 92 s en la base de pruebas.
Cada fuente se rehace en su transacción: quien consulta a media cuenta ve lo anterior.

Fuera del catálogo: el valor catastral (vive en archivos del dataset de vivienda, no en la
base; solo la ZMG) y los datos propios de los equipos.

## Rutas de `mapo_core`

- `GET /inventario/catalogo`: temas y fuentes.
- `GET /inventario/cobertura?fuente=&cve_ent=`: lo que pinta el plano, por estado o por
  municipio de un estado.
- `GET /inventario/lugar?cve_ent=&cve_mun=`: la ficha; 404 si el lugar no está en el marco.
- `GET /inventario/zona?cvegeos=14039,14120`: de cada fuente, en cuántos de esos municipios
  hay dato (hasta 2,500), con el nombre de cada fuente. Una fuente nacional cuenta todos; una
  de estado (o de registros que solo traen el estado), los municipios de los estados con dato.

## En `/mapa`

Al elegir zona, `/mapa` pide `/inventario/zona` con sus municipios (`MapoWeb.MapaLive.Cobertura`)
y cada acetato lo dice antes de ponerlo. Las fuentes de cada acetato son las de su uso en
`Usos` (el censo por AGEB para la coropleta, los de riesgos para Riesgos, y así).

- **En "Añadir capa" y en la charola:** «sin dato aquí» (y el renglón o la pestaña apagados)
  si ninguna de sus fuentes tiene nada en la zona; «en parte» si ninguna cubre todos sus
  municipios. Un peligro o un servicio se mide con las fuentes de esa capa en
  `MapoWeb.Catalogo` (`Cobertura.estado_de_fuentes/2`).
- **En la cinta:** las fuentes del acetato que no tienen nada en la zona y las que están solo
  en algunos municipios («en 7 de 125 municipios»), con enlace a `/datos` en el lugar (el
  municipio si la zona es uno; si no, su primer estado).

La isócrona, la meta y los datos del equipo no llevan aviso: no salen de una fuente por lugar.
Si mapo_core no contesta, no se dice nada; el aviso ayuda, no detiene. Lo que dice es lo que
cuenta `datos_cobertura`: se pone al día con `cli inventario` tras cada carga.

## Agregar una fuente

Una entrada en `CATALOGO` con su SELECT y, si es nueva su tabla, nada más: el siguiente
comando de carga la cuenta. Y su renglón en `Usos` (`usos.ex`), aunque sea vacío: sin él sale
sin enlaces. `test_catalogo_coherente` pide tema y nivel válidos y `unidad`
solo en las de registros. Un tema nuevo necesita su tinta e ícono en `MapoWeb.Catalogo`
(sin ellos sale neutro), y una capa nueva de `/mapa`, su renglón ahí mismo.
