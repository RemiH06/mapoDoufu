import {css, fuente, quitar, bordes, margenHoja, circulo, distancia} from "./plano"

// La zona común en el plano (sesión 29b, docs/producto/zona.md). El selector de
// zona (MapoWeb.ZonaSelector) manda dos eventos que cualquier hook atiende con
// `conZona`:
//   "zona_elegida"  el contorno de la zona recién elegida, para verla antes de
//                   que la vista calcule; la vista lo quita al pintar el suyo.
//   "dibujar_zona"  pasa el plano a modo dibujo: cada clic pone un vértice, clic
//                   en el primero o doble clic cierra, Retroceso borra el último
//                   y Esc cancela. Al cerrar, el polígono va al selector.
//                   Con `forma: "circulo"`, un clic pone el centro y otro el
//                   borde (de 0.1 a 25 km); el círculo va al selector.
// Mientras se dibuja, los clics del plano no llegan a la vista (`clics` en
// plano.js mira `map._dibujandoZona`).

const MAX_VERTICES = 200
// A cuántos pixeles del primer vértice un clic lo toma como cierre.
const CIERRE_PX = 12

export function conZona(hook, cuando, {margen = margenHoja} = {}) {
  let contorno = null
  let dibujo = null

  const pintarContorno = () => {
    const map = hook.map
    quitar(map, "zsel")
    if (!contorno) return
    fuente(map, "zsel-f", contorno)
    map.addLayer({id: "zsel", type: "line", source: "zsel-f",
      paint: {"line-color": css("--text"), "line-width": 2.5, "line-dasharray": [2, 1.5]}})
  }

  hook.handleEvent("zona_elegida", cuando(({geojson}) => {
    dibujo?.cancelar()
    contorno = geojson
    pintarContorno()
    const caja = bordes(geojson)
    if (!caja) return
    hook.map.fitBounds(caja, {padding: margen(caja), maxZoom: 15})
    // Si la cinta abre justo después y encoge el plano, se vuelve a encuadrar
    // (mapa_tecnico.js, ResizeObserver).
    hook.ultimoEncuadre = {recuadro: caja, t: performance.now()}
  }))

  hook.handleEvent("dibujar_zona", cuando(({destino, forma}) => {
    dibujo?.cancelar()
    const alCancelar = () => { dibujo = null; hook.pushEventTo(destino, "cancelar_dibujo", {}) }
    dibujo = forma === "circulo"
      ? dibujarCirculo(hook.map, {
        alTerminar: c => { dibujo = null; hook.pushEventTo(destino, "circulo", c) },
        alCancelar,
      })
      : dibujar(hook.map, {
        alTerminar: vertices => { dibujo = null; hook.pushEventTo(destino, "poligono", {vertices}) },
        alCancelar,
      })
  }))

  hook.handleEvent("cancelar_dibujo_zona", cuando(() => dibujo?.cancelar(true)))

  return {
    // Para el cambio de tema: el estilo nuevo tira las capas.
    repintar: () => { if (hook.map) { pintarContorno(); dibujo?.pintar() } },
    // La vista ya pintó su propia zona: el contorno provisional sobra.
    limpiar: () => { contorno = null; if (hook.map) quitar(hook.map, "zsel") },
  }
}

