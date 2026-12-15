# Mapas guardados

"Guardar en mapa", en `/buscador`, `/mapa` y `/logistica`, guarda lo que hay puesto con un nombre para
abrirlo otro día o seguirlo. La lista está en `/mapas` ("Guardados" en el membrete).

## Qué se guarda

**Parámetros, no resultados.** Lo mismo que lleva el enlace de la vista (`citar.md`): zona,
acetatos con sus opciones, pregunta, criterios, o el plan de reparto. Al abrir se calcula con los datos del día.

- **Lo oculto va completo**, aunque no quepa en el enlace (`tablas.md`). Ahí el enlace dice
  `ocultas=mapa` (`c_ocultas`, `meta_ocultas` y `ocultos` en `/mapa`) y la vista lo lee del mapa guardado.
- **La fecha de carga de las fuentes** se anota al guardar. Al abrir se compara y, si alguna
  se recargó, se dice cuál y de qué fecha a qué fecha. Solo las que tienen fecha de carga en
  Mapo (`Mapo.Mapas.Versiones`): de riesgos, servicios y transporte no se dice nada.
- **No se guardan** "Tus datos" (son del equipo, y se avisa), el orden de la pila ni el color
  de las rutas, igual que en el enlace.

## Guardar

- Nada se guarda solo. "Guardar los cambios" reescribe el mapa abierto; "Guardar copia" hace
  otro. Mientras haya diferencias dice "con cambios sin guardar"; abrir otra cinta no cuenta.
- El enlace lleva `mapa=ID` mientras está abierto. La cita no lo lleva: solo lo abre quien
  tiene el mapa.
- Hasta 200 por cuenta y 100 KB cada uno.

## Quién lo ve

Es de quien lo guarda. Puede compartirlo con un equipo: lo abren y lo copian, pero solo quien
lo guardó lo cambia, lo renombra o lo borra. Si sale del equipo, se deja de compartir; si se
borra el equipo, el mapa se queda con su dueño. Uno que no se puede ver responde igual que uno
que no existe. Sin cuenta no se guarda.

Van en "Descargar mis datos" y se borran con la cuenta (`configuracion.md`).

## Del buscador al mapa

Un mapa guardado se abre en la vista donde se hizo. Para seguir en `/mapa` una respuesta del
buscador, "Seguir en el mapa" la abre ahí con los mismos criterios (`buscador.md`), y se guarda
como otro mapa.

## Combinar dos mapas

"Combinar dos mapas" (`/mapas/combinar`) hace siempre uno nuevo, que dice de cuáles salió. Los
originales no cambian, y el nuevo tampoco si ellos cambian. Un mapa del buscador entra como los
acetatos que pondría "Seguir en el mapa"; una respuesta que no los tiene no se puede combinar.

- **Agregar:** los acetatos de los dos. Cada acetato existe una sola vez y hay una sola zona, así
  que donde chocan se pregunta cuál queda; sin decidirlo no se crea. Los alcances se pueden
  juntar mientras quepan (5), y las zonas si las dos son de municipios enteros (hasta 100). Una
  colonia o un dibujo no se juntan: crecerían a su municipio.
- **Cruzar:** los lugares que cumplen los criterios de los dos. Sale en el acetato "Meta"
  (`metas.md`): cada criterio por separado, con sí, no y sin dato, prendible, y diciendo de qué
  mapa viene. Sin puntaje. El mapa nuevo lleva solo el cruce.

Qué cruza y qué no:

| Acetato | Criterios |
|---|---|
| Zonas candidatas | Dos: la gente en el AGEB y los minutos al negocio más cercano del giro. Lo oculto no pasa, y se avisa |
| Meta | Los prendidos. Lo oculto no pasa, y se avisa |
| Alcance en auto | Uno por alcance: a esos minutos o menos |
| Servicios | Minutos al servicio. Cerca o lejos lo elige quien cruza |
| Riesgos | Un criterio: a esa distancia de cualquiera de los peligros que se cuentan por punto (agua, descargas, RETC, focos de calor). Cerca o lejos lo elige quien cruza |
| Los demás | Ninguno: solo se pintan, no dicen sí o no. La pantalla los nombra |

