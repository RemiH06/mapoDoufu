# Logística

`/logistica` (sesión 29i) tiene dos modos en la misma hoja: rutas de reparto entre
paradas puestas a mano y la simulación de una zona de reparto. Los dos usan el mismo
motor (`mapo_core/src/mapo_core/vrp.py`, OR-Tools) y el mismo cálculo de costos
(`logistica.py`). Ningún modo junta todo en un puntaje: km, minutos, combustible y
casetas se dicen por separado, y lo que no se sabe se dice.

## Paradas

- Un clic en el plano pone una parada; la primera es el depósito 1. "Volverla depósito"
  en la ficha de una parada agrega otro depósito (hasta 5, D1 a D5); "Que sea parada" lo
  regresa. Quitar el único depósito vuelve depósito a la siguiente parada.
- **Flota por grupos:** tipo, cuántos, capacidad de cada uno, rendimiento (km por litro) y
  de qué depósito salen. Hasta 10 vehículos (letras A a J). Un depósito sin vehículos no
  se manda al cálculo (sería una entrega más).
- **Tipos de vehículo** (valores de partida, que cada quien cambia):

  | Tipo | Clase de caseta | Combustible | Capacidad | km/L |
  |---|---|---|---|---|
  | Moto | motocicleta | regular | 10 | 30 |
  | Auto | automóvil | regular | 30 | 13 |
  | Camioneta | automóvil (rodada sencilla) | regular | 100 | 8 |
  | Camión de 2 ejes | camión 2 ejes | diésel | 400 | 5 |
  | Camión de 3 ejes | camión 3 ejes | diésel | 800 | 3.5 |

- **Opciones:** jornada (de 4 a 12 h o sin límite), minutos en cada parada y evitar
  autopistas de cuota.
- **En la ficha de cada parada:** demanda, horario en que recibe (de, a) y qué tipos de la
  flota pueden llegar (un centro sin camiones, una calle donde solo entra la moto). Con
  OR-Tools es `VehicleVar(i).SetValues(...)`.
- **Lo que no cabe no tira el cálculo:** cada parada es omitible con un costo mayor que
  cualquier ruta, así que solo se deja cuando de verdad no entra. Sale en "No entraron"
  con su motivo: ningún vehículo de la flota puede llegar, su demanda no cabe en ninguno
  que pueda, ir, atenderla y volver pasa de la jornada, o no cupo con las demás (falta
  flota o jornada).
- **Cada ruta dice** km, duración (manejo, servicio y espera), carga, combustible, casetas,
  km de cuota y, si usa cuota, la misma ruta sin cuotas con la diferencia en km y minutos
  de manejo. Abajo, los totales.

## Zona de reparto

Para "¿cuántos vehículos necesito para repartir aquí?". Se elige una zona con el
selector común ([zona.md](zona.md), hasta 5,000 km²), se toca el plano donde está el
depósito y se dicen las entregas al día, cómo se reparten, el vehículo, cuántos como
máximo, la jornada y los minutos por entrega.

- Las entregas se sortean (`logistica.sortear`): con **viviendas**, cada una cae en una
  AGEB con probabilidad proporcional a sus viviendas habitadas del Censo 2020 y en un
  punto al azar dentro de ella (recortada a la zona si es un dibujo, colonia o círculo);
  con **negocios de un rubro**, son negocios reales de DENUE del rubro (mismo
  reconocimiento de palabras que el buscador), sin repetir.
- Se resuelve el VRP minimizando primero los vehículos (un vehículo de más cuesta como
  10,000 km) y luego los km. Se repite con tres sorteos (semillas 0, 1 y 2, así que el
  mismo pedido da lo mismo); el resultado es el rango entre sorteos, nunca un promedio.
- **Fuera de alcance:** entregas que ni solas caben en la jornada (ir, entregar y volver).
  Las demás que no se atendieron son por falta de flota o de jornada, y se dice.
- El plano muestra el primer sorteo: las entregas con la tinta de su vehículo, huecas las
  que no entraron, y las rutas.
- Hasta 150 entregas y 40 vehículos. La matriz de OSRM se pide por bloques de filas
  (`osrm-routed` acepta 10,000 celdas por llamada).

Medido en dev contra el OSRM de producción (2026-11-26):

| Caso | Resultado | Tiempo |
|---|---|---|
| Guadalajara, 80 entregas por viviendas, camionetas de 30, 8 h, 8 min por entrega | 3 vehículos en los 3 sorteos, de 182 a 196 km | 19 s |
| ZMG, 60 entregas, camionetas de 25, 8 h, 5 min | 3 vehículos, de 314 a 330 km, gasolina de $945 a $995 | 20 s |
| ZMG, 40 farmacias de DENUE, hasta 5 motos, 90 min | 5 motos; se atienden 23 o 24, de 1 a 4 fuera de alcance, el resto por falta de flota | 23 s |

## Enlace, guardar y combinar (sesión 59d)

