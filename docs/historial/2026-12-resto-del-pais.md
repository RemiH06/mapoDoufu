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
