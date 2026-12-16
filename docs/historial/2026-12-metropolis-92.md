# Sesión 62b: las 92 metrópolis (2026-12-16)

Calor, dosel, altura, sombra y 3D pasan de 23 a las 92 metrópolis del país: del 56 al 77 % de la gente
que vive en AGEB urbanas, 1,203,587 manzanas. Cómo se preparó la cadena, en
`2026-12-pais-al-detalle.md`.

## Cómo fue

- Las 69 se calcularon de corrido en Pixilate, 139 lugares en 8.8 horas, sin fallas ni pasar de 3 GB de
  memoria. El plan eran tres tandas; con ese tiempo cupieron en una noche.
- Todas con las mismas versiones: Overture `2026-11-18.0`, Open Buildings 2023, CHMv2 y Landsat de marzo
  a mayo de 2025.
- Respaldo antes de cargar. Los archivos anteriores quedan guardados para poder regresar.

## Validación

- Ninguna manzana repetida. Las 779,020 que ya estaban calculadas salen idénticas en las tres tablas.
- Dos lugares (Tianguistenco y una localidad de Minatitlán) no traen mosaico de edificios propio: sus
  cajas caen dentro de las de Toluca y Coatzacoalcos, que ya los tienen.
- En producción: Acapulco, Veracruz, Zacatecas y Guadalajara, sin errores. Abrir Guadalajara con un
  acetato por manzana tarda de 3.3 a 3.9 s (antes de cargar, de 4.1 a 6): no es más lento.
- Las tres tablas pesan 896 MB y los tres mosaicos, 2.4 GB.

## Lo que quedó sin dato

- **Temperatura en Minatitlán (48 % de las manzanas) y Coatzacoalcos (24 %).** No son nubes: aun en las
  fechas despejadas, el USGS no publica la temperatura en el 72 % del centro de Minatitlán ni en el 19 %
  del de Coatzacoalcos.
- Temperatura en Acapulco (17 %) y Playa del Carmen (14 %); copa en Atitalaquia (13 %) y Playa del
  Carmen (10 %).

## Las 69, en corto

Medianas por manzana, salvo la copa, que es la media de la banqueta bajo copa. La sombra es la de todo
junto, en diciembre a las 9 h. "Sin dato" es la parte de las manzanas que no lo trae.

