// Edificios en 3D, del acetato "Calle a pie" (docs/producto/caminabilidad.md,
// "Edificios en 3D"): las huellas de Overture con la altura de Google Open
// Buildings 2.5D (2023, a 4 m), en mosaicos propios (edificios.pmtiles, solo de
// las trece metrópolis). Sin altura medida, van planos y en gris: no se inventa.
// Va aparte de mapa_tecnico.js, que ya está en su tope de tamaño.

const CAPA = "e3d:edificios"
const FUENTE = "e3d"
// Las clases de la validación de la altura (docs/producto/caminabilidad.md):
// menos de 6 m, de 6 a 12, de 12 a 30 y 30 o más. En morados (la mitad de PuOr), que no
// usa ninguna coropleta: los edificios se distinguen del acetato que tengan debajo.
const COLORES = ["#d8daeb", "#b2abd2", "#8073ac", "#542788"]
const SIN_ALTURA = "#bdbdbd"

// Registra el evento y regresa con qué volver a ponerlo tras un cambio de tema
// (el estilo nuevo trae solo el plano).
export function conEdificios(hook, cuando) {
  let activa = false
  let escuchando = null
  const nombres = map => map.getStyle().layers.find(l => l.type === "symbol")?.id
  // Encima de los acetatos (si no, una coropleta los tapa) y debajo de los nombres. Los
  // acetatos se acomodan después y bajo los nombres: con cada capa nueva se vuelve a subir.
  const subir = () => {
    const map = hook.map
    if (!activa || !map?.getLayer(CAPA)) return
    const capas = map.getStyle().layers.map(l => l.id)
    const tope = nombres(map)
    if (tope && capas[capas.indexOf(tope) - 1] !== CAPA) map.moveLayer(CAPA, tope)
  }
  const poner = () => {
    const map = hook.map
    if (map.getLayer(CAPA)) map.removeLayer(CAPA)
    if (!activa) return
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
        "fill-extrusion-color": ["case", ["has", "a"],
          ["step", ["get", "a"], COLORES[0], 6, COLORES[1], 12, COLORES[2], 30, COLORES[3]], SIN_ALTURA],
        "fill-extrusion-opacity": 0.85,
      },
    }, nombres(map))
  }
  hook.handleEvent("edificios_3d", cuando(datos => {
    activa = datos.activa
    poner()
    const map = hook.map
    if (!escuchando) escuchando = map.on("styledata", subir)
    if (activa) {
      map.dragRotate.enable()
      // Solo con el botón: desde un enlace el encuadre de la zona llega después y lo pisaría.
      if (datos.encuadrar) map.easeTo({pitch: 55, zoom: Math.max(map.getZoom(), 15)})
    } else {
      map.dragRotate.disable()
      map.easeTo({pitch: 0, bearing: 0})
    }
  }))
  return () => hook.map && poner()
}
