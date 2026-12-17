# Sesión 62c: las 311 ciudades fuera de metrópoli (2026-12-17)

Calor, dosel, altura, sombra y 3D llegan a las localidades de 15 mil habitantes o más que no son parte
de una metrópoli: del 77 al 89 % de la gente que vive en AGEB urbanas. Son 248,080 manzanas más,
1,451,667 en total. Antes, las 92 metrópolis (`2026-12-metropolis-92.md`).

## Cómo se identifica una localidad

- Con su clave de INEGI de 9 dígitos (`040030001`, Ciudad del Carmen), en la misma columna `metropoli`
  de las tres tablas. No se confunde con la clave de una metrópoli, que lleva puntos (`04.1.01`).
- Cada localidad es un solo lugar de `lugares.csv`, al final de la lista para no mover a los 162 que ya
  estaban. Su gente es la de sus AGEB urbanas, y solo entran sus manzanas, no las de otra localidad
  que caiga en la caja.
- En `/mapa`, "ver cuáles" muestra las metrópolis y, aparte, las demás ciudades por estado
  (`GET /caminabilidad/metropolis` regresa `metropolis` y `localidades`, con su estado). Los textos
  dicen "ciudades ya medidas" en vez de "metrópolis ya medidas". Código en `a9307e7`.

## Cómo fue

- Las 311 se calcularon de corrido en Pixilate, en 9 horas (1.7 minutos cada una en promedio), sin GPU y
  con tope de 3 GB de memoria. Se había estimado el doble, contando una caja por localidad como en las
  metrópolis grandes.
- Una falla: Zapotlanejo, por un corte de red al bajar el dosel. Se relanzó sola y salió en un minuto.
- Las mismas versiones que la 62b: Overture `2026-11-18.0`, Open Buildings 2023, CHMv2 y Landsat de
  marzo a mayo de 2025.
- Respaldo de producción antes de cargar (2.9 GB). Los archivos anteriores quedan guardados para poder
  regresar.

## Validación

- Ninguna manzana repetida. Las 1,203,587 de las metrópolis salen idénticas en las tres tablas.
- En pruebas, Lagos de Moreno y Zapotlanejo en plano, 3D, sombra y `/perfil`, en escritorio y celular,
  sin errores. Lo que en esos municipios queda "sin dato" son sus localidades rurales.
- En producción, la lista de "ver cuáles" (92 metrópolis y 311 ciudades) y el calor de Ciudad del Carmen
  y Sombrerete. La portada responde en 0.4 s.
- Los tres mosaicos pasan de 2.4 a 3.0 GB; los CSV, de 289 a 335 MB.

## Lo que quedó sin dato

- **Temperatura:** Sombrerete casi entera (solo 0.1 % de las manzanas la trae) y Progreso, la mitad. Con
  menos de 80 %: Crucecita, Las Choapas, Agua Dulce, Villas de la Estancia y Zihuatanejo. Es el mismo
  hueco del producto del USGS que en Minatitlán.
- **Edificios:** Open Buildings ve menos de la mitad de la gente en Loma Bonita, Alvarado y
  Cosamaloapan.
- CHMv2 (copa) ve a más del 10 % de la gente en todas.

## Lo que sigue

Las localidades de menos de 15 mil habitantes: 766 de 5 a 15 mil (6.2 millones de personas) y 2,075
más chicas (5.1 millones). Con el tiempo medido, unas 23 y 60 horas. Por decidir.
