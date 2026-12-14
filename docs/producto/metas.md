# Metas guiadas

Acetato "Meta" de `/mapa` (sesión 29m). Una meta es una pregunta de alguien que
no sabe armar capas ("dónde contrato para mi restaurante"): la plantilla arma
los criterios, los evalúa en cada lugar de la zona y pone los acetatos que la
explican. Historial en `../historial/2026-11-metas.md`.

## Reglas

- **Cada criterio por separado.** Cada lugar sale con sí, no o sin dato en cada
  criterio, y cada criterio dice cuántos lugares y cuánta gente lo cumplen, no
  lo cumplen o no tienen el dato. Nunca un puntaje ni "cumple 3 de 5".
- **La intersección la arma quien consulta.** Cada criterio se prende y se
  apaga; el plano rellena los lugares que cumplen todos los prendidos y marca
  con borde punteado los que no fallan ninguno pero les falta un dato. Esos se
  cuentan aparte: "no se sabe", nunca "no".
- **Los umbrales se ven.** Vacío en un criterio del censo o de densidad es "lo
  de la zona entera" (la suma de sus lugares, no el promedio de los
  porcentajes), y el texto del criterio dice el número que se usó.
- **Un criterio resaltado** dibuja con tinta de texto los lugares que lo
  cumplen, para ver en qué falla un lugar sin apagar los demás.

## Lugares

Los mismos de `/accesibilidad` y `/riesgos`: cada AGEB urbano con censo cuyo
punto de dentro cae en la zona y, donde no hay AGEB, el punto de la localidad
del ITER. Hasta 5,000 km² por zona. La ZMG son 2,455 lugares y tarda unos 3 s.

## Tipos de criterio

| Tipo | Qué mide | Sin dato cuando |
|---|---|---|
| `censo` | Una proporción del censo por AGEB o del ITER por localidad (tabla abajo) | INEGI reserva el valor (`*`) o el denominador es cero |
| `densidad` | Personas por km² del AGEB | Es una localidad sin AGEB (el censo no le da área) |
| `servicio` | Minutos a pie o en auto al servicio más cercano, los ya calculados de `/accesibilidad` | El estado no está calculado, la escuela es de una localidad (solo AGEB) o la parada está en un municipio sin GTFS |
| `alcance` | Minutos en auto por calle (OSRM, sin tráfico) desde el punto que se elige, o kilómetros en línea recta | OSRM no responde (el criterio entero queda sin dato y lo dice) |
| `riesgo` | Si hay algún peligro a N m (sitio de agua en rojo, descarga con permiso, RETC, foco de calor del último año), los mismos puntos que cuenta `/riesgos` | Nunca |
| `competencia` | Negocios de DENUE del giro a 1 km, también los del otro lado del límite de la zona | Nunca; si al otro lado hay un estado sin DENUE, se avisa |
| `gente` | Cuánta gente (u hogares, o viviendas con auto) hay en el AGEB o la localidad: el criterio del censo de las zonas candidatas. Solo en un cruce | INEGI reserva el valor |
| `calle` | Cómo es la calle del AGEB (tabla abajo, `metas_calle.py`) | Es una localidad sin AGEB, o hay dato en menos de la mitad del AGEB |
| `giro` | Minutos en auto al negocio más cercano del giro, los mismos de las zonas candidatas (`buscador.md`). Solo en un cruce | Es una localidad sin AGEB, no tiene ruta o no hay ninguno en el estado |

El alcance en auto no le pregunta a OSRM por lo que en línea recta ya queda más
lejos de lo que se recorre a 110 km/h en esos minutos: queda "no" (o "sí" si el
criterio es "más de"), sin minutos.

Los indicadores de `calle` son los mismos que pinta "Calle a pie" por manzana
(`caminabilidad.md`):

| Clave | Qué mide | Dónde hay |
|---|---|---|
| `alumbrado_calle` | Metros de calle con alumbrado entre los metros con dato | Entorno urbano del censo |
| `banqueta_metros` | Metros de frente con banqueta entre los metros con dato | Entorno urbano del censo |
| `dosel` | Mediana de sus manzanas: parte de la calle bajo copa | 23 metrópolis |
| `temperatura` | Mediana de sus manzanas: calor del suelo en días despejados, no el del aire | 23 metrópolis |

Los dos primeros suman metros en vez de promediar porcentajes: una manzana de 40 m no pesa
lo mismo que una de 400. Con menos de la mitad del AGEB medida la cifra sería de unas cuantas
manzanas, y queda sin dato.

Proporciones del censo (`metas.PROPORCIONES`):

| Clave | Numerador / denominador |
|---|---|
| `p_18a24` | P_18A24 / POBTOT |
| `p_0a5` | (P_0A2 + P_3A5) / POBTOT; sin dato si INEGI reserva cualquiera de las dos |
| `p_60ymas` | P_60YMAS / POBTOT |
| `pcon_disc` | PCON_DISC / POBTOT |
| `psinder` | PSINDER / POBTOT |
| `pdesocup` | PDESOCUP / PEA |
| `pocupada` | POCUPADA / P_12YMAS |
| `sin_auto` | 100 − VPH_AUTOM / TVIVPARHAB |
| `sin_agua` | VPH_AGUAFV / TVIVPARHAB |

## Plantillas

En `mapo/lib/mapo_web/metas/plantillas.ex`; qué se hace con ellas, en `metas.ex`. Cada criterio tiene un solo valor editable.

