# Propuesta: un modelo chico que traduzca preguntas del buscador

Estado: propuesta aprobada el 2026-12-09 para una sesión propia; nada construido. El buscador
de hoy está en `buscador.md`.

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

## Lo que hay que resolver en la sesión

- Si el buscador guarda las preguntas sin entender (sin datos personales) o hay que escribir
  el conjunto de prueba a mano.
- El esquema JSON exacto de la plantilla, sacado del analizador actual.
- El modelo concreto en llama-swap y su gramática.
- El alta de Mapo como cliente de Wicker (skill `wicker`) y su variable en `.env`.