| Metrópoli | Manzanas | Temperatura (°C) | Sin dato | Copa | Sin dato | Altura | Sombra |
|---|---|---|---|---|---|---|---|
| Acapulco | 18,703 | 42.7 | 16.8 % | 29.4 % | 9.1 % | 4.5 m | 60.0 % |
| Veracruz | 16,089 | 44.8 | 7.6 % | 11.6 % | 3.9 % | 4.5 m | 30.5 % |
| Oaxaca | 15,745 | 39.3 | 3.5 % | 9.3 % | 0.8 % | 4.0 m | 27.5 % |
| Pachuca | 15,641 | 40.2 | 7.1 % | 2.1 % | 1.3 % | 4.5 m | 20.0 % |
| Tampico | 15,197 | 39.3 | 4.6 % | 14.4 % | 1.1 % | 3.9 m | 46.2 % |
| Reynosa | 15,005 | 36.3 | 1.7 % | 10.2 % | 0.1 % | 3.7 m | 39.0 % |
| Tuxtla Gutiérrez | 13,930 | 42.1 | 3.9 % | 14.8 % | 2.0 % | 4.1 m | 32.0 % |
| Durango | 13,014 | 40.8 | 3.3 % | 3.3 % | 1.0 % | 4.2 m | 34.5 % |
| Celaya | 11,433 | 42.4 | 7.2 % | 5.0 % | 3.7 % | 4.1 m | 29.9 % |
| Xalapa | 11,205 | 39.2 | 9.8 % | 12.6 % | 6.6 % | 4.8 m | 38.9 % |
| Tlaxcala-Apizaco | 11,184 | 38.9 | 3.3 % | 9.7 % | 1.8 % | 4.2 m | 24.3 % |
| Puerto Vallarta | 9,917 | 41.7 | 3.7 % | 17.1 % | 1.0 % | 4.8 m | 55.1 % |
| Zacatecas-Guadalupe | 9,728 | 39.0 | 5.8 % | 3.2 % | 2.4 % | 4.8 m | 34.1 % |
| Matamoros | 9,668 | 34.8 | 1.3 % | 9.4 % | 2.6 % | 3.5 m | 35.2 % |
| Mazatlán | 9,545 | 40.0 | 4.2 % | 8.7 % | 1.4 % | 4.3 m | 25.3 % |
| Ensenada | 8,858 | 33.9 | 4.2 % | 2.6 % | 3.1 % | 3.8 m | 14.4 % |
| Los Mochis | 8,399 | 40.8 | 1.2 % | 15.8 % | 0.3 % | 3.8 m | 32.8 % |
| Los Cabos | 8,298 | 39.4 | 7.7 % | 3.8 % | 1.6 % | 4.1 m | 14.4 % |
| Tepic | 8,288 | 44.7 | 2.6 % | 5.0 % | 1.4 % | 4.2 m | 20.7 % |
| Nuevo Laredo | 8,127 | 38.0 | 0.9 % | 8.2 % | 0.0 % | 3.7 m | 39.3 % |
| Cuautla | 8,014 | 43.8 | 7.0 % | 8.8 % | 0.8 % | 3.9 m | 29.0 % |
| Monclova-Frontera | 7,889 | 39.5 | 0.9 % | 6.7 % | 0.0 % | 3.7 m | 32.3 % |
| Irapuato | 7,816 | 40.7 | 4.5 % | 5.7 % | 2.5 % | 4.2 m | 33.3 % |
| La Paz | 7,661 | 41.5 | 5.1 % | 5.5 % | 4.0 % | 3.8 m | 17.6 % |
| Colima-Villa de Álvarez | 7,361 | 45.1 | 1.3 % | 20.7 % | 0.1 % | 4.2 m | 54.5 % |
| Ciudad Obregón | 7,147 | 43.4 | 3.2 % | 9.0 % | 0.0 % | 3.7 m | 25.0 % |
| Ciudad Victoria | 6,710 | 37.6 | 2.4 % | 17.4 % | 0.9 % | 4.1 m | 48.3 % |
| Chilpancingo | 6,594 | 38.7 | 4.6 % | 12.1 % | 0.8 % | 4.0 m | 35.7 % |
| Tapachula | 6,527 | 42.4 | 3.0 % | 21.0 % | 0.7 % | 4.4 m | 41.1 % |
| Orizaba | 6,424 | 39.5 | 2.5 % | 12.5 % | 0.2 % | 4.6 m | 34.5 % |
| Guaymas | 6,327 | 43.5 | 3.4 % | 7.2 % | 0.1 % | 3.8 m | 22.2 % |
| Tulancingo | 6,143 | 40.9 | 2.5 % | 4.6 % | 0.3 % | 4.1 m | 20.1 % |
| Coatzacoalcos | 6,092 | 41.8 | 24.4 % | 13.5 % | 2.1 % | 4.0 m | 26.0 % |
| Tehuacán | 5,885 | 40.5 | 3.1 % | 6.3 % | 0.1 % | 4.0 m | 23.2 % |
| Poza Rica | 5,741 | 42.4 | 3.7 % | 25.1 % | 1.5 % | 4.1 m | 46.8 % |
| Córdoba | 5,572 | 41.1 | 3.1 % | 13.7 % | 1.4 % | 4.5 m | 36.6 % |
| Piedras Negras | 5,472 | 38.1 | 1.0 % | 14.6 % | 0.0 % | 3.5 m | 45.5 % |
| Lázaro Cárdenas | 5,436 | 45.1 | 7.3 % | 27.3 % | 1.2 % | 4.4 m | 60.3 % |
| Playa del Carmen | 5,385 | 40.5 | 14.3 % | 33.9 % | 10.4 % | 4.6 m | 48.8 % |
| Uruapan | 5,224 | 39.3 | 2.6 % | 9.5 % | 0.0 % | 4.6 m | 39.4 % |
| Delicias | 5,135 | 41.8 | 1.4 % | 2.9 % | 0.0 % | 4.0 m | 33.5 % |
| Minatitlán | 4,633 | 40.3 | 47.9 % | 18.8 % | 0.9 % | 3.7 m | 38.2 % |
| Zamora | 4,494 | 43.1 | 2.8 % | 5.8 % | 0.3 % | 4.4 m | 33.3 % |
| San Martín Texmelucan | 4,322 | 39.7 | 2.9 % | 6.3 % | 0.1 % | 4.2 m | 23.5 % |
| Sabinas | 4,027 | 39.5 | 1.1 % | 9.9 % | 0.0 % | 3.4 m | 35.1 % |
| Chetumal | 4,022 | 41.3 | 0.9 % | 16.8 % | 0.0 % | 3.5 m | 43.8 % |
| Guanajuato | 3,914 | 39.5 | 11.6 % | 11.4 % | 5.9 % | 5.0 m | 41.3 % |
| Silao | 3,842 | 43.1 | 2.0 % | 8.0 % | 0.0 % | 4.0 m | 30.7 % |
| Nogales | 3,740 | 36.2 | 4.8 % | 7.8 % | 0.1 % | 4.3 m | 36.8 % |
| La Piedad-Pénjamo | 3,331 | 41.4 | 1.3 % | 5.1 % | 0.0 % | 4.2 m | 26.7 % |
| Juchitán | 3,152 | 44.5 | 3.5 % | 17.8 % | 0.1 % | 3.5 m | 33.3 % |
| Caborca | 3,120 | 44.9 | 1.4 % | 4.6 % | 0.0 % | 3.4 m | 20.9 % |
| Hidalgo del Parral | 2,992 | 38.3 | 5.0 % | 4.3 % | 0.1 % | 4.4 m | 53.4 % |
| Tecomán | 2,900 | 44.6 | 1.6 % | 23.6 % | 0.0 % | 3.7 m | 54.3 % |
| Ocotlán | 2,779 | 43.3 | 1.2 % | 7.5 % | 0.0 % | 4.3 m | 33.7 % |
| Matehuala | 2,563 | 38.6 | 1.2 % | 8.3 % | 0.0 % | 3.8 m | 33.3 % |
| Salina Cruz | 2,462 | 44.8 | 3.4 % | 11.4 % | 0.2 % | 4.0 m | 27.4 % |
| Sahuayo | 2,430 | 42.0 | 1.3 % | 8.6 % | 0.0 % | 4.5 m | 29.1 % |
| Moroleón-Uriangato | 2,417 | 41.5 | 1.9 % | 7.8 % | 0.5 % | 4.4 m | 37.7 % |
| Tehuantepec | 2,128 | 46.6 | 3.2 % | 13.2 % | 0.1 % | 3.7 m | 28.6 % |
| Rioverde | 1,845 | 38.3 | 1.5 % | 15.8 % | 0.1 % | 3.9 m | 43.1 % |
| Acayucan | 1,790 | 40.7 | 1.3 % | 15.1 % | 5.3 % | 3.8 m | 32.5 % |
| Tianguistenco | 1,605 | 38.4 | 1.4 % | 6.5 % | 0.1 % | 4.4 m | 23.8 % |
| Huauchinango | 1,483 | 36.8 | 2.8 % | 15.4 % | 0.3 % | 4.9 m | 44.0 % |
| Valladolid | 1,450 | 38.2 | 2.5 % | 31.7 % | 1.5 % | 3.2 m | 48.7 % |
| Teziutlán | 1,384 | 36.3 | 2.8 % | 14.9 % | 0.0 % | 4.9 m | 42.8 % |
| Huamantla | 1,359 | 40.9 | 0.4 % | 2.9 % | 0.0 % | 3.9 m | 9.1 % |
| Ozumba | 1,075 | 37.7 | 0.2 % | 20.6 % | 0.1 % | 3.7 m | 32.6 % |
| Atitalaquia | 834 | 39.8 | 1.0 % | 9.8 % | 12.7 % | 4.1 m | 29.9 % |
