# Sesión 33: el resto del país

Hasta la sesión 32, Mapo tenía polígonos y censo de 10 estados; DENUE, accesibilidad a pie,
parecidos y precio estimado, solo de Jalisco. Esta sesión los lleva a los 32, paso por paso.
Antes de cada carga se mide cuánto crece la base y el respaldo: el receptor de la Pi corta
en 4 GiB y el respaldo del 2026-12-04 pesó 1.8 GB.

## 1. Municipios, AGEB y censo de los 22 estados (2026-12-04)

- Cargados en producción con el CLI de siempre, 7 minutos: 2,478 municipios, 64,808 AGEB
  urbanas y 72,056 filas de censo. La población de las 32 entidades suma 126,014,024, el
  total del Censo 2020. Detalle en `../fuentes/geo-censo.md`, "Los 32 estados".
- Medido antes: con 10 estados, las tres tablas pesaban 191 MB de una base de 16 GB; la
  carga suma unos 400 MB.
- ERA5 e INEGI climas se volvieron a correr, porque resumen por polígono de municipio al
  cargar: ahora cubren 2,510 zonas. Las demás fuentes cruzan los polígonos al consultar.
- La cobertura de municipios de Veracruz no es válida y se simplifica al leer.
- Pruebas recibió las mismas filas con `COPY` desde producción (sin rehacer la base, que
  borra las cuentas de capturas). `scripts/capturas/estados33.js` revisa `/perfil` de
  Juárez y Xalapa, la coropleta del censo en Juárez, los municipios de Veracruz y
  `/riesgos` de Juárez: sin errores ni desplazamiento lateral. Lo único que falta en esos
  perfiles son los minutos a pie (paso 3) y las cifras que la fuente da solo por estado.

## 2. DENUE de los 32 estados (2026-12-04)

- **Tope del respaldo:** el receptor de la Pi pasó de 4 a 6 GiB por respaldo (decisión de
  Remi). Con 7 respaldos son hasta 42 GiB, de 88 GB libres (`../despliegue.md`).
- **Carga:** `cli denue --estado NN` de los 32, edición 11_2026, en un contenedor aparte, 40
  minutos para 31 estados. Ninguna clase quedó sin rubro y no hubo borrados masivos.
  Quedaron 6,148,247 negocios. DENUE pasó de 289 MB a 2.9 GB y la base, de 17 a
  20 GB: menos de los 4 GB que se estimaron con Jalisco.
- **Error encontrado:** el Estado de México no tiene ZIP único en la descarga masiva;
  `denue_15_csv.zip` responde 200 con una página de "no encontrada". Viene en dos partes.
  `descargar_zip` ahora junta las partes y `leer_zip` lee un CSV por parte
  (`../fuentes/denue.md`). Con el archivo real: 821,567 negocios, que cuadra con los
  renglones de las dos partes. Se desplegó por `verde` (`655aabc`) y se cargó en 6 minutos.
- **Buscador:** abre en Jalisco y se elige otro estado en el membrete; ya no hay nada que
  lo limite a Jalisco. Capturas en pruebas (`scripts/capturas/estados33.js`, con DENUE de
  Chihuahua y del Estado de México copiado de producción): papelerías en Toluca (1,784,
  coropleta por AGEB) y farmacias en Juárez (586, en el plano y con su patrón).
- La primera revisión del lunes (2026-12-07) recarga los 32 una vez, porque la carga por
  CLI no deja huella; después solo los que cambien.