// También lo usan las marcas (marcas.js) para su polígono: `inicio` es el primer
// vértice y `tinta`, la del lápiz de quien dibuja.
export function dibujar(map, {alTerminar, alCancelar, inicio = null, tinta = () => css("--accent")}) {
  const vertices = inicio ? [inicio] : []
  let cursor = null
  let terminado = false
  let pendiente = null
  map._dibujandoZona = true
  map.doubleClickZoom.disable()
  const lienzo = map.getCanvas()
  lienzo.style.cursor = "crosshair"
  const aviso = document.createElement("div")
  aviso.className = "aviso-dibujo"
  aviso.setAttribute("role", "status")
  map.getContainer().appendChild(aviso)

  const texto = () => {
    aviso.textContent = vertices.length < 3
      ? `Toca el plano para poner vértices (${vertices.length} de al menos 3). Esc cancela.`
      : "Toca el primer vértice o haz doble clic para cerrar. Retroceso borra el último; Esc cancela."
  }

  const pintar = () => {
    if (terminado) return
    const linea = cursor && vertices.length ? [...vertices, cursor] : [...vertices]
    const datos = {type: "FeatureCollection", features: [
      ...(linea.length >= 2 ? [{type: "Feature", properties: {}, geometry: {type: "LineString", coordinates: linea}}] : []),
      ...(vertices.length >= 3 ? [{type: "Feature", properties: {},
        geometry: {type: "Polygon", coordinates: [[...vertices, vertices[0]]]}}] : []),
      ...vertices.map((v, i) => ({type: "Feature", properties: {primero: i === 0}, geometry: {type: "Point", coordinates: v}})),
    ]}
    // Solo se cambian los datos: rehacer fuente y capas en cada movimiento del
    // cursor las dejaba vacías un instante y el dibujo parpadeaba. Faltan al
    // empezar y tras un cambio de tema.
    fuente(map, "zdib-f", datos)
    texto()
    if (map.getLayer("zdib-vertices")) return
    const acento = tinta()
    map.addLayer({id: "zdib-relleno", type: "fill", source: "zdib-f", filter: ["==", ["geometry-type"], "Polygon"],
      paint: {"fill-color": acento, "fill-opacity": 0.12}})
    map.addLayer({id: "zdib-linea", type: "line", source: "zdib-f", filter: ["==", ["geometry-type"], "LineString"],
      paint: {"line-color": acento, "line-width": 2, "line-dasharray": [2, 2]}})
    map.addLayer({id: "zdib-vertices", type: "circle", source: "zdib-f", filter: ["==", ["geometry-type"], "Point"],
      paint: {"circle-radius": ["case", ["get", "primero"], 6, 4], "circle-color": css("--bg"),
        "circle-stroke-color": acento, "circle-stroke-width": 2}})
  }

  const terminar = cerrar => {
    // Un cuadro de mousemove pendiente volvería a pintar el dibujo ya cerrado.
    terminado = true
    if (pendiente) cancelAnimationFrame(pendiente)
    map.off("click", alClic)
    map.off("dblclick", alDoble)
    map.off("mousemove", alMover)
    document.removeEventListener("keydown", alTecla, true)
    aviso.remove()
    quitar(map, "zdib")
    lienzo.style.cursor = ""
    // El doble clic que cierra también dispara dos clics: se suelta después.
    setTimeout(() => { map._dibujandoZona = false; map.doubleClickZoom.enable() }, 300)
    if (cerrar) alTerminar(vertices.map(([lon, lat]) => [+lon.toFixed(5), +lat.toFixed(5)]))
  }

  const cerca = (a, b) => {
    const pa = map.project(a), pb = map.project(b)
    return Math.hypot(pa.x - pb.x, pa.y - pb.y) <= CIERRE_PX
  }

  function alClic(e) {
    const v = [e.lngLat.lng, e.lngLat.lat]
    if (vertices.length >= 3 && cerca(v, vertices[0])) return terminar(true)
    if (vertices.length && cerca(v, vertices[vertices.length - 1])) return
    if (vertices.length >= MAX_VERTICES) return
    vertices.push(v)
    pintar()
  }
  function alDoble(e) {
    e.preventDefault()
    if (vertices.length >= 3) terminar(true)
  }
  function alMover(e) {
    cursor = [e.lngLat.lng, e.lngLat.lat]
    if (pendiente || !vertices.length) return
    pendiente = requestAnimationFrame(() => { pendiente = null; pintar() })
  }
  function alTecla(e) {
    if (e.key === "Escape") {
      e.stopPropagation()
      terminar(false)
      alCancelar()
    } else if (e.key === "Backspace" && !e.target.closest?.("input, textarea")) {
      e.preventDefault()
      vertices.pop()
      pintar()
    } else if (e.key === "Enter" && vertices.length >= 3 && !e.target.closest?.("input, textarea")) {
      e.preventDefault()
      terminar(true)
    }
  }

  map.on("click", alClic)
  map.on("dblclick", alDoble)
  map.on("mousemove", alMover)
  document.addEventListener("keydown", alTecla, true)
  pintar()

  return {
    pintar,
    // `silencio`: lo canceló el servidor, no hace falta avisarle.
    cancelar: (silencio = false) => { terminar(false); if (!silencio) alCancelar() },
  }
}

// Radio de un círculo de zona: lo que acepta mapo_core (zona.py, `cir:`).
const RADIO_MIN = 100, RADIO_MAX = 25000

