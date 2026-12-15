# Perfil de zona

`/perfil` describe cualquier zona de la [zona común](zona.md): un estado, un municipio o
varios, una metrópoli, una colonia, un código postal, un dibujo o un círculo (sesión 29h; antes,
solo un municipio). Arriba, la zona con su plano y seis cifras; abajo, diez documentos, uno por
enfoque; al final, las zonas que se le parecen. Ningún documento se resume en un puntaje.

## Qué dato es de quién

Cada documento dice su nivel. Si el dato no es de la zona, va en un recuadro punteado ("De
Guadalajara entero, no de la zona").

| Documento | Fuente | Nivel más fino |
|---|---|---|
| Población | Censo 2020, rezago social de CONEVAL, marginación urbana de CONAPO | la zona |
| Vivienda | Censo 2020, precio de oferta del IIEG | la zona; propias y rentadas (Intercensal 2025), el municipio |
| Servicios a pie | Minutos de [accesibilidad.md](accesibilidad.md); cómo llega la gente al trabajo (Intercensal 2025) | la zona; el traslado, el municipio |
| Negocios | DENUE | la zona; Censos Económicos, el municipio |
| Gasto de los hogares | ENIGH | el estado; la muestra del municipio, como referencia |
| Incidencia delictiva | SESNSP | el municipio |
| Empleo | IMSS; ENOE | el municipio; el estado |
| Hacienda | EFIPEM; CNGMD (planeación, catastro y predial, protección civil) | el municipio |
| Calle a pie | Entorno urbano del Censo 2020; OSM y DENUE por AGEB; Landsat, dosel de Meta y WRI y altura y sombra de Google Open Buildings en las metrópolis ya calculadas; viento del Global Wind Atlas por AGEB ([caminabilidad.md](caminabilidad.md)) | la zona (por manzana); la traza, la mezcla y el viento, sus AGEB urbanas |
| Clima y ambiente | INEGI, ERA5, SINA, SINAICA, RENAMECA, Anuario de Morbilidad | cada apartado dice el suyo (abajo) |

- **Varios municipios se suman** (delitos, puestos, unidades). La hacienda va por municipio con
  su último año reportado, y la suma solo lleva a los que reportaron el último.
- **Lo que va por municipio no se suma:** propias y rentadas y el traslado al trabajo (más de
  una hora, en camión, en auto) son una tabla con un renglón por municipio, hasta 12, con la
  etiqueta "Cada municipio por separado". El traslado marca con * un CV de más de 15 %.
- **Catastro, predial, protección civil, agua y basura (CNGMD):** de un municipio, cada cifra como la
  declaró o su respuesta ("no se sabe", "sin elementos para responder"); de varios, la suma
  de predios, predial cobrado, personal y eventos de los que dieron cifra, diciendo cuántos.
  El predial esperado no se suma (errores de captura de miles de millones) y, si el esperado
  y el cobrado no cuadran con el porcentaje que el municipio declaró, se avisa.
- **La ENOE no se suma entre estados:** si la zona toca varios, se dice.
- **Un año de SESNSP incompleto** va rayado y sin tasa por habitante.
- **Lo reservado por INEGI** no es cero: se dice en cuántos lugares. Las razones (viviendas con
  internet sobre habitadas) solo usan los lugares que traen las dos partes.
- **Los minutos a pie** separan hasta 15, de 15 a 30 y más de 30. Sin ruta y sin calcular van
  aparte. Si lo no calculado pasa de 5 % del grupo, se dice de cuánta gente es la cifra; con más
  de la mitad, no hay cifra.
- Un polígono de más de 5,000 km² no se calcula y se dice por qué. Un estado o una metrópoli sí:
  van por clave.

## Cómo se estima una colonia o un dibujo

Los municipios enteros usan el renglón de INEGI. Lo demás se estima: cada AGEB urbana reparte su
gente según la de sus manzanas que caen en la zona (`manzanas.peso_sql`); una manzana partida por
el borde cuenta por área. Cada localidad sin AGEB cuenta entera si su punto cae dentro. Una AGEB
sin manzanas con gente se reparte por área, como antes del 2026-12-05.

Se midió contra la gente de las manzanas cuyo punto interior cae en la zona: 1,166 colonias con
gente de Guadalajara, Zapopan y Tlaquepaque (2026-12-05).

| Colonias según la gente que resulta | Por manzana, error mediano | Uno de cada diez falla por más de | Por área, error mediano |
|---|---|---|---|
| menos de 100 (54) | 26 % | 232 % | 326 % |
| de 100 a 500 (234) | 17 % | 84 % | 47 % |
| de 500 a 1,500 (303) | 4 % | 37 % | 31 % |
| de 1,500 a 5,000 (369) | 1 % | 9 % | 13 % |
| de 5,000 a 20,000 (195) | 0 % | 3 % | 6 % |
| de más de 20,000 (11) | 0 % | 1 % | 2 % |

- Lo que queda de error es dónde cae una manzana partida por el borde. No mide lo que INEGI
  reserva: la gente de las manzanas con pocas viviendas no viene, y su AGEB la reparte con la del
  resto de sus manzanas.
- En pantalla la gente y las viviendas van con ≈ y dos cifras significativas, con el error de su
  tamaño (al menos 1 %). Bajo 100 personas se avisa que ninguna cifra es de fiar.
- **La población que publica CONAPO por colonia no sirve para validar:** sale del reparto por
  área (coincide a decimales en 4,397 colonias de Jalisco).
- Por punto (la regla de `/riesgos` y `/accesibilidad`, que sirve para zonas grandes), la mayoría
  de las colonias se queda sin gente: son más chicas que una AGEB.
- **Antes, por área** (hasta el 2026-12-05): el error de la última columna; una de cada diez
  colonias fallaba por más de 88 %.

## Plano y figuras

- **Plano:** personas por km² por AGEB, con cortes fijos (2,500, 5,000, 10,000 y 20,000) para
  comparar entre zonas; por municipio si la zona pasa de 5,000 km² (10, 40, 100 y 500). Las
  localidades sin AGEB son puntos con área según su gente. En una zona chica salen tenues las
  AGEB vecinas. La rueda pide Ctrl y el dedo, dos: el plano está dentro de una página. Ahí se
  dibuja también una zona nueva.
- **Pirámide:** INEGI da por AGEB bandas que no miden lo mismo (de 6 a 35 años). El alto son los
  años y el largo la gente por año, así que el área es la gente. La última va abierta y se
  dibuja de 60 a 85.

## Clima y ambiente

La bitácora de campo (sesión 32), con la piel de comercio. Llega aparte del perfil
(`GET /perfil_zona/ambiente`, `mapo_core/ambiente.py`) para no hacerlo esperar: mientras,
dice que se consulta. Cinco apartados, cada uno con su fuente y su nivel; ninguno se junta
con otro en un puntaje.

1. **Clima de referencia** (`../fuentes/inegi-tematico.md`): clima de Köppen-García, humedad
   del suelo, canícula, relieve (provincia, subprovincia y topoformas) con la parte de la
   zona en cada uno, y el rango de isoyetas, isotermas y evapotranspiración que la cruzan
   (si ninguna, la más cercana y a cuántos km). Escala 1:1 000 000, de 2003 a 2008. Debajo,
   las normales 1902-2011 de INEGI de los municipios o del estado (temperatura media, del
   mes más cálido y del más frío, lluvia y sus meses, época de lluvias, oscilación) y los
   extremos de las dos estaciones del SMN de registro más largo dentro de la zona o a menos
   de 10 km: días de calor, noches cálidas, heladas, rachas secas, lluvia intensa, con su
   cambio en el registro y la prueba de INEGI (`../fuentes/inegi-climas.md`).
2. **El año, mes por mes** (`../fuentes/era5.md`): climograma de 1995 a 2024 y dos tiras de
   años (temperatura y lluvia contra el promedio). De los municipios de la zona si todos
   tienen ERA5; si no, de su estado. Siempre lleva el sesgo de la lluvia de cada estado
   contra la normal 1991-2020 del SINA ("Jalisco da 1.22 veces"): sirve para la forma del
   año y comparar años, no para milímetros.
3. **Hora por hora**: la temperatura de cada mes cada tres horas, en hora local del estado,
   sobre un tono más rojo o más azul que su promedio (escalones de 2.5 °C, con la cifra
   escrita), y hacia dónde sopla el viento. La velocidad del viento es un mínimo (promedio de
   componentes).
4. **Aire** (`../fuentes/sinaica.md`): estaciones dentro o a menos de 5 km; PM2.5, PM10 y
   ozono del último año completo (datos hasta la segunda quincena de diciembre), promedio de
   los días con 18 horas o más y el peor día. Con más de 5 % de horas fuera de rango lleva
   `*`; con más de 25 %, no hay cifra. Sin estación cerca, la más cercana con datos y su
   distancia. **La Ciudad de México no lleva cifras:** un recuadro manda a SIMAT.
5. **Agua y salud**: sitios de la RENAMECA dentro de la zona por año y la mediana anual de
   coliformes fecales, *E. coli*, sólidos suspendidos, nitratos y arsénico; si la mediana
   cae en un «<» o «>» es un límite del laboratorio y la marca va hueca. Avisa si la red se
   desplomó (`../fuentes/renameca.md`). Cloración del SINA por municipio, 2010 y 2023.
   Enfermedades de origen hídrico del Anuario de Morbilidad, por estado y contra el
   nacional, en 2010, 2019 y el último año (`../fuentes/morbilidad.md`).

Tiempos en pruebas (Pixilate): Guadalajara 0.6 s, un círculo 0.4 s, la ZMG 1.2 a 2.7 s, Puerto
Vallarta 4.9 s, Jalisco entero 6 s. Lo que pesaba:

- Contar los años de la RENAMECA en Python: la ZMG tardaba 19 s; contados en la base, 1.2.
- Cortar los polígonos de INEGI contra el contorno de un estado (57 mil vértices): 17 s.
  Ahora lo que cae entero dentro solo se mide, y una zona de más de 1,000 km² se simplifica
  a unos 200 m antes de cortar. Los mapas son a 1:1 000 000: en Jalisco dan los mismos
  porcentajes a dos decimales.
- La distancia de cada estación de SINAICA al contorno entero del estado (5 s): ahora contra
  los pedazos de la zona y con caja antes, 0.9 s.

## Zonas que se parecen

`GET /perfil_zona/similares` (`mapo_core/similares.py`). Cada zona se compara con las de su
nivel en todo el país: un municipio con los 2,469 municipios; una colonia, un CP, un dibujo o un
círculo, con las 73,999 colonias de 500 habitantes o más; un estado con los otros 31; una
metrópoli con las 92 (`similares_agregados.py`). Varios municipios no tienen con qué compararse,
y se dice.

- **Estados y metrópolis** suman lo de sus municipios. Lo municipal (Censos Económicos,
  delitos, IMSS, hacienda) solo se suma si está completo: si a un municipio le falta, la zona
  queda sin ese dato. El IMSS de la Ciudad de México no viene por alcaldía, así que una
  metrópoli con alcaldías queda sin salario; la hacienda se suma solo si todos reportan el
  mismo año.

- **Nada se junta en un puntaje.** Cada variable dice por su cuenta si la otra zona cae en la
  *banda* de esta. La lista va por cuántas variables caen; el empate lo decide la menor de las
  mayores diferencias, que no se muestra.
- **La banda** mide hacia cada lado una fracción del rango intercuartil de esa variable entre
  las comparadas: un cuarto ("muy cerca"), la mitad ("cerca") o entero ("con holgura"). Puesta en
  la mediana, la de "cerca" contiene a la mitad de las comparadas. Se da en sus unidades. La
  densidad, los habitantes, los negocios y los montos por habitante se comparan en proporción
  (logaritmo): el doble está tan lejos como la mitad.
- **Áreas:** población, vivienda, negocios, empleo y salud, servicios a pie, y solo por municipio
  seguridad (promedio de los tres últimos años completos) y hacienda. Sin elegir, todas.
- **Dónde** (colonias): en todo, en el mismo municipio o en otros. La banda no cambia con esto.
- **En el mapa:** cada zona trae "Ver en el mapa" y, si todas son municipios, "Verlas juntas en
  el mapa" las abre en `/mapa` con la del perfil.
- **Un dato que falta** no cuenta como parecido ni como distinto; con menos de la mitad de los
  datos, la zona no sale.
- **Desglose:** por variable, las dos cifras, la banda y dónde cae cada una entre el 10 % más
  bajo y el 10 % más alto de las comparadas.
- **Comprobado a ojo:** Guadalajara se parece más a Zapopan (25 de 37), Autlán a El Grullo (28),
  y la Americana a Arcos Vallarta (18 de 26) y, en Puerto Vallarta, a Versalles (17).
  Con el país, Juárez se parece más a Tijuana (28 de 36), Mexicali y Piedras Negras; la ZMG a
  San Luis Potosí, Aguascalientes y Tijuana (19 de 27). Entre estados, la hacienda y los
  servicios a pie quedan sin dato: los años de EFIPEM no coinciden y la accesibilidad no se
  suma.
- La hacienda de cada municipio es de su último año reportado, que no es el mismo para todos.

La tabla `similares_zonas` se calcula de las demás (`cli similares --estado 14` por estado;
sin `--estado`, estados y metrópolis, que van después de los 32): se vuelve a correr al recargar el censo, DENUE, la accesibilidad, los Censos
Económicos, el IMSS, el SESNSP o EFIPEM. Un dibujo se calcula al vuelo con el mismo código.

## Enlace y notas

- `/perfil?zona=<clave>`; con parecidos, `&parecidas=<áreas o todas>&margen=...&donde=...`. Los
  enlaces con `cve_ent` y `cve_mun` siguen abriendo.
- Las notas del equipo cuelgan del equipo, la zona (su clave) y el documento. Desde la sesión 36 se aceptan
  en todos los documentos; antes, las de "Clima y ambiente" no se guardaban.

## Tiempos

En Aerilate: una colonia 0.8 s, Guadalajara 1.7 s, la ZMG 5.6 s, Jalisco 21 s; los parecidos,
menos de 1 s. En Pixilate: 0.25, 0.4, 1.4 y 6.6 s; los parecidos, 0.25 s o menos.

## Ficha A4 (sesión 34)

"Ficha A4", junto a "En el mapa", "Riesgos" y "Servicios", abre el diálogo de imprimir del
navegador con el perfil en una hoja (o "Guardar como PDF"). No hay otra consulta: es el mismo
perfil puesto en otra forma (`MapoWeb.PerfilFicha`), oculto en pantalla.

- **Qué lleva:** nombre, municipios, fecha; personas, densidad, superficie y escolaridad; si
  la zona es estimada, cuánto falla a ese tamaño; una tabla con dos o tres datos de cada
  documento y de quién son (la misma frase que el documento: "De la zona", "De todo el
  estado", "De Guadalajara entero, no de la zona"); lo que falta; las fuentes con su periodo
  (las mismas citas de "Cómo citar", forma corta) y el enlace permanente del perfil.
- **Lo que falta** se dice dos veces: "sin dato" en su renglón y en la lista "Lo que falta"
  con su documento. Nunca un puntaje.
- **Clima y ambiente** no va en una línea: cada apartado tiene su estación, su nivel y su
  periodo, y resumirlos los mezclaría. La ficha remite al perfil completo.
- **Imprimir:** `app.js` copia la ficha hasta arriba del `body` y la hoja de impresión
  (`ficha.css`) oculta todo lo demás, en tinta negra sobre blanco aunque el tema sea oscuro;
  al cerrar el diálogo, la copia se quita. Sin plano: un lienzo de MapLibre no se imprime
  igual en todos los navegadores.
- Validado con `scripts/capturas/ficha34.js` (Guadalajara, la colonia López Cotilla de
  Tlaquepaque y la ZMG): una hoja A4 cada uno.
