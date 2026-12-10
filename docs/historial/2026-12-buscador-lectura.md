# Sesión 51: medir el buscador y ampliar el analizador (2026-12-09)

Primera mitad de la propuesta del modelo chico (`../producto/buscador-modelo.md`): medir antes
de construir.

- **Conjunto de prueba:** 102 preguntas escritas a mano con su plantilla correcta
  (`mapo_core/tests/buscador_modelo/preguntas.jsonl`) y un evaluador que califica bien,
  incompleta, mal y "completa y mal" (`evaluar.py`), con o sin modelo de Wicker.
- **Analizador ampliado** con lo que mostró la medición: errores de dedo con aviso, plural
  que admite singular, cifras con letra y horas, edades dichas de otro modo, más palabras de
  intención, preguntas fuera de plantilla que ya no se resuelven solas, "del gobierno" e
  "IMSS" como público y "zona metropolitana de X" que no es el municipio X. Diez sinónimos
  de rubro y siete apodos de lugar. La lectura del texto pasó a `buscador_lectura.py`. Reglas
  en `../producto/buscador.md`.
- **Resultado:** de 21 a 82 bien de 102; las completas y mal, de 11 a 5.
- **El modelo, descartado.** Mapo es cliente de Wicker (`mapo`, nivel bajo) y se midió con
  `principal` (Qwen3.6 35B-A3B): 88 bien contra 82, pero las completas y mal suben de 5 a 13
  y tarda 5.5 s de mediana (hasta 80 s). No entra. Detalle en
  `../producto/buscador-modelo.md`, "Medición".
