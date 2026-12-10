# Propuesta: un modelo chico que traduzca preguntas del buscador

Estado: medición a la mitad (sesión 51, 2026-12-09). El conjunto de prueba y el evaluador
están hechos y el analizador ya se amplió con lo que mostró la medición; falta correr el
modelo, que no se pudo (ver "Medición"). Nada del modelo entra al buscador. El buscador de
hoy está en `buscador.md`.

## Qué haría y qué no

- **Solo traduce.** El modelo recibe la pregunta y devuelve la misma plantilla con huecos que
  arma el analizador determinista (intención, rubro, municipios, minutos, años...), en JSON con
  esquema fijo. Mapo valida cada hueco contra su catálogo; lo que no esté en el catálogo se
  descarta y el hueco queda vacío y marcado. Las cifras siguen saliendo de la base.
- **Solo entra cuando el analizador no entiende.** Si el analizador llena todos los huecos, el
  modelo no se llama: lo que hoy funciona no cambia ni tarda más.
- **Se ve y se corrige.** La plantilla que entendió se muestra con los huecos editables antes
  de resolver, como hoy, con una marca de que la leyó el modelo.
- **No responde en prosa** ni resume: ahí es donde un modelo inventa, y Mapo nunca da un
  puntaje único ni una cifra sin fuente.

## Dónde corre

Local, en Pixilate, como cliente de Wicker (API compatible con OpenAI delante de llama-swap),
con un modelo de 3 a 4 mil millones de parámetros y la salida forzada por gramática JSON de
llama.cpp. Nada sale a terceros. Si Wicker no responde en 3 s (o regresa 429 o 503), el
buscador sigue sin el modelo y lo dice ("no entendí, completa los huecos"). Comparte máquina
con producción y con los Bakers: sin paralelizar y con cuota propia.

## Qué ganaríamos (a medir)

- Preguntas con varias condiciones: "municipios de Jalisco con más de 50 mil habitantes y
  rezago alto".
- Sinónimos sueltos que el diccionario no tiene: "colonias pobres" → marginación por AGEB.
- Comparaciones y rangos de años: "cómo cambió el empleo en Zapopan de 2019 a 2024".
- Errores de dedo y nombres coloquiales de lugares.

## Cómo se decide si entra

1. Juntar unas 100 preguntas reales o realistas que el analizador hoy no entiende (de las
   búsquedas sin plantilla completa, si hay registro; si no, escritas a mano por tipo), cada
   una con la plantilla correcta.
2. Medir: cuántas llena bien el modelo, cuántas llena mal (peor que vacía) y su tiempo en
   Pixilate.
3. Comparar contra ampliar sinónimos y reglas del analizador para esas mismas preguntas.
4. Entra solo si gana claro y si lo mal llenado es raro; si no, se queda el analizador.

## Lo que había que resolver

- Registro de preguntas: el buscador no guarda las preguntas sin entender; el conjunto de
  prueba se escribió a mano (ver "Medición").
- Esquema JSON de la plantilla: el de `evaluar.py` (`esquema()`), con los valores cerrados del
  catálogo.
- Modelo concreto: el de `principal` en la marcha; sin medir todavía.
- Alta en Wicker: hecha (cliente `mapo`, nivel bajo).

## Medición (sesión 51, 2026-12-09)

**Conjunto de prueba.** El buscador no guarda las preguntas, así que se escribieron a mano:
102 en `mapo_core/tests/buscador_modelo/preguntas.jsonl`, cada una con su plantilla correcta,
por tipo: errores de dedo (15), sinónimos que el diccionario no tiene (20), otras formas de
preguntar (17), apodos de lugar (12), edad y minutos dichos de otro modo (12), preguntas que
no caben en ninguna plantilla (20) y varias condiciones (6). Están escritas pensando en lo
que el analizador fallaba, así que el resultado del analizador ampliado es optimista: se
ajustó a estas mismas preguntas.

**Evaluador.** `tests/buscador_modelo/evaluar.py` califica cada plantilla: bien, incompleta
(le faltan huecos, nada está mal) o mal (algún hueco con un valor equivocado). Lo más grave
es "completa y mal": Enter la resolvería sola con la respuesta a otra pregunta. El modelo
recibe el catálogo (rubros con sinónimos, sectores, municipios del estado) y su salida va
forzada por un esquema JSON con los valores cerrados; lo que no esté en el catálogo se
descarta, como haría Mapo. Corre en el contenedor de pruebas de `mapo_core` conectado a la
red `wicker`.

| | Bien | Incompleta | Mal | Completa y mal |
|---|---|---|---|---|
| Analizador de antes | 21 | 55 | 26 | 11 |
| Analizador ampliado (esta sesión) | 82 | 10 | 10 | 5 |

Lo que aprendimos antes de llegar al modelo:

- **Casi todo lo que fallaba era mecánico:** errores de dedo, cifras con letra ("a diez
  minutos"), apodos de lugar, palabras de intención que faltaban y unos cuantos sinónimos.
  Reglas deterministas lo resuelven sin tiempo de espera ni GPU (`buscador.md`, reglas del
  analizador).
- **El modelo no puede arreglar lo más grave.** Solo entra cuando el analizador deja huecos;
  una plantilla completa y mal ("cuánto cuesta la gasolina en Tlaquepaque" como el conteo
  de gasolineras) nunca le llega. Eso se arregla en el analizador: ya van de 11 a 5.
- **Con el analizador ampliado, al modelo le quedan 15 preguntas de 102** donde podría
  ayudar (10 incompletas y 5 mal sin completar), contra 81 con el de antes. Las que quedan
  son sinónimos de frase ("lugares para cortarse el pelo", "doctores de animales") y
  preguntas fuera de plantilla.

**Por qué no se midió el modelo.** Wicker da a un contenedor de Docker de Pixilate solo el
nivel bajo (la entrada 8064 lo es siempre), y el nivel bajo solo usa `principal`, que la
marcha decide (Bonsai 27B en alta, Qwen 35B-A3B en baja, nada en `ninguna`), y nunca carga un
modelo que no esté en la GPU. Durante la sesión `principal` no estaba cargado: todas las
llamadas dieron 503. Dos consecuencias para el diseño, ya medidas:

- En producción el modelo no estaría siempre: depende de la marcha y de lo cargado. El
  buscador debe seguir sin él (como dice "Dónde corre").
- No existe en llama-swap un modelo de 3 a 4 mil millones de parámetros; el que respondería
  es el de la marcha.

**Lo que falta.** Correr `evaluar.py` (las dos formas: analizador + modelo, y `--siempre`
para el modelo solo) cuando `principal` esté cargado, o con una llave de nivel medio solo
para medir. Con eso, decidir con la regla de "Cómo se decide si entra". Mapo ya es cliente
de Wicker (`mapo`, nivel bajo); la llave vive en el `.env` de la laptop y en
`~/.config/mapo-wicker.env` del WSL de Pixilate, nunca en el repo.
