# Escalas y dos indicadores

Cómo se pinta un indicador en `/mapa` desde la sesión 29e: la escala de color de
cada capa por clases, qué se lee del censo por AGEB (conteo, tasa o combinado) y cómo
van dos indicadores juntos. El código: `MapoWeb.Escala` (clases y paletas),
`MapoWeb.LecturaCenso` (lecturas del censo), `MapoWeb.Leyenda` (leyendas) y el hook
`mapa_tecnico.js` (la pintura).

## Un conteo nunca va en color

Una AGEB grande tiene más personas, más viviendas y más de todo por ser grande. Pintar
un conteo en color hace que el área mande. Por eso, en el censo por AGEB:

- Un **conteo** (personas, hogares, viviendas) va en **círculos proporcionales**: el
  área del círculo va con el valor, en el punto de dentro de la AGEB
  (`ST_PointOnSurface`).
- Una **tasa** (porcentaje, densidad, promedio o razón) va en **color**.

El buscador también: su "población por AGEB" se pinta como personas por km².

Los círculos de la leyenda tienen el tamaño que se ve de cerca (zoom 12 o más). De
lejos el hook los encoge todos en la misma proporción (a 1/8 en zoom 8): con 22 px
fijos, la zona metropolitana de Guadalajara (1,987 AGEB) era una mancha. Lo que se
compara (un círculo contra otro) no cambia. Los grandes se dibujan abajo.

## Lecturas del censo

| Lectura | Fórmula | Unidad | Canal |
|---|---|---|---|
| Conteo | A | personas, hogares, viviendas | círculos |
| % de su denominador | A ÷ denominador × 100 | % de ... | color |
| Por cada 1,000 habitantes | A ÷ población total × 1,000 | ... por cada 1,000 habitantes | color |
| Por km² | A ÷ área de la AGEB en km² | ... por km² | color |
| Tal cual (promedios) | A | años, personas por vivienda | color |
| A ÷ B | A ÷ B | ... por cada B | color |
| A − B | A − B | la de A | círculos (hueco si es negativo) |
| Cambio % | (A − B) ÷ B × 100 | % más que B | color |

La fórmula y la unidad se ven en la cinta y van en la cita. No hay índices ponderados
ni puntajes: un combinado es una sola operación entre dos columnas del mismo censo y
del mismo nivel (AGEB). Lo que falta (un dato confidencial, un denominador cero) queda
sin dato, nunca en cero.

### Denominadores naturales

| Indicadores | Denominador |
|---|---|
| Población por sexo y edad, con servicios de salud | `POBTOT` |
| PEA, inactiva | `P_12YMAS` (por sexo, `P_12YMAS_F` y `P_12YMAS_M`) |
| Ocupada, desocupada | `PEA` |
| Viviendas habitadas | `VIVTOT` |
| Viviendas con internet, computadora, auto, celular, sin bienes | `TVIVPARHAB` |

Los `VPH_*` se cuentan sobre `TVIVPARHAB`, no sobre `VIVPAR_HAB`: en Jalisco, 209 de
4,579 AGEB tienen más viviendas con internet que `VIVPAR_HAB` y ninguna más que
`TVIVPARHAB`. Los demás denominadores se comprobaron igual (ninguna PEA sobre su
población de 12 años o más, ninguna desocupada sobre la PEA). Los que no son columna
propia salen de `datos_json` (el renglón completo del censo); el `*` de INEGI
(confidencial) llega como `null`.

`mapo_core` manda en cada AGEB su área en km² (del polígono sin simplificar), su punto
de dentro y, con `extra=`, las columnas que pida la lectura (hasta cuatro, de una
lista cerrada). Mapo calcula la tasa.

## Dos indicadores

El canal lo decide el tipo de cada lectura, no la persona:

- **Tasa y conteo:** la tasa en color, el conteo en círculos encima (tinta de texto,
  casi transparentes, para no tapar el color).
- **Dos tasas:** a elegir entre el **3x3** (tres clases de cada una, paleta de Joshua
  Stevens: una en verde azulado, otra en rosa, las dos altas en azul oscuro) o la
  **segunda como altura** (extrusión; el plano se inclina 50°, la más alta mide
  2.5 km, sin dato al ras y punteada).
- **Dos conteos:** no se leen juntos; la cinta pide pasar uno a tasa.

