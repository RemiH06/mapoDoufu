# Sesión 32: pendientes técnicos (diciembre de 2026)

La lista de pendientes técnicos acordada el 2026-12-01, cerrada por partes. Cada parte
dice qué se hizo, por qué así y cómo se validó. Lo que sigue abierto está en `steps.md`.

## Cita en `/perfil` y `/buscador`; la plantilla del buscador en la URL

- **`/perfil`:** "Cómo citar" al pie de cada uno de los ocho documentos, junto a las
  notas del equipo (`MapoWeb.PerfilLive.Pie`). Cita solo lo que el documento muestra para
  esa zona y con el periodo que trae el perfil (`MapoWeb.PerfilLive.Citas`); el enlace va
  al documento (`#doc-demografia`). Ocho fuentes nuevas en el catálogo de `cita.ex`:
  CONEVAL, ENIGH, ENOE, SESNSP, IMSS, EFIPEM, CNGMD y Censos Económicos. Sus ligas se
  comprobaron por el título de cada página; el año de publicación va "s. f." porque no
  se comprobó.
- **`/buscador`:** al resolver, la URL se reescribe con la zona y la plantilla resuelta
  (`que`, `rubro` o `sector`, `minutos`, `edad`, `publicos`, `punto`;
  `MapoWeb.BuscadorLive.Url`). Antes, lo editado a mano en la plantilla se perdía al
  compartir el enlace. Lo del enlace manda sobre lo que entienda el analizador; todo pasa
  por el catálogo o por un rango, y la ruta que escribe la pantalla no se vuelve a
  resolver (se compara sin importar el orden de los parámetros). La respuesta se cita con
  ese enlace.
- **Tamaño:** el aviso de tamaño no dejaba crecer `buscador_live/index.ex`,
  `perfil_live/index.ex` ni sus pruebas. Salieron a módulos propios el pie de los
  documentos del perfil (cita y notas) y la edición de la plantilla del buscador
  (`MapoWeb.BuscadorLive.Plantilla`); `perfil_live/index.ex` bajó del umbral y el tope
  del buscador bajó a 973 líneas. Las pruebas nuevas van en `url_test.exs` y
  `citas_test.exs`.

**Validación:** `mix precommit` con 615 pruebas. En el navegador, con los datos de
pruebas: la cédula de Guadalajara cita el censo y CONEVAL; "¿Cuántas farmacias hay en
Guadalajara?" deja la URL con `zona=mun:14039&que=cuantos&rubro=farmacia` y cita DENUE y
el IMSS (diciembre de 2024).

## Lasso empata, no gana

`../producto/precio-estimado.md` decía que Lasso "sigue primero". Con 20 particiones por
bloques empata con Ridge y el bosque (diferencias de 0.002 contra 0.045 de variación entre
particiones); quedó escrito ahí, con por qué igual conviene Lasso.

## Invitaciones: volver a ellas al entrar

Quien abría una invitación sin cuenta tenía que entrar o registrarse y luego buscar el
enlace otra vez. Ahora "Entrar" y "Crear cuenta" pasan por
`/invitaciones/:token/entrar`, que guarda la invitación en `:user_return_to` (lo que ya
leía `UserAuth.log_in_user/3`) y el correo en el flash; el alta y el inicio de sesión
salen con ese correo. No va en la URL para no dejarlo en el historial ni en los
registros. Pruebas: `invitacion_controller_test.exs` (entrar con contraseña regresa a la
invitación, el alta sale con el correo, una invitación aceptada o inexistente no guarda
nada). Detalle en `../producto/configuracion.md`, "Equipos".

## Roles en un equipo y pantalla de reportes

- **Roles:** `Teams.cambiar_rol/4` y un selector en cada fila de `/teams/:id` para quien es
  titular. Solo un titular cambia roles; el único titular no tiene selector y el equipo
  nunca se queda sin titular. Los titulares se leen con `FOR UPDATE` dentro de la
  transacción: dos titulares que se bajan a la vez no lo dejan sin ninguno. Quien cambia
  de rol se reconecta, como al quitarlo. Para que `teams.ex` no pasara del aviso de tamaño
  se quitaron los ejemplos de boilerplate del generador en las funciones de membresía.
- **Reportes:** `/reportes` para las cuentas confirmadas cuyo correo está en
  `MAPO_ADMINS` (nueva, en `.env.example`, `docker-compose.prod.yml` y
  `../despliegue.md`); para las demás da 404 y el menú de cuenta no la ofrece. Lista,
  filtra por estado (nuevo, en revisión, corregido, descartado) y lo cambia; quien
  reportó ve el estado en "Datos y cuenta".

