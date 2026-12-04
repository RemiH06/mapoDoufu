# Casetas de cobro

Para el costo de casetas de `/logistica` (sesión 29i, [../producto/logistica.md](../producto/logistica.md)).
Junta dos fuentes que no se conocen: las tarifas de CAPUFE (precio, sin lugar) y las
casetas de OpenStreetMap (lugar, sin precio). Código: `mapo_core/src/mapo_core/casetas.py`.

## Tarifas: PDF de CAPUFE

- **Fuente:** "Tarifas vigentes 2026" de Caminos y Puentes Federales, en su portal de
  transparencia: `https://pot.capufe.mx/gobmx/transparencia/Doc/TransparenciaF/Tarifas/Vigentes/2026/Tarifas-vigentes-2026.pdf`.
  Se baja sin problema con `curl`. Pesos con IVA, por clase (motos, autos, autobuses de 2
  a 4 ejes, camiones de 2 a 9 ejes y ejes excedentes) y con la fecha en que entró en vigor.
- **Qué trae:** red FONADIN, Fideicomiso 358 (Guadalajara-Colima: Acatlán, Sayula
  troncal y remota, San Marcos), la red concesionada que opera CAPUFE y los puentes
  nacionales. FONADIN y el 358 rigen desde el 13 de abril de 2026; puentes y concesionada,
  desde el 1 de julio de 2023.
- **Lectura:** `scripts/casetas/tarifas_pdf.py` (pdfplumber, con `uv`, fuera de la imagen
  de `mapo_core`). Nombre y tramo comparten celda; se separan porque el tramo empieza en la
  misma x en toda la página. Cada tarifa va a la columna de encabezado más cercana (hay
  caminos sin camiones). Los renglones con número al margen son el total del camino y no
  se cargan, salvo en la página de puentes. Quedan fuera los de peatones y triciclos de
  los puentes internacionales y uno partido en dos líneas (aeropuerto de Los Cabos).
- **Resultado:** 236 tramos de 140 plazas.

**No usar la tabla de datos.capufe.gob.mx para precios.** Gaiarda la exportó a mano
(TSV, agosto de 2026) y trae tarifas viejas: Palmillas a $89 contra $113 vigentes ($108
antes de abril de 2026, según la prensa del 13 de abril). Se sigue usando solo por las
claves de plaza (`ACAYUCAN (119)`), que el PDF no trae: 98 de las 140 plazas tienen clave;
las demás se identifican por nombre (`n:PALMILLASBIS`).

## Casetas: OpenStreetMap

- `barrier=toll_booth` (nodos y vías, con su centro) y `highway=toll_gantry` (arcos de
  telepeaje) del pbf de México de Geofabrik, con `scripts/casetas/extraer.py`
  (pyosmium; 13 minutos en Pixilate con el pbf del 2026-11-20, el mismo del perfil a pie).
- 1,734 elementos; se quitan los `fee=no` y los que por nombre son de inspección, revisión
  o aduana: quedan 1,730, 977 con nombre. Overpass no sirvió: el principal estaba saturado
  y un espejo regresó 150 casetas y ninguna en Jalisco.

## Emparejamiento

Por nombre, porque CAPUFE no publica coordenadas:

1. Si el nombre de OSM trae número de plaza ("Nro 42", "No. 27", "n°86") y es una clave del
   catálogo, el nombre también tiene que coincidir. Un número de otra plaza no deja
   emparejar: "No. 184 ALPUYECA" es la 184 (Ing. Francisco Velasco Durán, en el mismo km),
   no la 101 de Alpuyeca; "Nro 140 LA CARBONERA" no es Ojo Caliente (140).
