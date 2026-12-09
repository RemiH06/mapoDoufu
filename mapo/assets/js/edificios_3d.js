// Edificios en 3D, del acetato "Calle a pie" (docs/producto/caminabilidad.md,
// "Edificios en 3D"): las huellas de Overture con la altura de Google Open
// Buildings 2.5D (2023, a 4 m), en mosaicos propios (edificios.pmtiles, solo de
// las trece metrópolis). Sin altura medida, van planos y en gris: no se inventa.
// Con ellos, la luz del sol de una de las seis horas de la sombra y la sombra que
// proyectan en el suelo, calculada aquí y solo ilustrativa (sol.js).
// Va aparte de mapa_tecnico.js, que ya está en su tope de tamaño.

import {oscuro} from "./plano"
import {huellasAltas, instante, posicionSol, sombras, zonaHoraria} from "./sol"

const CAPA = "e3d:edificios"
const FUENTE = "e3d"
const SOMBRA = "e3d:sombra"
const FUENTE_SOMBRA = "e3d-sombra"
// Desde el zoom 15 una pantalla trae pocos miles de huellas; en el 14, decenas de miles.
const ZOOM_SOMBRA = 15
const TOPE = 6000
const LARGO = 400 // m: el margen del estudio (una torre de 100 m con el sol a 14°)
// La luz de omisión del estilo, para regresarla al quitar los edificios.
const LUZ = {anchor: "viewport", color: "#ffffff", intensity: 0.5, position: [1.15, 210, 30]}
// Las clases de la validación de la altura (docs/producto/caminabilidad.md):
// menos de 6 m, de 6 a 12, de 12 a 30 y 30 o más. En morados (la mitad de PuOr), que no
// usa ninguna coropleta: los edificios se distinguen del acetato que tengan debajo.
const COLORES = ["#d8daeb", "#b2abd2", "#8073ac", "#542788"]
const SIN_ALTURA = "#bdbdbd"
const VACIO = {type: "FeatureCollection", features: []}

// Registra los eventos y regresa con qué volver a ponerlo tras un cambio de tema
// (el estilo nuevo trae solo el plano).
export function conEdificios(hook, cuando) {
  let activa = false
  let hora = "dic_09"
  let escuchando = false
  let sucio = true
  let cerca = false
  let huellas = []
  const nombres = map => map.getStyle().layers.find(l => l.type === "symbol")?.id
  // Encima de los acetatos (si no, una coropleta los tapa) y debajo de los nombres, con la
  // sombra justo debajo. Los acetatos se acomodan después y bajo los nombres: con cada capa
  // nueva se vuelve a subir.
  const subir = () => {
    const map = hook.map
    if (!activa || !map?.getLayer(CAPA)) return
    const capas = map.getStyle().layers.map(l => l.id)
    const tope = nombres(map)
    if (tope && capas[capas.indexOf(tope) - 1] !== CAPA) map.moveLayer(CAPA, tope)
    const ahora = map.getStyle().layers.map(l => l.id)
    if (ahora[ahora.indexOf(CAPA) - 1] !== SOMBRA) map.moveLayer(SOMBRA, CAPA)
  }
  const sol = map => {
    const {lng, lat} = map.getCenter()
    return posicionSol(instante(hora, zonaHoraria(lng, lat)), lng, lat)
  }
  // La luz va con el sol del centro del plano; la sombra, con las huellas cargadas.
  const calcular = (releer) => {
    const map = hook.map
    if (!activa || !map?.getSource(FUENTE_SOMBRA)) return
    const s = sol(map)
    map.setLight({anchor: "map", color: "#ffffff", intensity: 0.6, position: [1.5, s.azimut, 90 - s.elevacion]})
    // Con su medida en el perfil del navegador ("mapo:sombra"), para ver que no trabe el plano.
    const inicio = performance.now()
    if (releer)
      huellas = cerca ? huellasAltas(map.querySourceFeatures(FUENTE, {sourceLayer: "edificios", filter: ["has", "a"]}), TOPE) : []
    const leidas = performance.now()
    const features = sombras(huellas, s, LARGO)
    map.getSource(FUENTE_SOMBRA).setData({type: "FeatureCollection", features})
    performance.measure("mapo:sombra", {start: inicio, end: performance.now(),
      detail: {huellas: huellas.length, sombras: features.length, leer: Math.round(leidas - inicio)}})
  }
  const poner = () => {
    const map = hook.map
    for (const id of [CAPA, SOMBRA]) if (map.getLayer(id)) map.removeLayer(id)
    if (!activa) {
      map.setLight(LUZ)
      return
    }
    if (!map.getSource(FUENTE))
      map.addSource(FUENTE, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/edificios.pmtiles`,
        attribution: "Overture Maps (ODbL) · Google Open Buildings (CC BY 4.0)",
      })
    if (!map.getSource(FUENTE_SOMBRA)) map.addSource(FUENTE_SOMBRA, {type: "geojson", data: VACIO})
    map.addLayer({
      id: CAPA, type: "fill-extrusion", source: FUENTE, "source-layer": "edificios", minzoom: 14,
      paint: {
        "fill-extrusion-height": ["coalesce", ["get", "a"], 0],
        "fill-extrusion-color": ["case", ["has", "a"],
          ["step", ["get", "a"], COLORES[0], 6, COLORES[1], 12, COLORES[2], 30, COLORES[3]], SIN_ALTURA],
        "fill-extrusion-opacity": 0.85,
      },
    }, nombres(map))
    // Extrusión de 10 cm y no relleno: la opacidad es de la capa entera, así dos sombras
    // encimadas no se ven más oscuras. En oscuro, negra no se ve sobre el plano: azul apagado.
    map.addLayer({
      id: SOMBRA, type: "fill-extrusion", source: FUENTE_SOMBRA, minzoom: ZOOM_SOMBRA,
      paint: {
        "fill-extrusion-height": 0.1,
        "fill-extrusion-color": oscuro() ? "#4a5a9c" : "#1d1b2e",
        "fill-extrusion-opacity": oscuro() ? 0.55 : 0.4,
        "fill-extrusion-vertical-gradient": false,
      },
    }, CAPA)
    calcular(false)
  }
  // Se recalcula al quedar quieto el plano, y solo si llegaron mosaicos o se cruzó el zoom 15:
  // nunca mientras se arrastra. (Sin cambios no: poner la sombra vuelve a disparar `idle`.)
  const quieto = () => {
    if (!activa) return
    const ahora = hook.map.getZoom() >= ZOOM_SOMBRA
    if (ahora !== cerca) {
      cerca = ahora
      sucio = true
    }
    if (!sucio) return
    sucio = false
    calcular(true)
  }
  hook.handleEvent("edificios_3d", cuando(datos => {
    activa = datos.activa
    if (datos.hora) hora = datos.hora
    sucio = true
    poner()
    const map = hook.map
    if (!escuchando) {
      escuchando = true
      map.on("styledata", subir)
      map.on("sourcedata", e => { if (e.sourceId === FUENTE && e.tile) sucio = true })
      map.on("idle", quieto)
    }
    if (activa) {
      map.dragRotate.enable()
      // Solo con el botón: desde un enlace el encuadre de la zona llega después y lo pisaría.
      if (datos.encuadrar) map.easeTo({pitch: 55, zoom: Math.max(map.getZoom(), 15)})
    } else {
      map.dragRotate.disable()
      map.easeTo({pitch: 0, bearing: 0})
    }
  }))
  hook.handleEvent("sol_3d", cuando(datos => {
    hora = datos.hora
    calcular(false)
  }))
  return () => {
    if (!hook.map) return
    sucio = true
    poner()
  }
}
