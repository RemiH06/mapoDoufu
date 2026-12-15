// Edificios en 3D, del acetato "Calle a pie" (docs/producto/caminabilidad.md,
// "Edificios en 3D"): las huellas de Overture con la altura de Google Open
// Buildings 2.5D (2023, a 4 m), en mosaicos propios (edificios.pmtiles, solo de
// los lugares de scripts/caminabilidad/lugares.csv ya hechos). Sin altura medida, van planos y en gris: no se inventa.
// Los árboles: las copas de CHMv2 (Meta y WRI, 2026) vueltas manchas con su altura en pasos de
// 3 m (arboles.pmtiles, scripts/caminabilidad/arboles_relieve.py --paso arboles), en verde.
// Con ellos, la luz del sol de la temporada y la hora elegidas (hora_3d.js mueve la hora sin
// esperar al servidor, entre la salida y la puesta que se calculan aquí), la sombra que los edificios proyectan y el viento de ERA5 (luz_3d.js, con
// Three.js).
// De noche ("Noche", docs/producto/caminabilidad.md, "Noche con el alumbrado"): sin sol, el plano
// oscurecido y cada frente de calle del Marco Geoestadístico encendido si el censo 2020 vio
// alumbrado en su calle, de cualquier lado (alumbrado.pmtiles, propiedad `l`: 1 sí, 0 no, sin
// ella no especificado; scripts/caminabilidad/calles.py --paso lineas).
// Va aparte de mapa_tecnico.js, que ya está en su tope de tamaño.

import {oscuro} from "./plano"
import {diaSolar, horaClima, huellasAltas, instante, posicionSol, zonaHoraria} from "./sol"
import {cargarThree, crearLuz} from "./luz_3d"

const CAPA = "e3d:edificios"
const FUENTE = "e3d"
const ARBOLES = "e3d:arboles"
const FUENTE_ARBOLES = "e3d_arboles"
const VERDE = "#4f8a3c"
const LUZ = "e3d:luz"
const OSCURO = "e3d:oscuro"
const HALO = "e3d:halo"
const SIN_DATO = "e3d:alumbrado_sin_dato"
const ALUMBRADO = "e3d:alumbrado"
const FUENTE_ALUMBRADO = "e3d_alumbrado"
// Los colores de la leyenda (MapaLive.Edificios3d): encendida, apagada, sin dato.
const ENCENDIDA = "#ffd27a"
const APAGADA = "#6b7194"
const SIN_DATO_COLOR = "#3d4260"
const NOCHE = [OSCURO, HALO, SIN_DATO, ALUMBRADO]
// La hora del clima de la noche (la misma de MapaLive.Edificios3d).
const HORA_NOCHE = "22"
const LUZ_NOCHE = {anchor: "map", color: "#8fa3e8", intensity: 0.2, position: [1.5, 200, 40]}
const colorEdificios = (c, sin) =>
  ["case", ["has", "a"], ["step", ["get", "a"], c[0], 6, c[1], 12, c[2], 30, c[3]], sin]
const grosor = (a, b) => ["interpolate", ["linear"], ["zoom"], 14, a, 17, b]
// Desde el zoom 15 una pantalla trae pocos miles de huellas; en el 14, decenas de miles.
const ZOOM_SOMBRA = 15
// Desde aquí hay mosaicos de edificios: más lejos, el botón busca a dónde acercar.
const ZOOM_EDIFICIOS = 14
const TOPE = 6000
const TOPE_ARBOLES = 8000
// La luz de omisión del estilo, para regresarla al quitar los edificios.
const LUZ_OMISION = {anchor: "viewport", color: "#ffffff", intensity: 0.5, position: [1.15, 210, 30]}
// Las clases de la validación de la altura (docs/producto/caminabilidad.md):
// menos de 6 m, de 6 a 12, de 12 a 30 y 30 o más. En morados (la mitad de PuOr), que no
// usa ninguna coropleta: los edificios se distinguen del acetato que tengan debajo.
const COLORES = ["#d8daeb", "#b2abd2", "#8073ac", "#542788"]
const SIN_ALTURA = "#bdbdbd"
// De noche, los mismos morados y el verde mucho más oscuros: la luz de MapLibre casi no los apaga.
const COLORES_NOCHE = ["#3b3d57", "#353163", "#2c2558", "#231343"]
const SIN_ALTURA_NOCHE = "#34353c"
const VERDE_NOCHE = "#1f3a19"

