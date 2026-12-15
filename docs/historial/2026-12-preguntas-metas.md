# Sesión 60: ordenar y comparar lugares en el buscador, y diez metas más (diciembre 2026)

2026-12-14 y 15. Desplegada (`5f2dd34`) el 2026-12-15. Sin migraciones ni datos nuevos: todo se contesta con lo que ya estaba cargado.

## Qué se hizo

- **Ordenar lugares por un dato** (`docs/producto/buscador.md`). "¿En qué municipios hay mayor
  delincuencia per cápita?", "¿en qué colonias de la ZMG hay más descargas de agua?", "municipios
  con más de 50 mil habitantes y menos robos", "¿en qué municipios de Oaxaca llueve más?": 36 datos
  de población, delitos, rezago, agua, eventos, clima, economía, servicios y hacienda, por municipio
  y, donde el dato existe, por colonia.
- **Comparar** de 2 a 6 municipios, un renglón por dato.
- **Colonias, metrópolis y otros estados** en la pregunta. Antes, "zona metropolitana de
  Guadalajara" solo pedía elegirla arriba.
- **Cuatro metas en `/mapa`** (`docs/producto/metas.md`): vivir sin auto, dónde plantar árboles,
  abrir una guardería y calle de noche. Con ellas, un criterio nuevo: cómo es la calle del AGEB
  (alumbrado, banqueta, copa y calor del suelo).
- **Otras seis metas** (2026-12-15), de las ideas que salieron de la misma sesión: abrir un
  consultorio, revisar antes de rentar o comprar, cuidar a personas mayores, biblioteca o centro
  comunitario, falta de agua y camino a la escuela. Ya son 15, y la lista va en cuatro grupos.
- **Una pregunta abre una meta ya llena.** El buscador enseña la meta que entendió, pide lo que falte
  y un botón la abre en `/mapa`.

## Por qué así

- **Un solo listado para todos los datos**, no una intención por tema. "Dónde llueve más", "dónde hay
  más robos" y "dónde hay más descargas" son la misma pregunta con otro dato; agregar uno es un
  renglón en `listado_datos.py`.
- **Condiciones en vez de puntaje.** "Más gente y menos robos" se contesta ordenando por uno y
  poniendo el otro como límite a la vista. Mezclarlos pediría decidir cuánto pesa cada uno (RNF5).
- **Lo que no es un dato se pregunta de vuelta.** "El más seguro" deja el hueco vacío y dice qué
  delitos hay y por qué donde se denuncia más salen más altos.
- **Se reutiliza lo ya calculado.** Los valores por municipio y colonia salen de `similares_zonas`;
  solo los conteos de puntos y los delitos se calculan al momento, con las mismas reglas de
  `/perfil` y Riesgos. Una cifra no puede salir distinta en dos pantallas.
- **Los criterios de las seis se midieron antes de fijarlos.** Consultorio y personas mayores
  cambiaron uno porque, como se habían propuesto, dejaban 3 y 12 lugares en la ZMG
  (`docs/producto/metas.md`).
- **La meta se confirma antes de abrirse** (decisión de Remi): cambiar de pantalla sin avisar
  confunde.
- **Metros, no porcentajes promediados**, en alumbrado y banqueta: una manzana chica no pesa lo mismo
  que una grande.
- **Cuántos negocios abren o cierran sigue sin contestarse** (decisión de Remi), y la respuesta dice
  por qué: INEGI actualiza las bajas de golpe con cada Censo Económico.

## Bugs que salieron

- **Focos de calor por municipio tardaba 15 s.** El intento de partir los contornos lo llevó a 22.7; el
  cruce directo con una consulta propia baja a 1.1 s.
- **Puntos que no caían en ninguna colonia:** 223 de las 466 descargas de la ZMG están en zona
  industrial, campo u orilla. La lista los perdía sin decirlo; ahora se dice.
- **"Más seguro" se leía como el rubro de las aseguradoras**, y "plantar" como florería.
- **Las metas citaban las primarias como DENUE.** Desde la sesión 32 salen del catálogo de la SEP; la
  cita y la nota de "Brechas de servicios" seguían con la fuente vieja.
- **El panel de la pregunta se desbordaba** con los nombres largos de los datos y tapaba
  "Preguntar"; un umbral de 50,000 se escribía `5.0e4`. Los dos salieron en las capturas, no en las
  pruebas.
- **En celular, con un municipio elegido,** los botones de la zona se salían de la barra y el nombre
  desaparecía. Pasaba desde antes, en todas las pantallas con zona.

## Validación

- Con datos reales, cada respuesta tarda de 0.2 a 2.7 s en Jalisco y en la ZMG. Delitos denunciados
  por mil habitantes al año: Guadalajara 24.0 (33,196 casos), Tlaquepaque 18.3, Puerto Vallarta 18.3.
- Metas en la ZMG, de 2,455 lugares: sin auto 359 (1,272,207 personas), árboles 84 (280,388),
  guardería 315 (952,018), noche 143 (405,554), consultorio 101 (273,567), rentar 197 (666,559),
  personas mayores 112 (219,267), biblioteca 500 (1,229,942), agua 55 (122,845), escuela 306
  (646,492).
- Analizador: 135 de 152 preguntas bien, 10 incompletas, 7 mal. Las cinco completas y mal son las
  que ya había (`docs/producto/buscador-modelo.md`).
- `mix precommit`: 756 pruebas y 15 doctests; `pytest` de `mapo_core`: 2778.
- En navegador, escritorio y celular, claro y oscuro, sin errores de la página:
  `scripts/capturas/buscador60.js` (doce preguntas) y la misma con `metas`.
- En producción, sin cuenta (`scripts/capturas/prod60.js`): las diez metas en la ZMG, de 2 a 6 s.
  Cambian un poco frente a pruebas donde las fuentes son más nuevas: vivir sin auto 363 lugares,
  rentar 195 y camino a la escuela 294, porque ahí las primarias ya incluyen las localidades del
  campo. `/buscador` pide cuenta y no se revisó ahí. Sin cuenta solo caben 10 metas por hora.
