# Logística: flota mixta, depósitos, casetas y zonas de reparto (noviembre 2026)

## Sesión 29i (2026-11-26 a 28)

Antes, `/logistica` resolvía un VRP con un depósito y flota igual (capacidad), sin
ventanas en la interfaz ni costos. Pedido del bloque 29: parámetros de Gaiarda, qué
vehículos pueden llegar a cada parada, varios depósitos, zonas de reparto con capacidad
para estimar vehículos y alcance, y costos de gasolina y casetas. Remi eligió simular las
zonas con el VRP (no una fórmula continua) y las casetas como km de cuota más rango de
tarifa, con la ruta libre para comparar.

- [x] **Motor (`vrp.py`):** cada vehículo con su depósito (`RoutingIndexManager` con
      inicios y fines), jornada como tope del tramo de cada vehículo, tiempo de servicio,
      ventanas, vehículos permitidos por parada (`VehicleVar().SetValues`), paradas
      omitibles con costo mayor que cualquier ruta y costo fijo por vehículo para
      minimizar cuántos. Regresa minutos, carga y `omitidas`.
- [x] **Costos (`logistica.py`):** combustible por ruta con el precio de la CRE del
      estado del depósito, casetas cruzadas con su rango, km de cuota y la ruta sin
      cuotas; motivo de cada parada que no entró.
- [x] **Cliente OSRM:** matriz por bloques de filas (más de 100 puntos), `exclude=toll`
      y `ruta` con los tramos de cuota medidos intersección por intersección. Antes de
      escribirlo se comprobó contra el OSRM de producción: GDL a Colima, 190 km, 80 de
      cuota; GDL a CDMX, 558 km, 430 de cuota; dentro de la ciudad, 0. El demo público no
      da clases ni acepta `exclude`.
- [x] **Fuentes nuevas:** casetas ([../fuentes/casetas.md](../fuentes/casetas.md)) y
      combustible ([../fuentes/combustible.md](../fuentes/combustible.md)), con
      `cli casetas` y `cli combustible`.
- [x] **`POST /vrp/zona`:** sorteo de entregas por viviendas o negocios de un rubro, tres
      sorteos, rango de vehículos, km, jornada, atendidas, fuera de alcance y costos.
- [x] **Interfaz:** dos modos en la hoja, flota por grupos, ficha de parada con horario y
      tipos, sellos D1 a D5, costos por ruta y totales, "No entraron" con motivo; zona de
      reparto con el selector común y el primer sorteo en el plano.
- [x] Docs: [../producto/logistica.md](../producto/logistica.md).

### Errores reales que aparecieron

- **Las tarifas de Gaiarda eran viejas.** El TSV de datos.capufe.gob.mx (exportado en
  agosto de 2026) daba Palmillas a $89; la prensa del aumento de abril dice $113. Se cambió
  a leer el PDF de tarifas vigentes, y el TSV quedó solo como catálogo de claves. La fecha
  que guardaba era la de exportación, no la de vigencia: ahora cada tramo trae la suya.
- **Casetas de rampa contadas como pagadas.** Con 150 m de tolerancia, GDL, CDMX,
  Querétaro y vuelta cruzaba 41 casetas: las rampas de salida del sistema cerrado
  Maravatío-Zapotlanejo quedan a 55 a 121 m de la autopista. Medido en esa ruta, las
  troncales tienen un nodo a 0 m y Jorobas, a 15; se separó en "cruza" (25 m) y "cerca".
- **Una plaza partida en dos.** OSM corta el `toll=yes` en la plaza misma; Contepec y
  Ocotlán salían dos veces. Los tramos de cuota separados por menos de 1 km se juntan para
  el cruce (los km de cuota no cuentan el hueco), y el grupo hereda el nombre de la
  caseta con nombre aunque lo haya abierto una sin nombre.
- **Subcadenas.** "ACATLÁN" empataba con "Ahuacatlán" (Nayarit) y "Caseta de acceso" con
  Acceso a la Refinería. Ahora se comparan palabras completas y seguidas.
- **Overpass sin casetas en Jalisco.** El principal estaba saturado y un espejo regresó
  150 casetas en todo el país; del pbf salieron 1,734.
- **"$0" de casetas** cuando ninguna tenía tarifa: ahora dice cuántas no la tienen.
- **En celular,** la flota abierta llenaba la charola y el resultado de la zona quedaba
  debajo del formulario: la flota se pliega al calcular y tiene alto máximo, y el
  resultado va arriba.
- El PDF parte renglones por un punto de alto (tops de 84 y 85) y en "Julio 01 2023" el
  día parecía la primera tarifa; se agrupa por cercanía y la fecha llega hasta el año.

### Revisado

- `pytest` y `mix precommit` en verde; pruebas nuevas del motor (depósitos, tipos,
  jornada, omitidas, menos vehículos), del cliente OSRM (cuota por intersección, hueco,
  demo sin clases, bloques), del endpoint (motivos, combustible, casetas cruza y cerca,
  ruta libre, zona) y de los lectores (emparejamiento con los casos reales).
- En navegador (`scripts/capturas/logistica29i.js`, cuenta de dev
  `logistica29i@mapo.test`), contra el OSRM de producción por un túnel temporal:
  escritorio en claro y oscuro, y celular. Acostado no terminó (tiempo agotado con el
  disco de Aerilate lleno).

### Celular acostado (2026-11-29)

Ya en el entorno de pruebas de Pixilate, la captura acostado (844×390) mostró que la hoja
quedaba debajo de la cabecera y, con la flota abierta, "Calcular rutas" se iba fuera sin
poder llegar a él: la hoja no se desplazaba y la flota y la lista se repartían menos de
300 px. Ahora la hoja de logística (`.hoja.logistica`, para no mover Riesgos ni Servicios,
que comparten `.hoja`) empieza debajo de la cabecera, se desplaza entera y el pie con el
botón queda pegado abajo. Escape cierra la ficha de la parada. Revisado en celular y
acostado, claro y oscuro, en los dos modos.