Lo que piden los dos va una vez. Caben 12 criterios. Dos giros a la vez se resuelven con el
cruce; en "Agregar" hay que escoger uno, porque `/mapa` tiene una sola copia de cada acetato.

## Mapas ligados

Un mapa puede seguir a otro, propio o de un equipo, en una sola dirección: lo que pasa en el
original llega al que lo sigue; lo que se hace en este no toca el original. "Hacer uno que lo
siga", en `/mapas`, o "Hacer un mapa que siga a este", en el papel de "Guardar en mapa".

Para qué sirve: una base de equipo con lo de cada quien encima; los mismos criterios en varias
ciudades; la versión limpia de un mapa de trabajo. Combinar es otra cosa: un combinado no cambia.

- **Nada llega solo.** Al abrirlo, y en `/mapas`, se dice qué partes cambiaron en el original.
  "Traer los cambios" las trae y guarda. Con cambios propios sin guardar, primero se guardan.
- **Se sigue por partes,** que se eligen al ligar. Lo que no se sigue empieza igual y es propio.

| Vista | Partes |
|---|---|
| `/mapa` | La zona, cada acetato con sus opciones, lo oculto |
| `/buscador` | La zona, la pregunta con sus criterios, lo oculto |
| `/logistica` | Las paradas (o la zona de reparto), la flota con sus opciones |

- **Lo que se toca es propio:** cambiar, quitar o agregar algo en el que sigue hace propia esa
  parte, y traer cambios no la pisa. "Volver a lo del original" la regresa. Deshacerlo a mano también.
- **Un acetato nuevo** en el original también llega.
- **Lo oculto va aparte de su acetato,** para que ocultar en la versión limpia no suelte los
  criterios. Son lugares de la zona: con otra zona, no se sigue.
- **No cuenta como cambio** cómo se está viendo: la cinta abierta, el orden de la tabla.
- **Si el original se borra o se pierde el acceso,** se queda con lo último que trajo y lo dice,
  sin distinguir entre los dos. Si el acceso regresa, se vuelve a seguir.
- **El acceso se revisa cada vez,** no solo al ligar. Trae cambios solo el dueño del que sigue.
- **No hay ciclos:** ligar siempre hace un mapa nuevo; uno que ya existe no se puede ligar.
- **Una copia** de un mapa ligado no sigue a nadie.

Se sigue a un mapa de la misma vista: un plan de reparto no puede seguir la zona de un mapa. Dos
planes "juntos" tampoco se siguen.

## Combinar dos planes de reparto

Dos hojas de ruta se ven juntas, cada una con su flota y su color, o se recalculan en un solo
plan (`logistica.md`). Un plan solo se combina con otro plan: ni con un mapa ni con una zona de
reparto.

## Cómo está hecho

- `Mapo.Mapas` y la tabla `mapas` (`params` y `versiones` en JSON; `origenes`, de qué mapas
  salió una copia y cuándo se habían guardado).
- `MapoWeb.GuardarMapa`: el papel (un `popover`) y `montar/2`, que engancha a la vista el
  mapa de `?mapa=ID`. Los parámetros los arma el servidor, no el navegador, y al abrir pasan
  por la misma validación que cualquier enlace.
- `MapoWeb.Mapas.Combinar` (choques y zonas), `MapoWeb.Mapas.Cruce` (de un mapa a sus criterios
  y su texto en el enlace) y `MapasLive.Combinar` (la pantalla). Los planes de reparto, en `MapasLive.Planes`,
  `LogisticaLive.Url` (el plan como enlace) y `LogisticaLive.Juntos`.
- Mapas ligados: `MapoWeb.Mapas.Seguir` parte los parámetros y hace la mezcla de tres (el mapa, el
  original y `base`, cómo estaba la última vez que se trajo). `mapas.sigue_id` es el original y
  `mapas.sigue` guarda `nombre`, `propias` y `base`. Qué parámetro es de qué acetato sale de
  `Mapas.Combinar`; una prueba avisa si uno nuevo de `/mapa` no es de ninguno. La pantalla es
  `MapasLive.Seguir` y el bloque del papel, `MapoWeb.Mapas.Ligado`.
- Revisión en navegador: `scripts/capturas/guardar59.js`, `zonas59.js`, `combinar59.js`,
  `planes59.js`, `seguir61.js` y `ciudades61.js`.