const km = m => (m / 1000).toLocaleString("es-MX", {maximumFractionDigits: m < 1000 ? 2 : 1})

// Un clic pone el centro y otro fija el borde; entre los dos, el círculo sigue
// al cursor. El radio se queda entre 0.1 y 25 km (lo dice el aviso). Retroceso
// quita el centro y Esc cancela. Mismo contrato que `dibujar`.
export function dibujarCirculo(map, {alTerminar, alCancelar}) {
  let centro = null, radio = null, terminado = false, pendiente = null
  map._dibujandoZona = true
  map.doubleClickZoom.disable()
  const lienzo = map.getCanvas()
  lienzo.style.cursor = "crosshair"
  const aviso = document.createElement("div")
  aviso.className = "aviso-dibujo"
  aviso.setAttribute("role", "status")
  map.getContainer().appendChild(aviso)

  // Redondo, para que el nombre y el enlace digan "2.1 km" y no "2.063 km".
  const acotar = m => {
    const paso = m >= 1000 ? 100 : 10
    return Math.min(RADIO_MAX, Math.max(RADIO_MIN, Math.round(m / paso) * paso))
  }

  const pintar = () => {
    if (terminado) return
    aviso.textContent = !centro
      ? "Toca el plano en el centro del círculo. Esc cancela."
      : `Radio: ${radio ? km(radio) : "0.1"} km (de 0.1 a 25). Toca otra vez para fijarlo; Retroceso quita el centro, Esc cancela.`
    const datos = {type: "FeatureCollection", features: [
      ...(centro && radio ? [circulo(centro, radio)] : []),
      ...(centro ? [{type: "Feature", properties: {primero: true}, geometry: {type: "Point", coordinates: centro}}] : []),
    ]}
    fuente(map, "zdib-f", datos)
    if (map.getLayer("zdib-vertices")) return
    const acento = css("--accent")
    map.addLayer({id: "zdib-relleno", type: "fill", source: "zdib-f", filter: ["==", ["geometry-type"], "Polygon"],
      paint: {"fill-color": acento, "fill-opacity": 0.12}})
    map.addLayer({id: "zdib-linea", type: "line", source: "zdib-f", filter: ["==", ["geometry-type"], "Polygon"],
      paint: {"line-color": acento, "line-width": 2, "line-dasharray": [2, 2]}})
    map.addLayer({id: "zdib-vertices", type: "circle", source: "zdib-f", filter: ["==", ["geometry-type"], "Point"],
      paint: {"circle-radius": 5, "circle-color": css("--bg"), "circle-stroke-color": acento, "circle-stroke-width": 2}})
  }

  const terminar = cerrar => {
    terminado = true
    if (pendiente) cancelAnimationFrame(pendiente)
    map.off("click", alClic)
    map.off("mousemove", alMover)
    document.removeEventListener("keydown", alTecla, true)
    aviso.remove()
    quitar(map, "zdib")
    lienzo.style.cursor = ""
    setTimeout(() => { map._dibujandoZona = false; map.doubleClickZoom.enable() }, 300)
    if (cerrar) alTerminar({lon: +centro[0].toFixed(5), lat: +centro[1].toFixed(5), radio_m: Math.round(radio)})
  }

  function alClic(e) {
    const p = [e.lngLat.lng, e.lngLat.lat]
    if (!centro) {
      centro = p
      radio = null
      return pintar()
    }
    radio = acotar(distancia(centro, p))
    terminar(true)
  }
  function alMover(e) {
    if (!centro) return
    radio = acotar(distancia(centro, [e.lngLat.lng, e.lngLat.lat]))
    if (pendiente) return
    pendiente = requestAnimationFrame(() => { pendiente = null; pintar() })
  }
  function alTecla(e) {
    if (e.key === "Escape") {
      e.stopPropagation()
      terminar(false)
      alCancelar()
    } else if (e.key === "Backspace" && centro && !e.target.closest?.("input, textarea")) {
      e.preventDefault()
      centro = radio = null
      pintar()
    }
  }

  map.on("click", alClic)
  map.on("mousemove", alMover)
  document.addEventListener("keydown", alTecla, true)
  pintar()

  return {pintar, cancelar: (silencio = false) => { terminar(false); if (!silencio) alCancelar() }}
}