**Validación:** pruebas de contexto y de pantalla (`teams_test.exs`, `show_test.exs`,
`reportes_live_test.exs`). En el navegador de pruebas, con la cuenta de capturas en
`MAPO_ADMINS` y dos reportes de la cuenta compañera: la lista, el filtro marcado en claro
y oscuro y en celular, y el selector de rol solo en la fila de la compañera.

## La memoria del buscador sigue a DENUE sola

Zonas candidatas y patrones guardan en la memoria del servidor lo ya calculado. Una carga
de DENUE con el CLI corre en otro proceso y no la veía: había que reiniciar `mapo_core`
(la revisión diaria sí avisaba, con `_olvidar_resultados`). Ahora la llave lleva la
versión de DENUE del estado (`consultas.version_denue`, `max(actualizado)`), así que
cualquier recarga, también restaurar un respaldo, deja lo guardado sin usar; el aviso de
la revisión diaria se quitó por sobrar. El índice `idx_denue_cve_ent` pasó a
`(cve_ent, actualizado)`: la versión cuesta 0.1 ms en vez de 170 (medido en la base de
pruebas, copia de producción) y también sirve al borrado de lo viejo al recargar. El
esquema lo aplica el CLI o la revisión diaria; en producción se aplicó al desplegar.
Prueba: `test_recargar_denue_por_fuera_no_deja_minutos_viejos`.

## Cruce: tasa por 1,000 y cuatro columnas del censo

El cruce de datos propios ya ofrece agua entubada dentro de la vivienda, drenaje,
población con discapacidad y sin afiliación a servicios de salud (`EXTRA_CRUCE` en
`consultas.py`, del renglón completo de INEGI; lo reservado con `*` queda vacío). Con
`pobtot` pedido, cada conteo (renglones y negocios de DENUE) trae su tasa por 1,000
habitantes, con tres cifras significativas: con dos decimales, 2 renglones entre la
población de Guadalajara salían 0.0. Validado contra la base de pruebas: Guadalajara da
1,385,629 personas, 73,785 con discapacidad, 408,824 sin afiliación, 396,574 viviendas
con agua dentro y 70.4 negocios por 1,000 habitantes.

## Más apodos de municipios

18 apodos nuevos en `municipios_alias.csv`: cinco de Jalisco (Atotonilco, Encarnación,
Jalos, Ojuelos, San Juan) y los primeros de otros estados (Neza, Tlalne, Tlalnepantla,
Ecatepec, Naucalpan, Izcalli, GAM, San Pedro, Escobedo, San Nicolás, San Miguel,
Dolores). Cada clave se comprobó contra `municipios` de la base de pruebas; Tijuana y
Juárez (Chihuahua) quedaron fuera: el marco de municipios tiene diez estados (09, 11,
13, 14, 15, 19, 21, 26, 29 y 31) y Baja California y Chihuahua no están, así que su
clave no se pudo comprobar ni el buscador las usaría. Prueba: los apodos de otro estado no se cuelan y el nombre completo
gana al apodo.

## Compartir la vista de `/mapa` en una sesión

"Compartir mi vista" en la cinta "Tus marcas" manda por el PubSub de la sesión la ruta de
lo que se ve (la misma del enlace permanente, armada por el servidor). A los demás no se
les cambia el mapa: les sale un aviso para abrirla, en `/mapa` y en `/sesiones/:id`
(`MapoWeb.Marcas.vista_ofrecida/1`). Se descartó aplicar la vista sola en todos: dos
personas moviendo acetatos a la vez se pelearían el mapa. Detalle en
`../producto/marcas.md`.

**Validación:** `compartir_test.exs` (llega a las dos vistas de la otra persona, no a la
propia, "Ahora no" lo quita, solo miembros y solo rutas de `/mapa`). En el navegador, con
dos cuentas del mismo equipo: la compañera vio el aviso en `/mapa` y en la sesión y al
abrirlo quedó en `/mapa?zona=mun:14039&municipios=1&sesion=2`, la misma vista. El aviso
tapaba las pestañas de los acetatos y se subió.

**Incidente:** al correr las pruebas, la VM de WSL de Pixilate se trabó (12 GB tomados y
2 GB libres en Windows) y producción dio 530 un rato. Se recuperó con `wsl --shutdown` y la
tarea `bakery-wsl-debian`; los contenedores volvieron solos. Desde entonces las pruebas de
`mapo` corren con `--max-cases 4` (`docs/desarrollo.md`).