// La frase de la temperatura y el viento de esa hora, como clima_ahora de MapaLive.Edificios3d.
const climaAhora = c => c?.t == null ? "" :
  `${c.t.toFixed(1)} °C a 2 m${c.ms != null ? `; viento a 10 m ${c.rumbo}, ${c.ms.toFixed(1)} m/s` : ""}` +
  `${c.nubes != null ? `; nubes en el ${c.nubes} % del cielo` : ""}.`

// Registra los eventos y regresa con qué volver a ponerlo tras un cambio de tema
// (el estilo nuevo trae solo el plano).
export function conEdificios(hook, cuando) {
  let activa = false
  let hora = "dic_09"
  let clima = null // el viento y la temperatura de ERA5 de la zona por mes y hora, o nulo
  let viento = false // las partículas
  let noche = false
  let escuchando = false
  let sucio = true
  let cerca = false
  let luz = null
  const nombres = map => map.getStyle().layers.find(l => l.type === "symbol")?.id
  // Encima de los acetatos (si no, una coropleta los tapa) y debajo de los nombres, con la luz
  // justo después: pinta la sombra sobre las extrusiones. Los acetatos se acomodan después
  // y bajo los nombres: con cada capa nueva se vuelve a subir.
  const subir = () => {
    const map = hook.map
    if (!activa || !map?.getLayer(CAPA)) return
    const tope = nombres(map)
    const capas = map.getStyle().layers.map(l => l.id)
    const orden = [...NOCHE, CAPA, ARBOLES, LUZ].filter(id => map.getLayer(id))
    if (tope && capas[capas.indexOf(tope) - 1] !== orden.at(-1))
      for (const id of orden) map.moveLayer(id, tope)
  }
  const sol = map => {
    const {lng, lat} = map.getCenter()
    return posicionSol(instante(hora, zonaHoraria(lng, lat)), lng, lat)
  }
  // La salida y la puesta del sol en el centro del plano, para la barra de la hora (hora_3d.js).
  const avisarDia = map => {
    const {lng, lat} = map.getCenter()
    window.mapoDia = {jun: diaSolar("jun", lng, lat), dic: diaSolar("dic", lng, lat)}
    window.dispatchEvent(new CustomEvent("mapo:dia", {detail: window.mapoDia}))
  }
  // El clima de esa hora; de noche, el de las 22 h de la temporada.
  const climaHora = () => clima?.[noche ? `${hora.split("_")[0]}_${HORA_NOCHE}` : horaClima(hora)] ?? null
  // La luz va con el sol del centro del plano; la sombra y el viento, con las huellas cargadas.
  // De noche no hay sol: la luz de luna y sin sombra.
  const calcular = releer => {
    const map = hook.map
    if (!activa) return
    const s = noche ? {azimut: 0, elevacion: -10} : sol(map)
    map.setLight(noche ? LUZ_NOCHE :
      {anchor: "map", color: "#ffffff", intensity: 0.6, position: [1.5, s.azimut, 90 - s.elevacion]})
    if (!luz) return
    luz.sol(s)
    luz.viento(viento ? climaHora() : null)
    if (!releer) return
    avisarDia(map)
    // Con su medida en el perfil del navegador ("mapo:sombra"), para ver que no trabe el plano.
    const inicio = performance.now()
    const leer = (fuente, capa, tope) =>
      cerca ? huellasAltas(map.querySourceFeatures(fuente, {sourceLayer: capa, filter: ["has", "a"]}), tope) : []
    const huellas = leer(FUENTE, "edificios", TOPE)
    const arboles = leer(FUENTE_ARBOLES, "arboles", TOPE_ARBOLES)
    const leidas = performance.now()
    luz.edificios(huellas, map.getCenter(), arboles)
    performance.measure("mapo:sombra", {start: inicio, end: performance.now(),
      detail: {huellas: huellas.length, arboles: arboles.length, leer: Math.round(leidas - inicio)}})
  }
  const ponerLuz = () => {
    const map = hook.map
    if (!activa || !luz || map.getLayer(LUZ) || !map.getLayer(CAPA)) return
    map.addLayer(luz.capa, nombres(map))
    luz.tema(oscuro())
    calcular(true)
  }
  // El plano oscurecido y las calles, debajo de los edificios: las extrusiones las tapan.
  const ponerNoche = () => {
    const map = hook.map
    if (!map.getSource(FUENTE_ALUMBRADO))
      map.addSource(FUENTE_ALUMBRADO, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/alumbrado.pmtiles`,
        attribution: "INEGI, Censo 2020 (Entorno Urbano) y Marco Geoestadístico 2020",
      })
    if (!map.getSource(OSCURO))
      map.addSource(OSCURO, {type: "geojson", data: {type: "Polygon",
        coordinates: [[[-180, -85], [180, -85], [180, 85], [-180, 85], [-180, -85]]]}})
    const linea = (id, filtro, paint) => map.addLayer({
      id, type: "line", source: FUENTE_ALUMBRADO, "source-layer": "alumbrado", minzoom: 14, filter: filtro,
      layout: {"line-cap": "round", "line-join": "round"}, paint,
    }, nombres(map))
    map.addLayer({id: OSCURO, type: "fill", source: OSCURO,
      paint: {"fill-color": "#05070f", "fill-opacity": 0.8}}, nombres(map))
    linea(HALO, ["==", ["get", "l"], 1],
      {"line-color": "#ffb347", "line-width": grosor(6, 24), "line-blur": grosor(5, 18), "line-opacity": 0.35})
    linea(SIN_DATO, ["!", ["has", "l"]],
      {"line-color": SIN_DATO_COLOR, "line-width": grosor(1, 2.5), "line-dasharray": [1, 2]})
    linea(ALUMBRADO, ["has", "l"], {"line-color": ["match", ["get", "l"], 1, ENCENDIDA, APAGADA],
      "line-width": grosor(1, 3)})
  }
  const poner = () => {
    const map = hook.map
    for (const id of [LUZ, ARBOLES, CAPA, ...NOCHE]) if (map.getLayer(id)) map.removeLayer(id)
    if (!activa) {
      map.setLight(LUZ_OMISION)
      return
    }
    if (noche) ponerNoche()
    if (!map.getSource(FUENTE))
      map.addSource(FUENTE, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/edificios.pmtiles`,
        attribution: "Overture Maps (ODbL) · Google Open Buildings (CC BY 4.0)",
      })
    map.addLayer({
      id: CAPA, type: "fill-extrusion", source: FUENTE, "source-layer": "edificios", minzoom: 14,
      paint: {
        "fill-extrusion-height": ["coalesce", ["get", "a"], 0],
        "fill-extrusion-color": colorEdificios(noche ? COLORES_NOCHE : COLORES, noche ? SIN_ALTURA_NOCHE : SIN_ALTURA),
        "fill-extrusion-opacity": 0.85,
      },
    }, nombres(map))
    if (!map.getSource(FUENTE_ARBOLES))
      map.addSource(FUENTE_ARBOLES, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/arboles.pmtiles`,
        attribution: "Meta y WRI, CHMv2 (CC BY 4.0)",
      })
    map.addLayer({
      id: ARBOLES, type: "fill-extrusion", source: FUENTE_ARBOLES, "source-layer": "arboles", minzoom: 14,
      paint: {"fill-extrusion-height": ["get", "a"], "fill-extrusion-color": noche ? VERDE_NOCHE : VERDE,
        "fill-extrusion-opacity": 0.8},
    }, nombres(map))
    calcular(false)
    // Three.js se baja la primera vez que se prende el 3D.
    cargarThree().then(() => {
      luz ??= crearLuz(hook.map)
      ponerLuz()
    })
  }
  // Se recalcula al quedar quieto el plano, y solo si llegaron mosaicos, se cruzó el zoom 15 o el
  // centro se alejó de donde se calculó:
  // nunca mientras se arrastra. No con `idle`: con el viento animado el plano no se queda quieto
  // nunca, así que se espera un rato tras el último movimiento o mosaico.
  let espera = null
  const pronto = () => {
    clearTimeout(espera)
    espera = setTimeout(quieto, 300)
  }
  const quieto = () => {
    if (!activa) return
    if (hook.map.isMoving()) return pronto()
    const ahora = hook.map.getZoom() >= ZOOM_SOMBRA
    if (ahora !== cerca) {
      cerca = ahora
      sucio = true
    }
    if (!sucio && !luz?.lejos()) return
    sucio = false
    calcular(true)
  }
  // Inclina y acerca a la calle. De lejos, el centro del plano puede ser campo (el de casi
  // cualquier municipio grande): mapo_core dice dónde vive más gente de lo que se ve, o nada si
  // en el centro ya hay gente.
  const acercar = () => {
    const map = hook.map
    const ir = centro => map.easeTo({pitch: 55, zoom: Math.max(map.getZoom(), 15), ...(centro && {center: centro})})
    if (map.getZoom() >= ZOOM_EDIFICIOS) return ir()
    const {lat, lng: lon} = map.getCenter()
    const b = map.getBounds()
    const vista = {lat, lon, oeste: b.getWest(), sur: b.getSouth(), este: b.getEast(), norte: b.getNorth()}
    hook.pushEvent("centro_3d", vista, r => activa && ir(r?.centro))
  }
  hook.handleEvent("edificios_3d", cuando(datos => {
    activa = datos.activa
    if (datos.hora) hora = datos.hora
    if ("noche" in datos) noche = !!datos.noche
    if (!activa) {
      viento = false
      noche = false
      clima = null
    }
    sucio = true
    poner()
    const map = hook.map
    if (!escuchando) {
      escuchando = true
      // Al arrastrar la barra o recorrer el día: solo la luz y el viento, sin el servidor.
      window.addEventListener("mapo:sol", e => {
        if (!hook.map) return
        hora = e.detail
        calcular(false)
        const cifra = document.getElementById("calle_clima_ahora")
        if (cifra) cifra.textContent = climaAhora(climaHora())
      })
      map.on("styledata", subir)
      map.on("sourcedata", e => {
        if ((e.sourceId !== FUENTE && e.sourceId !== FUENTE_ARBOLES) || !e.tile) return
        sucio = true
        pronto()
      })
      map.on("moveend", pronto)
    }
    if (activa) {
      map.dragRotate.enable()
      // Solo con el botón: desde un enlace el encuadre de la zona llega después y lo pisaría.
      if (datos.encuadrar) acercar()
    } else {
      map.dragRotate.disable()
      map.easeTo({pitch: 0, bearing: 0})
    }
  }))
  hook.handleEvent("sol_3d", cuando(datos => {
    hora = datos.hora
    calcular(false)
  }))
  hook.handleEvent("clima_3d", cuando(datos => {
    clima = datos.horas
    calcular(false)
  }))
  hook.handleEvent("noche_3d", cuando(datos => {
    noche = datos.activa
    poner()
  }))
  hook.handleEvent("viento_3d", cuando(datos => {
    viento = datos.activo
    calcular(false)
  }))
  return () => {
    if (!hook.map) return
    sucio = true
    poner()
  }
}
