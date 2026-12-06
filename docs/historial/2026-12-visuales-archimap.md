# Sesión 34: visuales tomados de archiMap

Acordada el 2026-12-04, después de revisar archiMap (MassLabs): qué piezas visuales le sirven
a Mapo sin render con IA ni puntajes. Cerrada el 2026-12-06.

## 1. Altura de los edificios de Overture, medida primero

Lo primero, porque los edificios en 3D y la sombra de la sesión 35 dependen del mismo dato.
`scripts/ambiental/edificios_cobertura.py` contó en Pixilate, por celda de 0.1° y fuente,
cuántos de los 64.4 millones de edificios de México traen altura o pisos: 1.66 %, y sin Baja
California 0.36 %. El 79 % de los que la traen está en Tijuana (un import de OSM). Google y
Microsoft, que son 94 % de los edificios, casi nunca la traen. Cifras en
`../fuentes/edificios.md`, "Cobertura de altura en México".

**Decisión:** sin edificios en 3D por altura. La memoria de la VM de WSL se cuidó: DuckDB a
1.5 GB y 2 hilos, y las pruebas se levantaron hasta que terminó.

La asignación a estados se hizo contra la base de pruebas, no la de producción.

## 2. Vista explotada de la lámina

En el diálogo Descargar de `/mapa`: "En planta" o "Explotada". Detalle y por qué fotos por
hoja en vez de `fill-extrusion`, en `../producto/mapa-completo.md`, "Vista explotada".

- `lamina/foto.js` se partió: `conClon` (el plano fuera de pantalla), `copiar` (la foto en
  el cuadro en que se pinta) y, encima, `fotografiar` (en planta) y `fotografiarHojas`.
- `lamina/explotada.js` compone las hojas; `componer.js` las pone en el marco en vez del
  plano y quita escala y norte.
- `leerLeyendas` ahora da el id de cada acetato, para nombrar su hoja.
- **Bug encontrado en la primera captura:** la hoja "Marcas a mano" salía vacía (las capas
  de marcas existen aunque la sesión no tenga marcas). Toda hoja transparente se salta.
- Validado en `mapo-pruebas` con `scripts/capturas/explotada34.js`: Guadalajara con
  transporte, rezago y censo; carta y tabloide horizontal, claro y oscuro; PNG, SVG y PDF;
  volver a planta regresa el plano vivo. Sin errores en la página.

## 3. Ficha A4 de una zona

"Ficha A4" en `/perfil`: el perfil en una hoja para imprimir o guardar como PDF, con cada
dato con su nivel, lo que falta y las fuentes. Detalle en `../producto/perfil.md`, "Ficha
A4".

- Primer intento: reusar la portada del perfil. Duplicaba ids (`perfil-estimada`) y
  LiveView lo rechaza en pruebas; la ficha lleva sus propias cifras.
- `page.pdf` de Playwright dispara `afterprint`, que quita la copia: el PDF es la prueba, no
  una captura con medios de impresión.
- Validado con `scripts/capturas/ficha34.js`: Guadalajara, la colonia López Cotilla y la
  ZMG, cada una en una sola hoja A4; prueba de componente en
  `test/mapo_web/perfil_ficha_test.exs`.

## Lo que no se hizo

- **Exportación vectorial:** ya existía (SVG y PDF, sesión 29l); el plano en vectores queda
  como decisión en `steps.md`.
- **Estilos por equipo:** solo si un equipo lo pide.