## Movilidad de la Intercensal y catastro, predial y protección civil del CNGMD

**Movilidad.** El zip 105 de la Intercensal que ya daba la vivienda trae, por municipio,
cuánto tarda y en qué llega la gente al trabajo y a la escuela. `cli eic2025` ahora llena
dos tablas en la misma transacción (`eic2025.BLOQUES`): `fuente_eic2025_vivienda` y
`fuente_eic2025_movilidad`, con sus cinco estimadores. En `/perfil`, la hoja de ruta
suma una tabla por municipio: más de una hora, camión y auto. Se probó con cuatro
columnas (también a pie) y no cabía en el ancho del papel en escritorio (136 y luego
8 px de desplazamiento lateral); se quedó en tres.

**CNGMD.** De los 130 zips del censo de gobiernos municipales se bajaron los 21 de
catastro y predial y de protección civil, y se cargan once cifras
(`fuente_cngmd_gobierno`, `cli cngmd <carpeta>`) que salen en la cuenta pública del
perfil: predios en el padrón, predios actualizados, predial esperado y cobrado, quién lo
cobra, valor catastral contra el comercial, personal y eventos de protección civil. Una
fila por municipio y variable, con la cifra o la respuesta ("no se sabe", "sin elementos
para responder"), nunca cero. Con varios municipios se suma lo sumable y se dice de
cuántos.

**Bugs reales de los datos:**

- `NS` en el predial (155 municipios), que el readme de INEGI no lista: la primera carga
  se detuvo en "cifra ilegible". Se toma como "no se sabe".
- El predial esperado tiene errores de miles de millones (Santiago, N.L.: 28,939 millones
  contra 186 cobrados). Sumado, el esperado nacional daba 92.8 mil millones contra 48.7
  cobrados. No se suma, y para un municipio se avisa si sus tres cifras no cuadran
  (156 municipios).
- "Suma de los 3 municipios" salía sobre tablas que son un renglón por municipio (la
  nueva de movilidad y la de propias y rentadas, que ya lo tenía): ahora dicen "Cada
  municipio por separado" (`nivel de="por_municipio"`).

**Validación:** contra los tabulados de INEGI. Predios en el padrón idénticos
(41,824,573); personal de protección civil 27,579 contra 27,484, y los 95 de diferencia
son tres municipios que el tabulado deja en `ND` o en blanco. Movilidad nacional idéntica
al decimal (cuadros 11 y 13). Pruebas: `test_eic2025.py` (bloques) y
`test_cngmd_gobierno.py` (cifra, estatus, catálogo, zip faltante, cifra ilegible,
predial que no cuadra); `mix precommit` con 627 pruebas. En el navegador
(`scripts/capturas/perfil32.js`): Guadalajara, tres municipios de la ZMG y Nicolás
Romero, en escritorio, celular y acostado, claro y oscuro, sin desplazamiento lateral.

## Calidad del aire de SINAICA

SINAICA no tiene descarga masiva: su sitio pide una estación, un parámetro y hasta dos
años a la vez, y regresa los datos dentro de una página. `scripts/sinaica/bajar.py`
hace esas consultas (las mismas que el paquete de R `rsinaica`), una por segundo y
reanudable, y deja en los crudos el catálogo nacional y las horas de un estado. Corre en
Pixilate como trabajo de Bakery (`job.ps1 start sinaica`): lanzado con `nohup` desde una
sesión de SSH murió al cerrarse la sesión de WSL. `cli ambiental --fuente sinaica` guarda
las estaciones con su punto y, por día, horas con valor, promedio, mínimo, máximo y
cuántas horas fueron cero o negativas, cada fila con su unidad
(`../fuentes/sinaica.md`). Datos crudos: los validados de INECC llegan con años de
atraso. Sin pantalla todavía.

**Bugs reales:**

- La primera carga se detuvo por llave repetida: cada bloque de dos años trae también el
  primer día del siguiente. Se juntan los bloques y se quitan las horas repetidas.
- Los crudos traen horas imposibles (ozono de 2.16e35 ppm, PM2.5 de 985 por saturación,
  negativos) con las mismas banderas que las buenas: un promedio de ozono de 2024 salió
  de 10^31 ppm. Ahora cada parámetro tiene un rango físico (`sinaica.RANGOS`); lo de
  fuera no entra al promedio y se cuenta en `horas_fuera`.

**Validación de SINAICA:** el día de más PM10 de 2024 es Las Pintas, 2024-01-19, el mismo que da
la numeralia IMECA de Jalisco como máximo del año (`../fuentes/sinaica.md`). Pruebas:
`test_sinaica.py` (hora vacía, negativa e imposible fuera del promedio, 985 como
saturación, día sin horas válidas sin promedio, día encimado entre bloques, parcial solo
si falta el completo, estación fuera de México sin punto, carpeta sin catálogo).

## Clima de ERA5

Con la cuenta de Copernicus, `scripts/era5/bajar.py` baja ERA5-Land mensual 1995-2024 y
ERA5 por hora del día 2015-2024, recortados a México, un archivo por variable y año (el
horario completo del país serían decenas de GB). `cli ambiental --fuente era5` promedia
las celdas de cada estado y de cada municipio cargado (`../fuentes/era5.md`).

**Bug evitado:** ERA5-Land mensual da la lluvia como promedio diario en metros, no como
total del mes; sin multiplicar por los días, la lluvia anual habría salido 30 veces menor.

**Validación:** contra la normal 1991-2020 del SINA por estado, mediana de 1.14, con
sesgo de más en las sierras del centro (hasta 1.55) y de menos en la península (0.66):
sirve para patrones, no para milímetros. Temperatura de Jalisco 19.9 °C; viento de abril
en Guadalajara del oeste por la tarde, como el régimen ya documentado. Pruebas:
`test_era5.py` (lluvia por días del mes con bisiesto, kelvin, promedio sin mar).

**Incidente:** con las descargas de ERA5 y de SINAICA nacional corriendo, la VM de WSL de
Pixilate se volvió a trabar y producción dio 530 hasta que Remi corrió `wsl --shutdown`
y `bakery-wsl-debian`. La VM ya usa 12 de 15 GB con lo que vive ahí; las descargas largas
van una a la vez.

## Ciclones de HURDAT2

`cli ambiental --fuente ciclones` carga la base oficial de trayectorias del Centro
Nacional de Huracanes de NOAA, Atlántico y Pacífico nororiental: un punto cada 6 horas
con viento, presión, estado y toque en tierra, y la categoría Saffir-Simpson calculada
del viento solo para huracanes (`../fuentes/ciclones.md`). Sustituye al módulo de
ciclones del SINA, que es una lista sin trayectoria.

**Validación:** 87,584 puntos de 3,250 ciclones; Patricia 2015 (185 nudos, 872 mb, toque
en Jalisco como categoría 4), Roslyn 2022 y Gilberto 1988 como en el registro histórico.
Los toques en tierra caen sobre la costa y a veces fuera del polígono del estado: se
busca por distancia. Pruebas: `test_ciclones.py`.

## Agua y basura del CNGMD

Con los 130 zips del CNGMD 2025 ya bajados, el cargador de gobierno suma cifras de agua
potable, drenaje y residuos: cobertura de agua y de recolección, tomas con medidor y de
cuota fija, plantas de tratamiento en operación y su caudal, descargas sin tratar,
toneladas de basura al día y sitios de disposición final. Las tablas con una fila por
planta, punto o tipo de toma se suman o cuentan por municipio (`cngmd.AGREGADOS`); un
municipio que no aparece no queda en cero. En el perfil, anexo "Agua y basura" de la
cuenta pública.

**Validación:** plantas en operación (2,353) y descargas sin tratar (6,079) idénticas a los
tabulados de INEGI. Pruebas: `test_cngmd_gobierno.py` (suma con estatus sin cifra, conteo
con filtro). Capturas `perfil32d` en escritorio y celular, sin desplazamiento lateral.

## Enfermedades de origen hídrico

El módulo "Salud" del SINA no responde; lo mismo, y por grupo de edad, está en el Anuario
de Morbilidad de la DGE, que sí deja bajar con un programa: 212 PDF de 14 enfermedades,
2010-2025. `scripts/morbilidad/pdfs_a_csv.py` los pasa a CSV y `cli ambiental --fuente
morbilidad` los carga (`../fuentes/morbilidad.md`).

**Bugs reales de los PDF**, encontrados uno tras otro hasta leer los 212: miles con coma,
miles con espacio en 2012, números partidos por el PDF (se cambió el texto plano por
palabras con posición), tasas con un decimal, "S.N." en Quintana Roo, y dos tablas en los
PDF de 2010 de cólera y meningoencefalitis (confirmados contra probables: se queda la de
probables, la de todos los años).

**Validación:** 83,952 renglones exactos (212 × 33 × 12). Infecciones intestinales
nacionales de 4,542 por 100 mil (2010) a 2,020 (2020) y 2,994 (2025). Pruebas:
`test_morbilidad.py`.

## Escuelas del campo en `/accesibilidad`

Las escuelas salían de DENUE, que casi no registra las del campo (Mezquitic: 5 de 218), y
por eso solo se calculaban desde los AGEB urbanos. Ahora salen del Catálogo de Centros
de Trabajo de la SEP (`../fuentes/sep.md`), que coincide con "Principales cifras" contando
por turno (Mezquitic 218 de 218, Arandas 171 de 171, Guadalajara 857 de 873), y se
calculan desde todos los lugares, también las localidades sin AGEB. Las claves en el mismo
punto (turnos y niveles de un edificio) son un destino.

**Antes y después en producción** (a pie, Jalisco):

| | Antes | Después |
|---|---|---|
| Lugares de origen | 4,891 (solo AGEB) | 14,948 |
| Primarias destino | 2,536 (DENUE) | 3,842 |
| Mezquitic, primaria | 337 niños calculados, 3,572 sin calcular | 3,909; 3,190 a 30 min o menos |
| Mezquitic, secundaria | 137 calculados, 1,383 sin calcular | 1,520; 959 a 30 min o menos |
| Bolaños, secundaria | 53 calculados, ninguna escuela en el municipio | 433; 320 a 30 min o menos |

Se descartan unas 14 primarias y 6 preescolares con la coordenada fuera de Jalisco, casi
todas junto al límite con Nayarit. Cuatro servicios y dos modos tardaron 80 s con
`osrm_pie` arriba solo para el cálculo.

Pruebas: `test_sep_escuelas.py`; `test_accesibilidad.py` y `test_metas.py` ajustadas (la
ranchería del escenario ya se calcula). Sin cambio de pantalla: `/accesibilidad` ya
trataba igual a los servicios calculados desde todos los lugares.

## Declaratorias de emergencia y de desastre

`cli ambiental --fuente declaratorias` carga los dos CSV de Protección Civil (bajados a mano
de datos.gob.mx) y separa los municipios de cada declaratoria, que vienen por nombre en una
celda, empatándolos contra el catálogo nacional del CNGMD (`../fuentes/declaratorias.md`).

**Bugs reales:** la emergencia 183 trae un municipio en la columna del año; el catálogo
tiene dos San Pedro Mixtepec y dos San Juan Mixtepec (uno pisaba al otro); municipios
renombrados (Solidaridad, hoy Playa del Carmen); errores de captura ("Puerta Vallarta").
El empate pasó de 110 sin empatar a 22 (0.7 %) con empate parcial, aproximado (revisado
uno por uno) y una tabla corta de equivalencias comprobadas. Pruebas:
`test_declaratorias.py`.

**Corrección:** el CSV de desastres no trae los acentos rotos, como se anotó antes en
`steps.md`: era la consola de Windows al imprimirlo.

## Fenómenos geológicos de INEGI

`cli ambiental --fuente geologia` carga el Inventario Nacional de Fenómenos Geológicos
(tercera edición, subsidencia de 2023) y la tasa de erosión de playas: 217,065 registros de
sismos, movimientos en masa, volcanes, inundaciones, subsidencia y erosión
(`../fuentes/riesgo-geologico.md`). Los zips que se llaman "susceptibilidad" resultaron
inventarios de puntos y líneas, no polígonos de susceptibilidad.

**Hallazgos:** los sismos de 2014 en adelante vienen sin magnitud en la propia fuente
(también los de septiembre de 2017); la tasa de erosión es superficie (m² por año), no
retroceso. Validación con los sismos históricos (1932, 1985, 1995). Pruebas:
`test_riesgo_geologico.py`.

## Sismos de USGS

Para cubrir las magnitudes que el inventario de INEGI no trae de 2014 en adelante,
`scripts/sismos/bajar_usgs.py` baja el catálogo de USGS (API FDSN, dominio público) de
magnitud 2.5 o más en el recuadro de México desde 1900, un CSV por año, y `cli ambiental
--fuente sismos_usgs` los carga como capa `sismo_usgs` de la misma tabla. Cada carga
reemplaza solo sus capas. 54,975 sismos (861 voladuras y explosiones fuera); Tehuantepec y
Puebla 2017 y Michoacán 2022 con su magnitud (`../fuentes/riesgo-geologico.md`).

## Climas y fisiografía de INEGI

`cli ambiental --fuente inegi_tematico` carga las capas 1:1 000 000 de climas y
fisiografía (10,270 objetos; `../fuentes/inegi-tematico.md`). **Bugs reales:** en las
unidades climáticas la fórmula de Köppen está en `CLAVE` y el nombre en `TIPO_C` (al
revés de lo que sugieren los nombres de campo); las isoyetas traen su valor en `CLAVE`;
"P/E" y "S/It" no son provincias. Validación: las 15 provincias oficiales y Guadalajara
con clima (A)C(w1)(w) en el Eje Neovolcánico. Pruebas: `test_inegi_tematico.py`.

## Tablas del SINA

`cli ambiental --fuente sina` carga en formato largo las tablas que Remi bajó del SINA
(15,561 renglones; `../fuentes/sina.md`). **Bugs reales:** el SINA pone municipios del
Estado de México bajo "Ciudad de México" (se corrige y se anota); los homónimos de
Oaxaca no se distinguen. Validación: 757 cuencas, agua renovable nacional de 451,585
hm³/año, grado de presión del Valle de México de 128.7 %.

**Incidente menor:** tres contenedores `run` de consultas de prueba se quedaron vivos
horas, porque el script terminaba sin cerrar el pool de conexiones; se quitaron. Las
consultas sueltas ahora cierran el pool al final.

## RENAMECA año por año

Con el `.xlsb` de todos los monitoreos que bajó Remi, `scripts/renameca/xlsb_a_csv.py` lo
pasa a formato largo y `cli ambiental --fuente renameca_historico` carga 5,726,843
resultados de 7,906 sitios, 2012-2025 (`../fuentes/renameca.md`). Los resultados bajo el
límite de detección (2 millones) y sobre el máximo del método guardan el límite con su
signo, no como medición. Hallazgo: la red pasó de unos 4,600 sitios y 17 mil muestreos al
año (2013-2018) a entre mil y 2,300 sitios desde 2021. Pruebas: `test_renameca_historico.py`.

## SCIAN 2023 completo

INEGI arma su catálogo con JavaScript y solo publica la estructura en PDF.
`scripts/scian/estructura_a_csv.py` la pasa a `mapo_core/rubros/scian2023.csv`: 20
sectores, 94 subsectores, 305 ramas, 610 subramas y 1,086 clases, las cifras oficiales. 877
de las 963 clases de la tabla de rubros empatan exacto; las 86 que no son nombres del SCIAN
2018 y quedan pendientes de la tabla de equivalencias oficial, porque el empate por
parecido confunde público con privado y preescolar con primaria
(`../producto/buscador.md`).

## SINAICA de todo el país

La descarga de las 363 estaciones (trabajo de Bakery, relanzado tras el reinicio de WSL)
terminó: 92.8 millones de horas, 175 estaciones con datos, 4.7 millones de días cargados en
producción en 7 minutos. Las PM2.5 más altas de 2024 son las ciudades conocidas
(Guadalajara, Tijuana, Mexicali, Puebla, Durango). Hallazgos: los crudos fuera de rango van
del 3 % (Jalisco) al 59 % (Sonora) de las horas de PM2.5, y la Ciudad de México en SINAICA no
llega a sus picos de ozono de 2024 (para la CDMX, SIMAT) (`../fuentes/sinaica.md`).

## Lo que ha pasado cerca en /riesgos

Las fuentes geológicas, los ciclones y las declaratorias cargados el 2026-12-02 ya tienen
pantalla: un grupo propio en `/riesgos`, entre los peligros y el contexto, y las mismas capas
en el acetato "Riesgos" de `/mapa` (`../producto/vista-riesgos.md`). Cada fenómeno por
separado, sin índice:

- Sismos de INEGI y de USGS por catálogo, sin sumarlos (el mismo sismo está en los dos).
- Movimientos en masa y grietas o hundimientos cuentan gente cerca, como los peligros; las
  grietas se miden por sus vértices cada 50 m.
- Volcanes: los del alrededor y, siempre, el activo o durmiente más cercano.
- Ciclones: por tramo entre puntos de 6 h, no por punto, porque el toque en tierra cae en la
  costa. Puerto Vallarta a 100 km: 40 ciclones, Lidia (2023) categoría 4 a 10 km.
- Declaratorias por municipio, con liga al DOF y el empate de cada municipio; en la matriz,
  cuántas, sin color.

Decisiones de Remi: un selector "alrededor" de 25, 50, 100 o 200 km (50 no se escribe en la
URL); sismos, volcanes y ciclones fuera de la matriz (no hay gente "cerca" de un sismo a 80
km); las capas nuevas también en `/mapa`.

Para no pasar los topes de tamaño, lo común de `riesgos.py` se fue a `riesgos_base.py` y lo
nuevo vive en `riesgos_geologia.py` y `riesgos_eventos.py`; en mapo, `MapoWeb.Eventos`,
`RiesgosLive.Campos` y `assets/js/eventos.js`. `riesgos_live/index.ex` bajó de
708 a 636 líneas y su plantilla salió de las excepciones.

Validación: `mix precommit` (632 pruebas) y `pytest` (2,478) verdes; capturas de lista,
matriz, mapas, declaratorias y `/mapa` en escritorio, celular y acostado, claro y oscuro,
sin desplazamiento lateral. Tiempos en pruebas: Guadalajara 2.4 s, Puerto Vallarta a 100 km
2.8 s.

## Clima y ambiente en /perfil

Un noveno papel, la bitácora de campo, con los cinco apartados que aprobó Remi
(`../producto/perfil.md`): clima de referencia de INEGI; ERA5 por mes con el sesgo de la
lluvia contra el SINA; ERA5 por hora; aire de SINAICA; agua y salud, con la cloración del
SINA por municipio que pidió Remi. Llega aparte del perfil (`/perfil_zona/ambiente`).

- ERA5 por hora solo trae el viento: la temperatura por mes y hora que se había propuesto
  no está cargada, y el papel lo dice.
- La lluvia de ERA5-Land de 2023 sale en 0.36 de lo normal en la mediana de los estados, ya
  en el NetCDF de CDS (`../fuentes/era5.md`); queda por compararla con el SMN.
- SINAICA: un año cuenta como completo con datos hasta la segunda quincena de diciembre;
  con el corte por mes, el ozono de Atemajac tomaba 2026 como año completo.
- Las Águilas no tiene ningún día de PM2.5 con 18 horas: dice eso, no "fuera de rango".

Código: `ambiente.py`, `ambiente_era5.py` y `ambiente_agua.py` en mapo_core;
`PerfilDocumentos.Bitacora` y `BitacoraGraficas` (SVG hecho en el servidor) y
`PerfilLive.Ambiente` en mapo; `assets/css/ambiente.css`. Validación: `mix precommit` (639
pruebas) y `pytest` (2,495) verdes; capturas de Guadalajara, Puerto Vallarta y Cuauhtémoc
en escritorio, celular y acostado, claro y oscuro, sin desplazamiento lateral.

## Equivalencias SCIAN 2018-2023

Cada clase de DENUE tiene ya su código SCIAN 2023 (`rubros/clases_scian.csv`, detalle en
`../producto/buscador.md`): 920 por nombre, 30 por la tabla comparativa de INEGI
(`tablaxv.pdf`; la `tablaxvi.pdf` que se había anotado es SCIAN-CIIU), 10 a mano y 3 sin
código porque se repartieron. Las 167 clases 2023 que DENUE de Jalisco no tiene entraron a
`clases.csv` con el sector de sus vecinas por código, siete corregidas a mano.

Hallazgo: el `scian2023.csv` del 2026-12-02 tenía 58 nombres con el pie de página del PDF
pegado (girado al margen en 57 páginas y derecho en la última), y por eso "Campos de golf"
o "Servicios funerarios" no empataban. Ahora solo se lee el texto derecho y se corta el pie.
Pruebas: `test_rubros.py` revisa que cada clase tenga código existente o se diga que no.

## ERA5: la lluvia de 2023 y la temperatura por hora

La lluvia de ERA5-Land de 2023 salía en un tercio de lo normal en todo el país. No era el
año: es un problema conocido de ECMWF en el promedio mensual de las variables acumuladas
(septiembre de 2022 a febrero de 2024), que sigue en el archivo. El promedio por hora del
día a las 00 UTC da el mismo valor en los meses sanos y el correcto en esos; con él, 2023
queda en 0.79 de lo normal, igual que el SMN. `scripts/era5/bajar.py` pide así la lluvia y
se reemplazaron 2022 a 2024 en los crudos (`../fuentes/era5.md`).

La temperatura por hora sí estaba bajada: la primera carga corrió antes de que terminara la
descarga. Recargada, va en el papel "Clima y ambiente" junto al viento.

## Clima y ambiente con un estado entero

De 17 a 6 s en Jalisco: lo que cae entero dentro de la zona solo se mide, una zona de más de
1,000 km² se simplifica a unos 200 m antes de cortar (mismos porcentajes a dos decimales,
porque los mapas de INEGI son a 1:1 000 000) y la distancia a las estaciones se mide contra
los pedazos de la zona. Las zonas chicas no cambian (`../producto/perfil.md`, "Tiempos").

## Normales 1902-2011 y extremos climáticos de INEGI

Los dos crudos de clima que faltaban (`../fuentes/inegi-climas.md`). Los climas 1902-2011
son GeoTIFF nacionales a 250 m: como Mapo no sirve rásteres públicos, se guardan sus
resúmenes por estado y municipio (15 variables). Los extremos son 1,494 estaciones con
siete índices anuales y su tendencia. Los dos van en el clima de referencia del papel
"Clima y ambiente". Hallazgos: el `P_VAL` de INEGI no es un valor p sino el estadístico de
la prueba; y la significancia sale en índices casi nulos o saturados, así que en pantalla
esos no llevan tendencia.

## Censos Económicos en el buscador

En `cuantos` y `donde_poner`, debajo del empleo del IMSS, el sector SCIAN entero del rubro
en los Censos Económicos (`../producto/buscador.md`). El sector sale de las equivalencias
SCIAN recién hechas. Farmacias en Guadalajara: comercio al por menor, 37,264 unidades,
23.1 % del personal ocupado del municipio. Para no pasar los topes de tamaño, el contexto
del rubro (IMSS y Censos Económicos) se fue a `buscador_contexto.py` y la plantilla de la
respuesta lo llama con un solo componente.

La "EFIPEM en la comparación de ciudades" no se hizo: esa comparación es la entrega del
ITESO, cerrada por Remi el 2026-11-24.

## Casetas de Guadalajara-Colima

Tres plazas del Fideicomiso 358 se pusieron en sus casetas de OSM por lugar, medido sobre
la ruta de OSRM y con el tramo de cada plaza en el PDF de CAPUFE (`../fuentes/casetas.md`).
Dos grupos con duda se quedan sin tarifa. Ligas de "Cómo citar": REPDA, RETC y acuíferos ya
llevan la de su descarga (`../producto/citar.md`).

## Zonas candidatas de un estado entero

Medido en pruebas el 2026-12-04: Jalisco entero (4,932 AGEB, farmacias) en 6.9 s y menos de
100 MB, contra 5 s de la zona metropolitana. El tope sube de 2,000 a 5,000 AGEB
(`../producto/buscador.md`). Las siete claves del IMSS sin comprobar siguen así: la API de
Data México no respondió y no hay otra cifra publicada por municipio.

## CI y contexto de demanda del transporte

- **CI en GitHub Actions** (`.github/workflows/ci.yml`, `../desarrollo.md`): mapo y
  mapo_core, cada uno con su PostGIS, verdes desde el segundo intento. Destapó dos
  dependencias escondidas entre las dos apps, que en dev comparten base: mapo_core usaba
  `unaccent` que solo creaba una migración de mapo, y mapo usaba `geometry` que solo creaba
  mapo_core. Ahora cada una crea lo que usa (`esquema/01_geo.sql` y la migración
  `crear_postgis`). Sin despliegue automático: eso lo decide Remi.
- **Contexto de demanda** en la cinta de transporte (`../producto/transporte.md`).

## Marginación urbana de CONAPO y un error del papel de clima

- La marginación urbana 2020 de CONAPO por AGEB va en la cédula de `/perfil`, en su propio
  anexo junto al rezago social de CONEVAL (`../fuentes/marginacion-urbana.md`). El conteo
  por grado del rezago se volvió `perfil.por_grado`, que usan los dos; en mapo, el anexo
  es el componente `PerfilDocumentos.Grados`.
- **Error encontrado en las capturas:** desde el papel "Clima y ambiente" (`a5f91ec`), en
  celular los papeles de `/perfil` salían aplastados a una columna de unos 40 px. La causa:
  `ambiente.css` le daba `grid-column: span 12` al papel también en celular, donde la
  rejilla es de una columna, y eso creaba once columnas implícitas. Las capturas de ese
  día solo miraban el papel nuevo. Lección: al agregar un papel, capturar también los de
  al lado.

## Despliegue continuo por la rama `verde`

Decidido por Remi el 2026-12-04: se trabaja en `master`, sin ramas, y el despliegue es el
de jalado de Bakery en modo manual. El CI suma el job `verde`, que adelanta esa rama
cuando pasan las pruebas; `cd.sh` en Pixilate la revisa cada 5 minutos, frena ante
migraciones o `db.py`, respalda si las hay, despliega, mide la salud y regresa solo si
falla. Primer despliegue por esta vía: `2262c54`. Detalle en `../despliegue.md`,
"Despliegue por la rama `verde`".