El plan va en el enlace (`citar.md`) y "Guardar en mapa" lo guarda con un nombre
([mapas-guardados.md](mapas-guardados.md)): paradas con su demanda, horario y quién puede
llegar, flota y opciones; en la zona de reparto, la zona, el depósito y el formulario. No se
guardan las rutas: `rutas=1` dice que estaba calculado y al abrirlo se calcula otra vez, con los
precios del día. Mientras calcula, el botón dice "Cancelar" y deja todo como estaba.

Dos hojas de ruta guardadas se combinan en `/mapas/combinar`, de dos maneras:

- **Ver juntos** (`/logistica/juntos`): cada plan se calcula por su cuenta, con su flota, y se
  dibujan en el mismo plano, uno por color, aunque sean de ciudades distintas. Hasta 5 planes;
  se calculan uno tras otro y se puede cancelar.
- **Recalcular juntos:** un solo plan con las paradas, los depósitos y las flotas de los dos. Si
  las opciones difieren (jornada, minutos, cuotas), se pregunta cuáles quedan. Solo si cabe en
  los topes de la hoja (50 paradas, 5 depósitos, 10 vehículos); si no, se dice cuál se pasa. Con
  los depósitos a más de 80 km se avisa que casi nunca se gana algo: cada vehículo sale y vuelve
  a su depósito.

Una zona de reparto se guarda, pero no se combina.

**Cuánto tarda** (pruebas contra el OSRM de producción, 2026-12-13). El buscador de rutas tiene un tope
de 5 s; lo demás es la matriz y el trazo:

| Paradas, con 9 vehículos | En una ciudad | Entre tres ciudades |
|---|---|---|
| 15 | 5.7 s | 9.6 s |
| 50 | 6.0 s | 14.0 s |
| 100 | 6.8 s | 10.7 s |
| 150 | 7.7 s | 9.8 s |

Recalcular juntos no es lento; su límite es que cambia la respuesta. Dos planes de Guadalajara y
Zapopan, de 52.6 y 30.4 km (83.0), quedan en 72.2 km con un solo vehículo.

## Costos

- **Combustible:** km de la ruta entre el rendimiento, por la mediana del litro en el
  estado del depósito (CRE, [../fuentes/combustible.md](../fuentes/combustible.md)); el
  rango sale de los cuartiles 25 y 75. Sin rendimiento no hay costo (no se inventa uno).
  `precio_litro` en la API deja dar el precio propio.
- **Casetas:** OSRM no sabe precios, pero cada intersección de su ruta trae las clases del
  camino que sale de ella, y `toll` marca las vías `toll=yes` de OSM. Con eso se miden los
  km de cuota y se cruzan los tramos de cuota con las casetas de OSM; la tarifa es la de
  CAPUFE si la caseta se emparejó con una plaza
  ([../fuentes/casetas.md](../fuentes/casetas.md)):
  - Una plaza **cruza** si una de sus casetas queda a 25 m o menos de la ruta (la ruta va
    por uno de sus carriles); de 25 a 150 m es **cerca**: casi siempre la de una rampa de
    salida, que no se paga sin salir. El mínimo suma solo las que cruza; el máximo,
    también las cercanas.
  - Una plaza cobra según el tramo pagado (directo o intermedio), así que su tarifa es la
    menor y la mayor de sus tramos para la clase del vehículo.
  - Las que no tienen tarifa abierta (concesionarias que no son CAPUFE, o casetas sin
    nombre en OSM) se cuentan aparte: "6 casetas sin tarifa abierta". Nunca "$0".
  - Ir y volver por la misma autopista son dos pasadas y dos pagos.
- **Sin cuotas:** la misma ruta en el mismo orden con `exclude=toll`. Con "Evitar
  autopistas de cuota", la matriz y las rutas ya salen sin cuotas.

Ejemplo (2026-11-28): GDL, CDMX, Querétaro y vuelta en camioneta, 1,114 km, 717 km en
cuota: casetas de $647 a $906 con tarifa, 19 sin tarifa abierta y 12 cerca de la ruta.
GDL a Colima y vuelta: 411 km, 148 km de cuota, 6 casetas, ninguna con nombre en OSM;
sin cuotas serían 483 km y 1 h 38 min más de manejo.

## Límites

- Sin OSRM propio (el demo público), no hay clases ni `exclude`: los km de cuota salen
  `null`, no cero, y no hay casetas ni ruta libre.
- Tiempo por carretera de OSRM, sin tráfico. La jornada no cuenta descansos ni carga en el
  depósito.
- La autopista Guadalajara-Colima (Fideicomiso 358): sus casetas no tienen nombre en OSM y
  tres plazas se pusieron por lugar (Acatlán, Sayula troncal, San Marcos;
  `../fuentes/casetas.md`). GDL a Colima y vuelta cobra Acatlán y Sayula troncal ($428 en
  auto) y deja 2 casetas sin tarifa abierta, las del km 38.6, que no se sabe de qué plaza
  son.
- Concesionarias como La Joya, Zapotlanejo, Ocotlán o Tepatitlán no publican tarifas
  abiertas.
- La simulación reparte en puntos; un negocio que pide 3 entregas cuenta como una.
