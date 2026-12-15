# Sesión 62a: la cadena lista para el resto del país (2026-12-15)

Calor, dosel, altura, sombra y 3D estaban en 23 metrópolis (56 % de la gente que vive en AGEB
urbanas). Esta sesión prepara la cadena de cálculo para las 69 que faltan y la prueba de principio a
fin con Tampico y Ensenada. Cómo agregar un lugar: `docs/producto/caminabilidad.md`, "Agregar lugares".

## Qué cambió

- **Una sola lista de lugares**, `scripts/caminabilidad/lugares.csv`, que `lugares.py` genera de las
  metrópolis de 2020 y las AGEB. Reemplaza cuatro listas escritas a mano. Trae clave, caja, zona UTM
  y huso.
- **Cajas por localidad.** Una metrópoli con pueblos lejanos se parte en varios lugares: las 69 quedan
  en 139 lugares y 34,625 km². Con una caja por municipio, Ensenada sola medía 11,100 km².
- **Revisión previa de fuentes.** Antes de calcular se mide qué parte de la gente ven CHMv2, Open
  Buildings y Landsat. Si una ve menos del 10 %, ese paso se salta y queda "sin dato" (lo que pasó en
  Campeche).
- **Teselas por lugar**, unidas al final con `tile-join`: 137 segundos en vez de 26 minutos.
- **Los intermedios se borran** al terminar cada lugar (quedan pocos MB) y la cadena se detiene si al
  disco le quedan menos de 100 GB.
- **Los textos ya no dicen "23 metrópolis".** Qué lugares tienen el dato sale de la base: en la cinta de
  `/mapa` (abajo) y en `/datos`.

## Un error que salió de paso: el horario de verano en la frontera

La tabla de husos estaba repetida y trataba a Reynosa, Matamoros, Nuevo Laredo, Piedras Negras y Acuña
como el centro del país. Sus municipios sí cambian de hora en verano
([Ley de los Husos Horarios](https://www.diputados.gob.mx/LeyesBiblio/pdf_mov/Ley_de_los_Husos_Horarios_en_los_Estados_Unidos_Mexicanos.pdf)),
así que en junio la hora del 3D salía corrida una hora. Ahora hay una tabla (`mapo_core/husos.py`) y
de ella se genera `husos.js`. De las 64,808 AGEB del país, 9 quedan con el huso del municipio vecino.

## Otro: gente en cero donde INEGI no la publica por manzana

INEGI reserva la población por manzana en 1,970 AGEB (1.27 millones de personas, 1.3 %). Un lugar
hecho de esas AGEB salía con 0 habitantes, y la revisión previa concluía que ninguna fuente lo veía.
Ahora la gente de la AGEB se reparte entre sus manzanas, solo para esa revisión.

## Validación

- **Las 23 no cambian.** Sus cajas, zonas y claves son las mismas, y sus 754,965 manzanas salen
  idénticas en las tres tablas.
- **Teselas:** las mismas que en producción en las tres capas. En 3,000 al azar por capa, árboles y
  alumbrado son idénticos y falta 1 edificio de 1,347,577.
- **Revisión previa:** en Campeche, 4 de 5,472 manzanas cambian de lado contra la máscara anterior.

| | Tampico | Ensenada |
|---|---|---|
| Lugares | 4 | 7 |
| Manzanas | 15,197 | 8,858 |
| Tiempo | 13 min | 20 min |
| Gente que ve CHMv2 | 99 % | 98.7 % |
| Manzanas con temperatura | 95 % | 94.5 % |
| Copa, media | 14.4 % | 2.6 % |
| Altura, mediana | 3.9 m | 3.8 m |
| Sombra total, diciembre a las 9 h, mediana | 46.2 % | 14.4 % |
| Temperatura de superficie, mediana | 39.3 °C | 33.9 °C |

Con esos tiempos, las 69 metrópolis piden unas 8 horas y no las 35 que se habían calculado.

En Ensenada quedan 1,707 manzanas fuera de las cajas, "sin dato": son de 90 localidades donde el censo no
cuenta gente por manzana. Todas las 393,970 personas que sí cuenta están dentro.

Revisado en pruebas con navegador, en escritorio, celular y celular acostado: temperatura, copa, sombra,
3D y la libreta de `/perfil` de las dos ciudades. Sin errores de página ni avisos; las leyendas salen en
1 a 2.5 segundos. Pasan las 785 pruebas de `mapo` y las 2,791 de `mapo_core`.

## Después: el plano también se acerca a donde vive gente

Al abrir Ensenada en plano, el municipio es tan grande que el color por manzana no se distinguía. A
petición de Remi, el plano va a la mancha urbana donde vive la mayoría, como ya hacía el botón de 3D.
Se resuelve en el navegador con la gente que cada manzana ya trae, sin otra consulta.

- **Por qué la mancha y no el punto con más gente:** el 3D se mira de cerca; el plano debe mostrar la
  ciudad completa.
- **Por qué pide dos tercios de la gente:** en una zona con varias ciudades, acercarse a una
  escondería las otras.
- **Por qué no en zonas de menos de 25 km:** ahí el color ya se distingue.

Medido con los 146 municipios de la base de pruebas: Ensenada pasa de 466 a 25 km y conserva al 93 % de
su gente; Chihuahua, de 172 a 27 (100 %). Guadalajara, Zapopan y Tampico no se
mueven. Tarda 13 ms en el peor caso. Revisado en navegador en los tres tamaños, por enlace y con el
botón.

## Después: "ver cuáles" en la cinta

Al quitar "23 metrópolis" de los textos, la cinta de "Calle a pie" enlazaba a `/datos`, que pide cuenta:
quien entraba sin ella llegaba a la pantalla de acceso. Ahora la lista abre ahí mismo, con los nombres
que salen de la base. Se consulta solo al pedirla (51 ms) y cuenta contra el tope por IP, como lo demás
de `/mapa` sin cuenta. Revisado sin cuenta en los tres tamaños, en claro y oscuro.