En oscuro, el 3x3 lleva los mismos tonos con la luminosidad reflejada en OKLab (de 0.40
a 0.88), como las secuenciales: más es más claro (sesión 29). Antes era la misma paleta y
la celda de las dos tasas bajas (#e8e8e8) era lo más claro del plano oscuro; ahora va a
unos 2:1 contra el fondo y las dos altas son lavanda clara. Entre celdas queda la misma
separación que en claro (ΔE OKLab mínima 0.074 contra 0.076).

El 3x3 usa terciles (o cortes naturales o intervalos iguales, en 3); manual no aplica.

## Escala de color

En cada capa por clases (censo, vivienda, "Tus datos" y, desde la 29, los minutos de
Servicios):

- **Paleta:** la tinta de la capa (opacidad por clase, la de antes), viridis, cividis,
  amarillo-verde-azul, naranja-rojo, y tres divergentes (naranja-morado,
  café-verde azulado, rojo-azul). Todas publicadas como aptas para daltonismo
  (viridis y cividis; ColorBrewer las marca así). Se eligen por su rampa dibujada (la
  misma del plano, volteada si se invirtió o en tema oscuro); el nombre sale al pasar el
  cursor y lo leen los lectores de pantalla.
- **Clases por:** cuantiles (mismas zonas en cada clase), cortes naturales, intervalos
  iguales o manual (los cortes escritos, hasta seis).
- **Clases:** de 3 a 7.
- **Invertir:** voltea la paleta.

**Servicios** (`/mapa`): por omisión, cortes manuales en la mitad, el umbral y el doble,
en la tinta de la capa: se ve igual que `/accesibilidad`. Al elegir otra escala va en el
enlace (`sesc=`, como `esc=` y `vesc=`) y se repinta sin volver a pedir los minutos.
**Riesgos y Transporte no llevan escala:** Riesgos pinta categorías con significado
(semáforo del agua, categorías del Monitor de Sequía, una tinta por peligro) y Transporte
líneas por ruta; clasificar no aplica (decisión de Remi, 2026-11-30).

Los cortes naturales son el óptimo exacto de Jenks en una dimensión (la menor suma de
cuadrados dentro de cada grupo, como `ckmeans` de Wang y Song, 2011), por
programación dinámica con divide y vencerás: con las 4,932 AGEB de Jalisco tarda
milisegundos. Una prueba lo compara con la búsqueda exhaustiva en datos al azar.

Una clase va de su corte de abajo (sin incluirlo) al de arriba (incluido). Si el
método no alcanza las clases pedidas (muchos valores iguales), sale con las que hay y
la leyenda lo dice. En tema claro, más es más oscuro; en oscuro, más es más claro
(la paleta se voltea), para que más siempre sea más contraste contra la mesa. Las
divergentes no se voltean con el tema.

La escala se aplica al cambiarla, sin pedir datos a `mapo_core`: el servidor guarda los
valores de cada AGEB y manda solo los cortes y los colores nuevos (`escala_coropleta`,
`escala_vivienda`). Lo que se lee (indicador, lectura, segundo indicador) se aplica
con "Actualizar".

## Grados (rezago y marginación)

El acetato "Rezago y marginación" de `/mapa` pinta el grado de 2020 de cada AGEB urbana de
la zona: el de rezago social de CONEVAL o el de marginación urbana de CONAPO, uno a la vez
(`../fuentes/rezago-social.md`, `../fuentes/marginacion-urbana.md`). Es un grado, no un
número, así que no lleva escala que se elija:

- **Cinco clases fijas,** una por grado (muy bajo a muy alto), en naranja-rojo: el mismo
  color dice el mismo grado en cualquier zona del país. Con el tema oscuro la paleta se
  voltea como en las demás capas.
- **Leyenda:** por grado, cuántas AGEB y cuánta gente publica la fuente. Un grado cuya
  población está reservada en todas sus AGEB sale sin personas, no con cero.
- **Sin dato:** la AGEB que la fuente no publica queda sin color y se cuenta aparte; nunca
  entra en "muy bajo".
- **No se juntan:** CONEVAL y CONAPO miden con indicadores distintos; la cinta lo dice.
- **Ficha:** al tocar una AGEB, su clave, el grado y la gente.

## Calle a pie

El acetato "Calle a pie" ([caminabilidad.md](caminabilidad.md)) tampoco lleva escala que se
elija. Lo que vio el censo en los frentes va en tres clases fijas: ningún frente (0 %),
algunos (de 1 a 99 %) y todos (100 %), en amarillo a azul, iguales en todo el país. La
temperatura, el dosel y lo de AGEB van en cinco cuantiles de la zona, cada uno con su paleta
(naranja a rojo, amarillo a azul, cividis), y la leyenda dice el rango de cada clase. La
altura de los edificios, en cuantiles de viridis. La sombra de los edificios va en cortes
fijos (10, 25, 50 y 75 % de la banqueta), en cividis, los mismos a toda hora y en todo el
país: con cuantiles, junio a mediodía (casi cero en todos lados) se vería tan pintado como
diciembre a las 9. Sin dato va aparte, nunca como cero.

## Confianza como transparencia (vivienda)

- **Intercensal:** cada municipio trae su coeficiente de variación. Menor a 15 %, la
  tinta completa; de 15 a 30 %, al 55 %; 30 % o más, al 22 % (los niveles de
  precisión de INEGI).
- **Precio por AGEB estimado:** se pinta, tenue y con borde punteado, solo si su rango
  entero cae en una clase. Si cruza clases, va sin color: su punto medio pasaría por
  dato. Con los quintiles de omisión en la ZMG se pintan unas 180 de 801 estimadas,
  casi todas en la clase más baja o la más alta (`precio-estimado.md`).

## En el enlace

`censo`, `como`, `b`, `censo2`, `como2`, `modo2`, `esc` y `vesc` (`citar.md`). La
escala va en una sola clave: `paleta:metodo:clases`, más `:inv`; con manual, los
cortes en lugar de las clases (`esc=rdbu:manual:-5,0,12.5`). Lo de omisión no se
escribe.