| Plantilla | Pide | Criterios (omisión) | Acetatos que pone |
|---|---|---|---|
| Contratar para un restaurante | El punto del restaurante | ≤ 30 min en auto del restaurante; ≤ 10 min a pie a una parada con paso frecuente; % de 18 a 24, % de desocupados y % de viviendas sin auto ≥ los de la zona | Transporte público; alcance en auto desde el punto |
| Abrir una sucursal | El giro; la sucursal actual, si hay | Densidad ≥ la de la zona; ≤ 5 negocios del giro a 1 km; % que trabaja ≥ el de la zona; > 15 min en auto de la sucursal actual (solo con punto) | Área por negocio del giro; alcance desde la sucursal actual |
| Brechas de servicios | Nada | > 30 min a pie a un centro de salud; > 20 a una primaria pública; > 30 a un supermercado; % sin afiliación ≥ el de la zona | Servicios: centro de salud a pie |
| Gente cerca de un peligro | Nada | A 1,000 m o menos de un peligro de puntos; > 20 min en auto a un hospital público; % de 60 o más y % con discapacidad ≥ los de la zona; > 15 min a pie a una primaria pública | Riesgos; Servicios: hospital en auto |
| Transporte frecuente contra densidad | Nada | Densidad ≥ la de la zona; > 10 min a pie a una parada frecuente; % sin auto ≥ el de la zona | Transporte público; Servicios: parada frecuente |
| Vivir sin auto | Nada | ≤ 15 min a pie a un supermercado; ≤ 15 a una primaria pública; ≤ 20 a un centro de salud; ≤ 10 a una parada frecuente | Transporte público; Servicios: supermercado a pie |
| Dónde plantar árboles | Nada | % de la calle bajo copa ≤ el de la zona; calor del suelo, densidad y % de 60 o más ≥ los de la zona | Ninguno |
| Abrir una guardería | Nada | % de 0 a 5 años, % que trabaja y densidad ≥ los de la zona; ≤ 2 guarderías a 1 km | Área por negocio de guardería |
| Calle de noche | Nada | % de la calle con alumbrado y % del frente con banqueta ≤ los de la zona; ≤ 10 min a pie a una parada frecuente; densidad ≥ la de la zona | Transporte público |

El buscador reconoce la pregunta que es de una meta y la abre ya llena (`buscador.md`,
"Preguntas que son de una meta").

**El cruce de dos mapas** (`mapas-guardados.md`) usa el mismo acetato con los criterios de los
dos, hasta 12. No está en la lista de metas ni se editan sus valores: se cambian en su mapa y se
vuelve a cruzar. En `gente` y `giro`, vacío es la mediana de los AGEB de la zona, como en el
buscador.

## Límites que dice cada plantilla

- **Restaurante:** el camión es la distancia a pie de casa a una parada con
  paso frecuente, no el viaje puerta a puerta: Mapo todavía no calcula viajes en
  transporte público (sin r5 ni OpenTripPlanner, sesión 27).
- **Sucursal:** la competencia es la de DENUE; lo informal y lo que abrió
  después de su corte no sale.
- **Brechas:** DENUE casi no registra escuelas del campo; la primaria solo se
  calcula desde los AGEB urbanos (`accesibilidad.md`).
- **Peligros:** el padrón de refugios temporales no está en Mapo; la primaria
  pública más cercana es solo una aproximación. Cercanía no dice causa.
- **Transporte:** solo en los municipios con GTFS.
- **Vivir sin auto:** son minutos por la calle, sin contar cómo está la banqueta ni la sombra.
- **Árboles:** solo en las 23 metrópolis con copa y calor. No dice si en la banqueta cabe un
  árbol, si hay agua para regarlo ni qué especie conviene.
- **Guardería:** las de DENUE, públicas y privadas, sin cupo. El censo cuenta a la niñez donde
  vive, y mucha gente la deja cerca de su trabajo.
- **Noche:** el alumbrado es el que vio el censo en 2020, no si la luminaria prende. No mide
  seguridad: los delitos solo se publican por municipio.

## Enlace y cita

La URL guarda `meta` (la plantilla), `meta_val` (`id:valor` separados por coma;
vacío es "lo de la zona"), `meta_giro`, `meta_punto` (`lat,lon`) y `meta_fuera`
(los criterios apagados). Todo pasa por `Metas.normalizar/4`: un valor fuera de
rango o un punto fuera de México ignora la meta entera. Los acetatos de apoyo
van con sus propios parámetros (`citar.md`), así que al abrir un enlace no se
vuelven a poner.

"Cómo citar" trae el censo (la gente de todos los criterios) y la fuente
original de cada criterio prendido: CLUES o DENUE de los destinos, el GTFS de
cada productor, OSM como red, y la fuente de cada peligro. El mapa completo lleva
la suma, los criterios prendidos y la nota de límites de la plantilla.

## Pruebas

`mapo_core/tests/test_metas.py` (validación, reservados, umbral de la zona,
densidad, conteo por radio, alcance sin OSRM y una zona de punta a punta) y
`mapo/test/mapo_web/live/mapa_live/meta_test.exs` (plantillas, URL,
intersección, flujo en `/mapa`). Contra otro camino en la ZMG: la gente a 10 min
a pie de una parada frecuente es la misma que da la curva de `/accesibilidad`
(4,637,841), y el 12.2 % de 18 a 24 años coincide con la suma directa en SQL
(12.18 % solo AGEB). Capturas: `scripts/capturas/metas29m.js` y, de las
cuatro de la sesión 60, `scripts/capturas/buscador60.js <corrida> metas`.