2. Sin número, gana la plaza cuyo nombre entero está en el de OSM, como palabras completas
   y seguidas, pegadas o no ("LAPIEDAD" es LA PIEDAD; ACATLÁN no está en "Ahuacatlán").
   "Palmillas" es PALMILLAS y no PALMILLAS BIS. Al revés (el de OSM dentro del de la plaza)
   solo si cubre 60 % del nombre: "Nopala" no alcanza SAN MATEO NOPALA y "Caseta de
   acceso" no es Acceso a la Refinería.
3. Dos plazas con el mismo nombre (Esperanza 27 y 150) sin número: nada.
4. El lugar manda: las emparejadas solo por nombre tienen que quedar a 5 km de una
   emparejada por número y nombre; si la plaza no tiene ninguna así, todas deben quedar a
   20 km entre sí o ninguna se queda (dos "Aeropuerto" en ciudades distintas).

Resultado (2026-11-28): 289 casetas de OSM con plaza, 130 por número y nombre, en 79
plazas.

5. **Por lugar** (2026-12-04, `casetas.LUGARES`): las casetas del Fideicomiso 358
   (Guadalajara-Colima) no tienen nombre en OSM. Se trazó la ruta Guadalajara-Colima con
   OSRM y se midió cada grupo sin nombre de la zona sobre ella: uno en el km 38.6 (a la
   altura de Acatlán), otro en el 45.3, uno en el 96 y otro en el 160.6; un quinto queda a
   14 km de la autopista. Con el tramo de cada plaza en el PDF: el del km 45 es ACATLÁN
   (tramo Acatlán-Atoyac), el del 96 es SAYULA TRONCAL (Atoyac-Cd. Guzmán, la única sobre
   la autopista en ese tramo) y el del 160 es SAN MARCOS (Cd. Guzmán-El Trapiche). El del km
   38.6 y el de lejos (¿Sayula remota?) no se asignan: con duda, mejor "sin tarifa abierta"
   que cobrar mal. Quedan 298 casetas con plaza, en 81 plazas.

## Validación

- Tarifas contra la prensa del aumento de abril de 2026: Palmillas y Palmillas Bis $113
  autos y $56 motos; Tepotzotlán $113. El PDF da lo mismo.
- Ruta GDL, CDMX, Querétaro y vuelta (OSRM de producción): Tepotzotlán, Palmillas,
  Querétaro, Jorobas, Cerro Gordo y Salamanca cruzan con tarifa; Huaniqueo y Jeráhuaro
  (rampas del sistema cerrado Maravatío-Zapotlanejo, a 55 a 121 m) quedan cerca, no
  cruzadas.
- Distancia de las casetas a la ruta, medida en esa ruta: las troncales tienen un nodo a
  0 m (Ecuandureo, Panindícuaro, Zinapécuaro, La Joya, Salamanca, Palmillas); las de rampa,
  a 50 m o más. Jorobas tiene sus nodos a 15 y 16 m, por eso el corte de 25 m.

## Pendiente

- Guadalajara-Colima: confirmar el grupo del km 38.6 (a la altura de Acatlán) y el que
  queda a 14 km de la autopista (¿Sayula remota?). Lo mejor es ponerles nombre en OSM.
- Concesionarias que no son CAPUFE (La Joya, Zapotlanejo, Ocotlán, Tepatitlán, Macro
  libramiento...): sin tarifa abierta.
- El PDF cambia cada año: bajarlo de nuevo, correr `tarifas_pdf.py` y `cli casetas`.

## Carga

```bash
uv run scripts/casetas/tarifas_pdf.py Tarifas-vigentes-2026.pdf tarifas_capufe.json
uv run scripts/casetas/extraer.py mexico-AAMMDD.osm.pbf casetas_osm.json
docker compose exec mapo_core python -m mapo_core.cli casetas \
  data/casetas/tarifas_capufe.json data/casetas/tarifas_capufe_2026-08-03.tsv \
  data/casetas/casetas_osm.json --fecha-osm AAAA-MM-DD
```

Reemplaza las dos tablas (`fuente_casetas_tarifas`, `fuente_casetas_osm`).
