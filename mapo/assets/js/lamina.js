import {cargar, distancia, bordes, MEXICO} from "./plano"

// Mapa completo (docs/producto/mapa-completo.md): el plano de /mapa compuesto
// como lámina, con título, leyenda, escala gráfica, norte, mapa de ubicación,
// fuentes con su versión, atribución de OpenStreetMap, autor y notas de
// método. Todo se arma aquí, en el navegador: la lámina es un SVG (texto y
// leyenda vectoriales, el plano como imagen a la resolución de salida) y de
// él salen el PNG (el SVG pintado en un lienzo) y el PDF (ese lienzo en JPEG
// dentro de un PDF de una página). El logo nunca sale del navegador.
//
// La leyenda se lee de las cintas de los acetatos puestos: son las mismas que
// ve la persona, con los colores ya calculados. Lo que el DOM no tiene (cada
// fuente con su versión, el enlace permanente, el equipo) lo da el servidor
// con el evento "lamina".

// ------------------------------------------------------------- tamaños

// Unidades de la lámina: 1/96 de pulgada (el px de CSS). La de redes se arma
// a la mitad y sale al doble.
const TAMANOS = {
  carta: {nombre: "Carta", pulgadas: [8.5, 11]},
  a4: {nombre: "A4", pulgadas: [210 / 25.4, 297 / 25.4]},
  tabloide: {nombre: "Tabloide", pulgadas: [11, 17]},
  social: {nombre: "1080 x 1350", pixeles: [1080, 1350]},
}

// Los navegadores de iPhone no pintan lienzos de más de 16.7 millones de pixeles.
const MAX_PIXELES = 16e6
const PPP = 300

function pagina({tamano, orientacion}) {
  const t = TAMANOS[tamano] || TAMANOS.carta
  if (t.pixeles) {
    const [w, h] = t.pixeles
    return {ancho: w / 2, alto: h / 2, factor: 2, pulgadas: [w / 144, h / 144], margen: 22, social: true}
  }
  let [w, h] = t.pulgadas
  if (orientacion === "horizontal") [w, h] = [h, w]
  const ancho = w * 96, alto = h * 96
  const factor = Math.min(PPP / 96, Math.sqrt(MAX_PIXELES / (ancho * alto)))
  return {ancho, alto, factor, pulgadas: [w, h], margen: 36, social: false}
}

// ------------------------------------------------------------- tipografías

// Las de Mapo (priv/static/fonts), con los pesos que hay de cada una.
const FAMILIAS = {
  "IBM Plex Sans": {archivo: "ibm-plex-sans", pesos: [400, 500, 600]},
  "IBM Plex Sans Condensed": {archivo: "ibm-plex-sans-condensed", pesos: [500, 600, 700]},
  "Barlow": {archivo: "barlow", pesos: [400, 500, 600]},
  "Barlow Condensed": {archivo: "barlow-condensed", pesos: [500, 600, 700]},
  "IBM Plex Mono": {archivo: "ibm-plex-mono", pesos: [400, 500]},
  "Special Elite": {archivo: "special-elite", pesos: [400]},
  "Architects Daughter": {archivo: "architects-daughter", pesos: [400]},
  "Caveat": {archivo: "caveat", pesos: [500]},
}
export const TITULARES = ["IBM Plex Sans Condensed", "IBM Plex Sans", "Barlow Condensed", "Barlow", "Special Elite", "Architects Daughter", "Caveat", "IBM Plex Mono"]

const pesoCercano = (familia, peso) =>
  FAMILIAS[familia].pesos.reduce((a, b) => Math.abs(b - peso) < Math.abs(a - peso) ? b : a)

const letra = (familia, peso, tam) => ({familia, peso: pesoCercano(familia, peso), tam})

const medidor = document.createElement("canvas").getContext("2d")

function medir(texto, t) {
  medidor.font = `${t.peso} ${t.tam}px "${t.familia}"`
  return medidor.measureText(texto).width
}

// Renglones de `texto` que caben en `ancho`. Una palabra más larga que el
// ancho (un enlace) se corta donde se pueda.
function partir(texto, t, ancho) {
  const renglones = []
  for (const parrafo of String(texto ?? "").split("\n")) {
    let actual = ""
    for (const palabra of parrafo.split(/\s+/).filter(Boolean)) {
      const prueba = actual ? `${actual} ${palabra}` : palabra
      if (medir(prueba, t) <= ancho) { actual = prueba; continue }
      if (actual) renglones.push(actual)
      actual = palabra
      while (medir(actual, t) > ancho && actual.length > 1) {
        let n = actual.length - 1
        while (n > 1 && medir(actual.slice(0, n), t) > ancho) n--
        renglones.push(actual.slice(0, n))
        actual = actual.slice(n)
      }
    }
    if (actual) renglones.push(actual)
  }
  return renglones
}

const INTERLINEA = 1.25

// ------------------------------------------------------------- SVG

const esc = t => String(t ?? "").replace(/[&<>"']/g, c =>
  ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"})[c])

const n = v => Math.round(v * 100) / 100

function textoSVG(renglones, x, y, t, color, {ancla = "start"} = {}) {
  if (!renglones.length) return ""
  const paso = t.tam * INTERLINEA
  const lineas = renglones.map((r, i) => `<tspan x="${n(x)}" y="${n(y + t.tam + i * paso)}">${esc(r)}</tspan>`).join("")
  return `<text font-family="${esc(t.familia)}" font-weight="${t.peso}" font-size="${n(t.tam)}" fill="${color}" text-anchor="${ancla}">${lineas}</text>`
}

const altoTexto = (renglones, t) => renglones.length ? t.tam + (renglones.length - 1) * t.tam * INTERLINEA + t.tam * 0.3 : 0

// ------------------------------------------------------------- colores

// Los colores calculados pueden venir como rgb(), color(srgb ...) o lo que el
// navegador use (oklch): todo sale en rgb con su alfa aparte, que Inkscape y
// los visores de PDF entienden.
const lienzoColor = Object.assign(document.createElement("canvas"), {width: 1, height: 1}).getContext("2d", {willReadFrequently: true})

function color(c) {
  c = (c || "").trim()
  let m = c.match(/^rgba?\(([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:\s*[,/]\s*([\d.]+%?))?\)$/)
  if (m) return {rgb: `rgb(${m[1]},${m[2]},${m[3]})`, alfa: alfaDe(m[4])}
  m = c.match(/^color\(srgb ([\d.e-]+) ([\d.e-]+) ([\d.e-]+)(?: \/ ([\d.]+%?))?\)$/)
  if (m) {
    const [r, g, b] = [m[1], m[2], m[3]].map(v => Math.round(Math.min(1, Math.max(0, +v)) * 255))
    return {rgb: `rgb(${r},${g},${b})`, alfa: alfaDe(m[4])}
  }
  if (!c || c === "transparent") return {rgb: "none", alfa: 0}
  lienzoColor.clearRect(0, 0, 1, 1)
  lienzoColor.fillStyle = "#000"
  lienzoColor.fillStyle = c
  lienzoColor.fillRect(0, 0, 1, 1)
  const [r, g, b, a] = lienzoColor.getImageData(0, 0, 1, 1).data
  return {rgb: `rgb(${r},${g},${b})`, alfa: a / 255}
}

// Una muestra de leyenda de un color CSS (variables incluidas), para los planos
// que arman su propia leyenda (`laminaMapo.leyenda`).
export function muestraColor(css, forma = "caja", extra = {}) {
  return {forma, ...color(css), ...extra}
}

// Cualquier GeoJSON como colección, para bajarlo como tabla.
export function coleccion(g) {
  if (!g) return {type: "FeatureCollection", features: []}
  if (g.type === "FeatureCollection") return g
  if (g.type === "Feature") return {type: "FeatureCollection", features: [g]}
  return {type: "FeatureCollection", features: [{type: "Feature", properties: {}, geometry: g}]}
}

function alfaDe(v) {
  if (v == null) return 1
  return v.endsWith("%") ? parseFloat(v) / 100 : parseFloat(v)
}

const varCSS = (el, nombre) => getComputedStyle(el).getPropertyValue(nombre).trim()

// ------------------------------------------------------------- leyenda

const limpio = t => (t || "").replace(/\s+/g, " ").trim()

// Lo que hay en la pila, de arriba abajo, cada acetato con su leyenda. Los
// planos sin cintas (/riesgos, /accesibilidad, /logistica) dan la suya con
// `el.laminaMapo.leyenda()` en el mismo formato: {bloques, notas}.
function leerLeyendas() {
  const bloques = [], notas = []
  for (const pestana of document.querySelectorAll("#charola .pestana[data-capa][aria-pressed=true]")) {
    const cinta = document.getElementById(`cinta-${pestana.dataset.capa}`)
    if (!cinta) continue
    const bloque = {
      titulo: limpio(cinta.querySelector(".cinta-titulo h2")?.textContent),
      partes: [],
    }
    const selector = ".escala, .cinta-clases, .alcances, .capa-abierta, .escala-formulas, [data-lamina-nota]"
    for (const el of cinta.querySelectorAll(selector)) {
      if (el.closest("form, .cinta-ficha, details")) continue
      bloque.partes.push(...leerParte(el))
    }
    for (const el of cinta.querySelectorAll(".cinta-metodo")) {
      const texto = limpio(el.textContent)
      if (texto) notas.push(`${bloque.titulo}: ${texto}`)
    }
    bloques.push(bloque)
  }
  return {bloques, notas}
}

function leerParte(el) {
  if (el.matches(".escala-formulas, [data-lamina-nota]")) {
    const texto = limpio(el.textContent)
    return texto ? [{tipo: "nota", texto}] : []
  }
  if (el.matches(".capa-abierta")) {
    const muestra = el.querySelector(".muestra")
    return [{tipo: "filas", filas: [{muestra: caja(muestra), texto: limpio(el.querySelector("b")?.textContent)}]}]
  }
  if (el.matches(".alcances")) {
    const filas = [...el.querySelectorAll(":scope > li")].map(li => ({
      muestra: {forma: "contorno", ...color(varCSS(li, "--tinta-escala")), ancho: 2},
      texto: `${limpio(li.querySelector(".alcance-numero")?.textContent)}. ${limpio(li.querySelector(".alcance-que")?.textContent)}`,
    }))
    return [{tipo: "filas", filas}]
  }
  if (el.matches(".cinta-clases")) {
    const filas = [...el.querySelectorAll(":scope > li")].map(li => {
      const span = li.querySelector("span")
      return {muestra: span ? muestraDe(span) : null, texto: limpio(li.textContent)}
    })
    return [{tipo: "filas", filas}]
  }
  // .escala: clases, círculos, 3x3, altura o confianza.
  const partes = []
  const titulo = limpio(el.querySelector(".escala-titulo")?.textContent)
  if (titulo) partes.push({tipo: "titulo", texto: titulo})
  const svg = el.querySelector("svg")
  if (svg) {
    const circulo = svg.querySelector("circle")
    const estilo = circulo ? getComputedStyle(circulo) : null
    partes.push({
      tipo: "circulos",
      trazo: color(estilo?.stroke), relleno: color(estilo?.fill),
      refs: [...svg.querySelectorAll("g")].map(g => ({r: +g.querySelector("circle").getAttribute("r"), texto: limpio(g.querySelector("text")?.textContent)})),
    })
  } else if (el.querySelector(".rejilla")) {
    partes.push({
      tipo: "rejilla",
      colores: [...el.querySelectorAll(".rejilla li")].map(li => color(getComputedStyle(li).backgroundColor)),
      a: limpio(el.querySelector(".eje-a")?.textContent),
      b: limpio(el.querySelector(".eje-b")?.textContent),
    })
  } else {
    const lis = [...el.querySelectorAll("ol > li")]
    const llenas = lis.filter(li => !li.classList.contains("nula"))
    const marcas = [...el.querySelectorAll(".marcas span")].map(s => limpio(s.textContent))
    const rangos = marcas.length === llenas.length + 1
    const filas = llenas.map((li, i) => ({
      muestra: caja(li),
      texto: rangos ? `${marcas[i]} a ${marcas[i + 1].replace(/^a /, "")}` : marcas[i] || "",
    }))
    if (lis.some(li => li.classList.contains("nula"))) filas.push({muestra: {forma: "rayas"}, texto: "Sin dato"})
    if (filas.length) partes.push({tipo: "filas", filas})
  }
  for (const nota of el.querySelectorAll(".escala-nota")) {
    const texto = limpio(nota.textContent)
    if (texto) partes.push({tipo: "nota", texto})
  }
  return partes
}

function caja(el) {
  if (!el) return null
  const e = getComputedStyle(el)
  const c = color(e.backgroundColor)
  return {forma: "caja", ...c, alfa: c.alfa * +e.opacity}
}

function muestraDe(span) {
  const e = getComputedStyle(span)
  const opacidad = +e.opacity
  if (span.classList.contains("muestra-linea")) {
    const c = color(e.borderTopColor)
    return {forma: "linea", ...c, alfa: c.alfa * opacidad, ancho: parseFloat(e.borderTopWidth), guiones: e.borderTopStyle === "dashed"}
  }
  if (span.classList.contains("hueca")) {
    const c = color(e.borderTopColor)
    return {forma: "contorno", ...c, alfa: c.alfa * opacidad, ancho: parseFloat(e.borderTopWidth)}
  }
  const c = color(e.backgroundColor)
  return {forma: "caja", ...c, alfa: c.alfa * opacidad}
}

// ------------------------------------------------------------- plano

// Lo que se ve del plano: lo que no tapan la hoja ni la cinta.
function recuadroVisible(map) {
  const lienzo = map.getContainer()
  const m = map._margenMapo?.() ?? 20
  const p = typeof m === "number" ? {top: m, left: m, right: m, bottom: m} : m
  const w = lienzo.clientWidth, h = lienzo.clientHeight
  const a = map.unproject([p.left, p.top]), b = map.unproject([w - p.right, h - p.bottom])
  if (w - p.left - p.right < 80 || h - p.top - p.bottom < 80) return map.getBounds().toArray()
  return [[Math.min(a.lng, b.lng), Math.min(a.lat, b.lat)], [Math.max(a.lng, b.lng), Math.max(a.lat, b.lat)]]
}

// Otro plano, fuera de la pantalla, con el estilo y los datos del de la
// persona, del tamaño del marco y a la resolución de salida. Regresa el
// lienzo copiado, cuántos metros mide una unidad abajo del marco, las marcas
// en unidades del marco y el recuadro que cubre.
async function fotografiar(map, ancho, alto, razon, vista) {
  const {ml} = await cargar()
  const tope = maximoLienzo()
  razon = Math.min(razon, tope / Math.max(ancho, alto))
  const el = document.createElement("div")
  el.style.cssText = `position:fixed;left:-20000px;top:0;width:${ancho}px;height:${alto}px;pointer-events:none`
  el.setAttribute("aria-hidden", "true")
  document.body.append(el)
  // Inclinado no hay recuadro que encuadrar: centro y zoom, corregido por el
  // ancho del marco contra el del plano de la vista previa.
  const inclinado = vista.pitch > 0
  const clon = new ml.Map({
    container: el,
    style: map.getStyle(),
    pixelRatio: razon,
    interactive: false,
    attributionControl: false,
    fadeDuration: 0,
    renderWorldCopies: false,
    maxCanvasSize: [tope, tope],
    canvasContextAttributes: {preserveDrawingBuffer: true},
    ...(inclinado
      ? {center: vista.center, zoom: vista.zoom + Math.log2(ancho / vista.ancho), pitch: vista.pitch, bearing: vista.bearing}
      : {bounds: vista.bounds, fitBoundsOptions: {padding: 0}}),
  })
  // Íconos que el hook puso a mano (los peligros): no van en el estilo.
  clon.on("styleimagemissing", e => {
    const im = map.getImage?.(e.id)
    if (im?.data) clon.addImage(e.id, {width: im.data.width, height: im.data.height, data: im.data.data}, {pixelRatio: im.pixelRatio, sdf: im.sdf})
  })
  try {
    await new Promise((listo, falla) => {
      const reloj = setTimeout(() => falla(new Error("El plano tardó demasiado en cargar.")), 60000)
      clon.once("load", () => clon.once("idle", () => { clearTimeout(reloj); listo() }))
      clon.on("error", e => console.warn("lamina:", e.error?.message))
    })
    // Se copia dentro del cuadro en que se pinta: después, algunos navegadores ya
    // limpiaron el búfer de WebGL aunque se pida conservarlo.
    const lienzo = clon.getCanvas()
    const copia = Object.assign(document.createElement("canvas"), {width: lienzo.width, height: lienzo.height})
    const ctx = copia.getContext("2d", {willReadFrequently: true})
    await new Promise(listo => {
      clon.once("render", () => {
        ctx.fillStyle = getComputedStyle(document.documentElement).getPropertyValue("--bg") || "#fff"
        ctx.fillRect(0, 0, copia.width, copia.height)
        ctx.drawImage(lienzo, 0, 0)
        listo()
      })
      clon.triggerRepaint()
    })
    if (lienzoVacio(ctx, copia.width, copia.height))
      throw new Error("el navegador no dejó leer la imagen del plano. Pasa con la protección contra huellas digitales (Firefox o LibreWolf con resistFingerprinting, Brave): permite leer el lienzo en este sitio o usa otro navegador.")
    // La escala se mide abajo, donde va la barra; inclinado no hay una sola.
    const y = alto - 30
    const metros = inclinado ? null : distancia(clon.unproject([20, y]).toArray(), clon.unproject([120, y]).toArray()) / 100
    const propias = map.getContainer().laminaMapo?.marcas?.() || []
    const marcas = [...(map._marcasMapo?.paraLamina() || []), ...propias].map(m => {
      const p = clon.project(m.lugar)
      return {...m, x: p.x, y: p.y}
    }).filter(m => m.x >= 0 && m.y >= 0 && m.x <= ancho && m.y <= alto)
    const b = clon.getBounds()
    return {lienzo: copia, metros, marcas, recuadro: [[b.getWest(), b.getSouth()], [b.getEast(), b.getNorth()]]}
  } finally {
    clon.remove()
    el.remove()
  }
}

// Un plano de verdad nunca es de un solo color: tiene calles, letras y límites.
// Todo igual (negro, blanco o ruido uniforme) es un lienzo que no se pudo leer.
function lienzoVacio(ctx, w, h) {
  const d = ctx.getImageData(0, 0, w, h).data
  const paso = Math.max(4, Math.floor(d.length / 4 / 4000)) * 4
  const distintos = new Set()
  for (let i = 0; i < d.length && distintos.size < 8; i += paso) distintos.add((d[i] << 16) | (d[i + 1] << 8) | d[i + 2])
  return distintos.size < 8
}

let tamanoMaximo = null
function maximoLienzo() {
  if (tamanoMaximo) return tamanoMaximo
  const gl = document.createElement("canvas").getContext("webgl2") || document.createElement("canvas").getContext("webgl")
  const max = gl ? Math.min(gl.getParameter(gl.MAX_RENDERBUFFER_SIZE), gl.getParameter(gl.MAX_TEXTURE_SIZE)) : 4096
  gl?.getExtension("WEBGL_lose_context")?.loseContext()
  tamanoMaximo = Math.min(max, 8192)
  return tamanoMaximo
}

// ------------------------------------------------------------- piezas

// Barra de escala: el largo más grande de 1, 2 o 5 por potencia de diez que
// cabe en `maximo` unidades.
function escalaGrafica(metros, maximo, t, tinta, papel) {
  if (!metros) return {svg: "", ancho: 0, alto: 0}
  let largo = 1
  for (const base of [1, 2, 5].flatMap(b => [1, 10, 100, 1e3, 1e4, 1e5, 1e6].map(p => b * p)).sort((a, b) => a - b))
    if (base / metros <= maximo) largo = base
  const ancho = largo / metros
  const km = largo >= 1000
  const etiqueta = v => km ? `${(v / 1000).toLocaleString("es-MX")}` : `${v.toLocaleString("es-MX")}`
  const unidad = km ? "km" : "m"
  const alto = 8
  const mitad = ancho / 2
  const svg = `<g>
    <rect x="0" y="0" width="${n(mitad)}" height="${alto / 2}" fill="${tinta}"/>
    <rect x="${n(mitad)}" y="0" width="${n(mitad)}" height="${alto / 2}" fill="${papel}" stroke="${tinta}" stroke-width="0.8"/>
    <rect x="0" y="0" width="${n(ancho)}" height="${alto / 2}" fill="none" stroke="${tinta}" stroke-width="0.8"/>
    ${textoSVG(["0"], 0, alto / 2 + 1, t, tinta, {ancla: "middle"})}
    ${textoSVG([etiqueta(largo / 2)], mitad, alto / 2 + 1, t, tinta, {ancla: "middle"})}
    ${textoSVG([`${etiqueta(largo)} ${unidad}`], ancho, alto / 2 + 1, t, tinta, {ancla: "middle"})}
  </g>`
  return {svg, ancho, alto: alto / 2 + 1 + t.tam * 1.3}
}

function norte(t, tinta, papel) {
  return `<g>
    <path d="M 8 0 L 15 20 L 8 15 Z" fill="${tinta}"/>
    <path d="M 8 0 L 1 20 L 8 15 Z" fill="${papel}" stroke="${tinta}" stroke-width="0.8" stroke-linejoin="round"/>
    ${textoSVG(["N"], 8, 21, t, tinta, {ancla: "middle"})}
  </g>`
}

// Mercator de lo que importa: el contorno de México (los huecos del velo del
// plano) y el recuadro de la lámina encima.
const mercator = ([lon, lat]) => [lon, (180 / Math.PI) * Math.log(Math.tan(Math.PI / 4 + (lat * Math.PI) / 360))]

function ubicacion(frontera, recuadro, ancho, tinta, tenue, acento, papel) {
  const [[o, s], [e, nn]] = MEXICO
  const [x0, y0] = mercator([o, s]), [x1, y1] = mercator([e, nn])
  const k = ancho / (x1 - x0)
  const alto = (y1 - y0) * k
  const p = c => { const [x, y] = mercator(c); return [n((x - x0) * k), n((y1 - y) * k)] }
  const anillos = (frontera?.geometry?.coordinates || []).slice(1)
  const d = anillos.map(a => "M" + a.map(c => p(c).join(" ")).join("L") + "Z").join("")
  const [[ro, rs], [re, rn]] = recuadro
  const [ax, ay] = p([ro, rn]), [bx, by] = p([re, rs])
  const w = bx - ax, h = by - ay
  const marca = w < 6 && h < 6
    ? `<circle cx="${n(ax + w / 2)}" cy="${n(ay + h / 2)}" r="5" fill="none" stroke="${acento}" stroke-width="1.6"/>`
    : `<rect x="${n(ax)}" y="${n(ay)}" width="${n(w)}" height="${n(h)}" fill="none" stroke="${acento}" stroke-width="1.6"/>`
  const svg = `<g>
    <rect x="0" y="0" width="${n(ancho)}" height="${n(alto)}" fill="${papel}" stroke="${tenue}" stroke-width="0.6"/>
    <path d="${d}" fill="${tenue}" fill-opacity="0.35" stroke="${tinta}" stroke-width="0.4" stroke-linejoin="round"/>
    ${marca}
  </g>`
  return {svg, alto}
}

function muestraSVG(m, x, y, w, h, tenue) {
  if (!m) return ""
  const op = a => a < 1 ? ` fill-opacity="${n(a)}"` : ""
  if (m.forma === "linea")
    return `<line x1="${n(x)}" y1="${n(y + h / 2)}" x2="${n(x + w)}" y2="${n(y + h / 2)}" stroke="${m.rgb}" stroke-opacity="${n(m.alfa)}" stroke-width="${n(m.ancho || 2)}"${m.guiones ? ` stroke-dasharray="3 2"` : ""}/>`
  if (m.forma === "contorno")
    return `<rect x="${n(x + 1)}" y="${n(y + 1)}" width="${n(w - 2)}" height="${n(h - 2)}" fill="none" stroke="${m.rgb}" stroke-opacity="${n(m.alfa)}" stroke-width="${n(Math.min(m.ancho || 2, 2.5))}"/>`
  if (m.forma === "rayas")
    return `<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" fill="url(#lamina-rayas)" stroke="${tenue}" stroke-width="0.6"/>`
  return `<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" fill="${m.rgb}"${op(m.alfa)} stroke="${tenue}" stroke-width="0.6"/>`
}

// Un bloque de leyenda en `ancho`: regresa su SVG (con origen arriba a la
// izquierda) y su alto.
function bloqueSVG(bloque, ancho, L, c) {
  let y = 0
  let svg = ""
  const titulo = partir(bloque.titulo, L.bloque, ancho)
  svg += textoSVG(titulo, 0, y, L.bloque, c.tinta)
  y += altoTexto(titulo, L.bloque) + 3
  for (const parte of bloque.partes) {
    if (parte.tipo === "titulo") {
      const r = partir(parte.texto, L.subtitulo, ancho)
      svg += textoSVG(r, 0, y, L.subtitulo, c.tinta)
      y += altoTexto(r, L.subtitulo) + 2
    } else if (parte.tipo === "nota") {
      const r = partir(parte.texto, L.nota, ancho)
      svg += textoSVG(r, 0, y, L.nota, c.tenue)
      y += altoTexto(r, L.nota) + 2
    } else if (parte.tipo === "filas") {
      const mw = 16, mh = L.fila.tam
      for (const f of parte.filas) {
        const r = partir(f.texto, L.fila, ancho - mw - 5)
        svg += muestraSVG(f.muestra, 0, y + 1, mw, mh, c.tenue)
        svg += textoSVG(r, mw + 5, y, L.fila, c.tinta)
        y += Math.max(altoTexto(r, L.fila), mh + 2) + 2
      }
    } else if (parte.tipo === "circulos" && parte.refs.length) {
      const k = Math.min(1, 24 / Math.max(...parte.refs.map(r => r.r)))
      const rmax = Math.max(...parte.refs.map(r => r.r)) * k
      const base = y + 2 * rmax + 2
      for (const ref of parte.refs) {
        const r = ref.r * k
        svg += `<circle cx="${n(rmax + 1)}" cy="${n(base - r)}" r="${n(r)}" fill="${parte.relleno.rgb}" fill-opacity="${n(parte.relleno.alfa)}" stroke="${parte.trazo.rgb}" stroke-width="0.8"/>`
        svg += `<line x1="${n(rmax + 1)}" x2="${n(2 * rmax + 8)}" y1="${n(base - 2 * r)}" y2="${n(base - 2 * r)}" stroke="${c.tenue}" stroke-width="0.5"/>`
        svg += textoSVG([ref.texto], 2 * rmax + 10, base - 2 * r - L.cifra.tam * 0.6, L.cifra, c.tinta)
      }
      y = base + 4
    } else if (parte.tipo === "rejilla") {
      const lado = 13
      const x0 = L.nota.tam * 1.5
      parte.colores.forEach((col, i) => {
        svg += `<rect x="${n(x0 + (i % 3) * lado)}" y="${n(y + Math.floor(i / 3) * lado)}" width="${lado}" height="${lado}" fill="${col.rgb}"/>`
      })
      svg += `<text font-family="${L.nota.familia}" font-size="${L.nota.tam}" fill="${c.tinta}" transform="translate(${n(L.nota.tam)} ${n(y + 3 * lado)}) rotate(-90)">${esc(parte.b)}</text>`
      y += 3 * lado + 2
      const r = partir(parte.a, L.nota, ancho - x0)
      svg += textoSVG(r, x0, y, L.nota, c.tinta)
      y += altoTexto(r, L.nota) + 3
    }
  }
  return {svg, alto: y}
}

// ------------------------------------------------------------- composición

// Tamaños de letra de la lámina, a escala `k` (se encogen si no cabe).
function letras(opciones, k) {
  const infografia = opciones.modo === "infografia"
  const titular = infografia ? opciones.tipografia : "IBM Plex Sans Condensed"
  return {
    titulo: letra(titular, 700, (infografia ? 34 : 24) * k),
    bajada: letra("IBM Plex Sans", 400, (infografia ? 12.5 : 10.5) * k),
    lugar: letra("IBM Plex Sans Condensed", 600, 11 * k),
    seccion: letra("IBM Plex Sans Condensed", 700, 9.5 * k),
    bloque: letra("IBM Plex Sans Condensed", 700, 10 * k),
    subtitulo: letra("IBM Plex Sans", 600, 8 * k),
    fila: letra("IBM Plex Sans", 400, 8 * k),
    nota: letra("IBM Plex Sans", 400, 7 * k),
    cifra: letra("IBM Plex Mono", 400, 6.5 * k),
    pie: letra("IBM Plex Sans", 400, 6.8 * k),
    marca: letra("IBM Plex Sans", 600, 8 * k),
  }
}

function paleta(opciones) {
  const raiz = document.documentElement
  const c = v => color(varCSS(raiz, v)).rgb
  const acento = opciones.modo === "infografia" && /^#[0-9a-f]{6}$/i.test(opciones.color || "") ? opciones.color : c("--accent")
  return {papel: c("--bg"), tinta: c("--text"), tenue: c("--text2"), linea: c("--line"), acento}
}

// Arma la lámina: primero lo de texto (que decide cuánto queda para el
// plano), luego pide la foto del plano a ese tamaño y la pone en su marco.
// `foto(ancho, alto)` regresa la foto; con la misma medida, la de antes.
export async function componer(opciones, servidor, foto, frontera, leyenda = leerLeyendas()) {
  const pag = pagina(opciones)
  const {ancho: W, alto: H, margen: M} = pag
  const c = paleta(opciones)
  const {bloques} = leyenda
  const notas = [...leyenda.notas, ...(servidor.notas || [])]
  // Con `capas` (los planos sin cintas), solo las fuentes de lo que se ve.
  if (leyenda.capas) {
    const fuentes = leyenda.capas.flatMap(id => servidor.fuentes_por_capa?.[id] || [])
    servidor = {...servidor, fuentes: [...new Set([...fuentes, ...(servidor.fuentes_comunes || [])])]}
  }
  const infografia = opciones.modo === "infografia"
  const horizontal = W > H * 1.05

  let k = 1, plan
  for (let intento = 0; intento < 6; intento++) {
    plan = planear({W, H, M, k, horizontal, infografia, opciones, servidor, bloques, notas, c, pag})
    if (plan.altoPlano >= H * (horizontal ? 0.55 : 0.42)) break
    k *= 0.88
  }
  const {altoPlano, anchoPlano, x: xp, y: yp} = plan
  const tomada = await foto(Math.round(anchoPlano), Math.round(altoPlano))
  const L = plan.L

  // El plano, recortado a su marco, con las marcas encima. En la vista previa
  // no hay imagen: el papel deja un hueco y debajo va el plano que se mueve.
  const imagen = tomada.url
  let svg = ""
  if (imagen) {
    svg += `<clipPath id="lamina-marco"><rect x="${n(xp)}" y="${n(yp)}" width="${n(anchoPlano)}" height="${n(altoPlano)}"/></clipPath>`
    svg += `<image x="${n(xp)}" y="${n(yp)}" width="${n(anchoPlano)}" height="${n(altoPlano)}" href="${imagen}" preserveAspectRatio="none" clip-path="url(#lamina-marco)"/>`
  }
  for (const m of tomada.marcas) {
    const x = xp + m.x, y = yp + m.y
    const col = color(m.color).rgb
    if (m.punto) svg += `<circle cx="${n(x)}" cy="${n(y)}" r="${n(5 * plan.k)}" fill="${c.papel}" fill-opacity="0.6" stroke="${col}" stroke-width="${n(2 * plan.k)}"/>`
    if (m.texto) {
      const r = partir(m.texto, L.marca, 140 * plan.k)
      const dx = m.punto ? 8 * plan.k : 0
      svg += `<g paint-order="stroke" stroke="${c.papel}" stroke-width="${n(2.5 * plan.k)}" stroke-linejoin="round">${textoSVG(r, x + dx, y - L.marca.tam * 0.7, L.marca, col)}</g>`
    }
  }
  svg += `<rect data-marco="1" x="${n(xp)}" y="${n(yp)}" width="${n(anchoPlano)}" height="${n(altoPlano)}" fill="none" stroke="${c.tinta}" stroke-width="1"/>`

  // Escala y norte, abajo a la izquierda del plano, sobre una placa de papel.
  const barra = escalaGrafica(tomada.metros, Math.min(150, anchoPlano * 0.3) * plan.k, L.cifra, c.tinta, c.papel)
  const placaW = 30 * plan.k + (barra.ancho ? barra.ancho + 26 * plan.k : 0) + 12
  const placaH = Math.max(34 * plan.k, barra.alto + 14)
  const px = xp + 8, py = yp + altoPlano - placaH - 8
  svg += `<rect x="${n(px)}" y="${n(py)}" width="${n(placaW)}" height="${n(placaH)}" fill="${c.papel}" fill-opacity="0.88" stroke="${c.linea}" stroke-width="0.5"/>`
  svg += `<g transform="translate(${n(px + 8)} ${n(py + 5)}) scale(${n(plan.k)})">${norte(letra("IBM Plex Sans Condensed", 700, 7), c.tinta, c.papel)}</g>`
  if (barra.ancho) svg += `<g transform="translate(${n(px + 30 * plan.k + 14)} ${n(py + (placaH - barra.alto) / 2 + 2)})">${barra.svg}</g>`
  else if (tomada.metros === null) svg += textoSVG(["Vista inclinada: sin escala"], px + 30 * plan.k + 10, py + placaH / 2 - L.cifra.tam / 2, L.cifra, c.tenue)

  // Mapa de ubicación.
  const ub = ubicacion(frontera, tomada.recuadro, plan.ubicacion.ancho, c.tinta, c.tenue, c.acento, c.papel)
  svg += `<g transform="translate(${n(plan.ubicacion.x)} ${n(plan.ubicacion.y)})">${textoSVG(["Ubicación"], 0, 0, L.seccion, c.tinta)}<g transform="translate(0 ${n(L.seccion.tam * 1.5)})">${ub.svg}</g></g>`

  const fondo = imagen
    ? `<rect width="${n(W)}" height="${n(H)}" fill="${c.papel}"/>`
    : `<path fill-rule="evenodd" fill="${c.papel}" d="M0 0H${n(W)}V${n(H)}H0Z M${n(xp)} ${n(yp)}h${n(anchoPlano)}v${n(altoPlano)}h${n(-anchoPlano)}Z"/>`
  const rayas = `<pattern id="lamina-rayas" width="4" height="4" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="4" stroke="${c.linea}" stroke-width="1"/></pattern>`
  const cuerpo = `<defs>${rayas}${plan.defs}</defs>${fondo}${plan.svg}${svg}`
  return {pag, cuerpo, usadas: usadas(L, opciones), titulo: opciones.titulo || servidor.lugar, autor: opciones.autor}
}

// Todo menos el plano: encabezado, pie y leyenda, con sus medidas. El
// plano se queda con lo que sobra.
function planear({W, H, M, k, horizontal, infografia, opciones, servidor, bloques, notas, c, pag}) {
  const L = letras(opciones, k)
  const ancho = W - 2 * M
  let svg = "", defs = ""
  let y = M

  // Encabezado. En la infografía, una franja del color del equipo arriba y el
  // logo a la derecha.
  if (infografia) svg += `<rect x="0" y="0" width="${n(W)}" height="${n(7 * k)}" fill="${c.acento}"/>`
  let anchoTitulo = ancho
  if (opciones.logo) {
    const altoLogo = (infografia ? 54 : 36) * k
    const anchoLogo = Math.min(160 * k, altoLogo * opciones.logo.proporcion)
    const altoReal = anchoLogo / opciones.logo.proporcion
    svg += `<image x="${n(W - M - anchoLogo)}" y="${n(y)}" width="${n(anchoLogo)}" height="${n(altoReal)}" href="${opciones.logo.url}"/>`
    anchoTitulo -= anchoLogo + 12
  }
  const titulo = partir(opciones.titulo || servidor.lugar, L.titulo, anchoTitulo)
  svg += textoSVG(titulo, M, y, L.titulo, c.tinta)
  y += altoTexto(titulo, L.titulo) + 3
  // Con el título por omisión (el lugar), abajo solo va la fecha.
  const mismo = (opciones.titulo || servidor.lugar).trim() === servidor.lugar
  const lugar = partir([mismo ? null : servidor.lugar, servidor.fecha].filter(Boolean).join(" · "), L.lugar, anchoTitulo)
  svg += textoSVG(lugar, M, y, L.lugar, infografia ? c.acento : c.tenue)
  y += altoTexto(lugar, L.lugar) + 2
  if (opciones.bajada) {
    const b = partir(opciones.bajada, L.bajada, anchoTitulo)
    svg += textoSVG(b, M, y, L.bajada, c.tinta)
    y += altoTexto(b, L.bajada) + 2
  }
  if (opciones.logo) y = Math.max(y, M + (infografia ? 54 : 36) * k + 4)
  y += 4
  if (!infografia) svg += `<line x1="${M}" x2="${n(W - M)}" y1="${n(y)}" y2="${n(y)}" stroke="${c.tinta}" stroke-width="1.2"/>`
  y += 8

  // Pie, de abajo hacia arriba: créditos, fuentes y notas de método.
  const creditos = [
    opciones.autor && `Elaboró: ${opciones.autor}.`,
    `Hecho con Mapo${servidor.enlace ? `: ${servidor.enlace}` : ""}.`,
    "Mapa base: Protomaps, con datos © colaboradores de OpenStreetMap (ODbL 1.0, openstreetmap.org/copyright).",
  ].filter(Boolean).join(" ")
  const fuentes = [...(servidor.fuentes || [])]
  if (servidor.sesion) fuentes.push(`Marcas a mano de la sesión "${servidor.sesion}"${servidor.equipo ? ` del equipo ${servidor.equipo}` : ""}.`)
  const metodo = [...notas, ...(opciones.notas ? [opciones.notas] : [])]

  const columnas = horizontal || pag.social ? 1 : 2
  const anchoCol = (ancho - (columnas - 1) * 16) / columnas
  const pie = []
  const seccion = (nombre, lineas) => {
    if (!lineas.length) return
    // El nombre de la sección va pegado a su primer renglón: nunca solo al
    // pie de una columna.
    lineas.forEach((l, i) => pie.push({titulo: i === 0 ? nombre : null, renglones: partir(l, L.pie, anchoCol)}))
  }
  seccion("Fuentes", fuentes)
  seccion("Notas de método", metodo)
  const altoItem = it => (it.titulo ? L.seccion.tam * 1.5 : 0) + altoTexto(it.renglones, L.pie) + 2
  // Reparto en columnas por alto, sin partir un renglón de cita.
  const total = pie.reduce((s, it) => s + altoItem(it), 0)
  const cols = [[]]
  let acumulado = 0
  for (const it of pie) {
    if (columnas > 1 && acumulado + altoItem(it) > total / columnas + 6 && cols.length < columnas && cols.at(-1).length) {
      cols.push([]); acumulado = 0
    }
    cols.at(-1).push(it); acumulado += altoItem(it)
  }
  // Una columna que sigue la sección de la anterior empieza más abajo: ese hueco también cuenta.
  const desfase = col => col[0] && !col[0].titulo ? L.seccion.tam * 1.5 : 0
  const altoPie = Math.max(...cols.map(col => desfase(col) + col.reduce((s, it) => s + altoItem(it), 0)))
  const rCreditos = partir(creditos, L.pie, ancho)
  const altoCreditos = altoTexto(rCreditos, L.pie)
  let yPie = H - M - altoCreditos
  svg += textoSVG(rCreditos, M, yPie, L.pie, c.tenue)
  yPie -= 6
  svg += `<line x1="${M}" x2="${n(W - M)}" y1="${n(yPie)}" y2="${n(yPie)}" stroke="${c.linea}" stroke-width="0.5"/>`
  yPie -= 6 + altoPie
  cols.forEach((col, i) => {
    // Una columna que sigue la sección de la anterior empieza a la altura del texto, no del nombre.
    let yy = yPie + desfase(col)
    const x = M + i * (anchoCol + 16)
    for (const it of col) {
      if (it.titulo) svg += textoSVG([it.titulo], x, yy, L.seccion, c.tinta)
      svg += textoSVG(it.renglones, x, yy + (it.titulo ? L.seccion.tam * 1.5 : 0), L.pie, c.tinta)
      yy += altoItem(it)
    }
  })
  const finCuerpo = yPie - 10

  // Leyenda y ubicación: a la derecha del plano en horizontal, debajo en
  // vertical (bloques en columnas, la ubicación en la última).
  const altoDisponible = finCuerpo - y
  let anchoPlano, altoPlano, ubicacionPos
  const RAZON_MEXICO = 0.64
  let anchoUb = (pag.social ? 92 : 120) * Math.max(k, 0.8)
  let altoUb = anchoUb * RAZON_MEXICO + L.seccion.tam * 1.5
  if (horizontal) {
    const panel = Math.max(170, ancho * 0.26)
    anchoUb = Math.min(anchoUb * 1.3, panel)
    altoUb = anchoUb * RAZON_MEXICO + L.seccion.tam * 1.5
    anchoPlano = ancho - panel - 16
    altoPlano = altoDisponible
    const xl = M + anchoPlano + 16
    let yl = y
    svg += textoSVG(["Leyenda"], xl, yl, L.seccion, c.tinta)
    yl += L.seccion.tam * 1.6
    for (const b of bloques) {
      const r = bloqueSVG(b, panel, L, c)
      if (yl + r.alto > finCuerpo - altoUb - 10) {
        svg += textoSVG(["La leyenda sigue en Mapo: hay más acetatos de los que caben."], xl, yl, L.nota, c.tenue)
        break
      }
      svg += `<g transform="translate(${n(xl)} ${n(yl)})">${r.svg}</g>`
      yl += r.alto + 8
    }
    if (!bloques.length) svg += textoSVG(partir("Sin acetatos: solo el mapa base.", L.nota, panel), xl, yl, L.nota, c.tenue)
    ubicacionPos = {x: xl, y: finCuerpo - altoUb, ancho: anchoUb}
  } else {
    // Bloques en columnas de ~170 unidades; la última columna es la ubicación.
    const anchoBloque = Math.max(140, Math.min(200, (ancho - anchoUb - 30) / 2))
    const nCol = Math.max(1, Math.floor((ancho - anchoUb - 16 + 14) / (anchoBloque + 14)))
    const medidos = bloques.map(b => bloqueSVG(b, anchoBloque, L, c))
    // Columnas balanceadas por alto, en el orden de la pila.
    const columnasL = Array.from({length: nCol}, () => ({alto: 0, items: []}))
    const totalL = medidos.reduce((s, m) => s + m.alto + 8, 0)
    let ci = 0
    for (const m of medidos) {
      if (columnasL[ci].alto > 0 && columnasL[ci].alto + m.alto > totalL / nCol + 20 && ci < nCol - 1) ci++
      columnasL[ci].items.push(m)
      columnasL[ci].alto += m.alto + 8
    }
    const altoLeyenda = Math.max(altoUb, L.seccion.tam * 1.6 + Math.max(0, ...columnasL.map(col => col.alto)))
    altoPlano = altoDisponible - altoLeyenda - 12
    anchoPlano = ancho
    const yl = y + altoPlano + 12
    svg += textoSVG(["Leyenda"], M, yl, L.seccion, c.tinta)
    if (!bloques.length) svg += textoSVG(["Sin acetatos: solo el mapa base."], M, yl + L.seccion.tam * 1.6, L.nota, c.tenue)
    columnasL.forEach((col, i) => {
      let yy = yl + L.seccion.tam * 1.6
      const x = M + i * (anchoBloque + 14)
      for (const m of col.items) {
        svg += `<g transform="translate(${n(x)} ${n(yy)})">${m.svg}</g>`
        yy += m.alto + 8
      }
    })
    ubicacionPos = {x: W - M - anchoUb, y: yl, ancho: anchoUb}
  }

  return {svg, defs, L, k, x: M, y, anchoPlano, altoPlano: Math.max(altoPlano, 40), ubicacion: ubicacionPos}
}

function usadas(L, opciones) {
  const set = new Map()
  for (const t of Object.values(L)) set.set(`${t.familia}|${t.peso}`, t)
  set.set("IBM Plex Sans Condensed|700", letra("IBM Plex Sans Condensed", 700, 7))
  return [...set.values()]
}

// ------------------------------------------------------------- salida

const base64 = buffer => {
  let s = ""
  const bytes = new Uint8Array(buffer)
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000))
  return btoa(s)
}

const cacheFuentes = new Map()
async function fuenteDatos(archivo) {
  if (!cacheFuentes.has(archivo))
    cacheFuentes.set(archivo, fetch(`/fonts/${archivo}`).then(r => {
      if (!r.ok) throw new Error(`No se pudo leer la tipografía ${archivo}`)
      return r.arrayBuffer()
    }).then(base64))
  return cacheFuentes.get(archivo)
}

// @font-face con las tipografías dentro, para que el SVG (y el PNG que sale
// de él) se vea igual en cualquier lado.
async function estiloFuentes(usadasL) {
  const reglas = []
  for (const t of usadasL) {
    const {archivo} = FAMILIAS[t.familia]
    for (const sub of ["latin", "latin-ext"]) {
      const datos = await fuenteDatos(`${archivo}-${sub}-${t.peso}-normal.woff2`)
      reglas.push(`@font-face{font-family:"${t.familia}";font-weight:${t.peso};src:url(data:font/woff2;base64,${datos}) format("woff2")}`)
    }
  }
  return `<style>${reglas.join("")}</style>`
}

export async function svgCompleto(lamina, {incrustar = true} = {}) {
  const {pag, cuerpo} = lamina
  const estilo = incrustar ? await estiloFuentes(lamina.usadas) : ""
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${n(pag.pulgadas[0])}in" height="${n(pag.pulgadas[1])}in" viewBox="0 0 ${n(pag.ancho)} ${n(pag.alto)}" text-rendering="geometricPrecision"><title>${esc(lamina.titulo)}</title>${estilo}${cuerpo}</svg>`
}

// El SVG pintado en un lienzo al tamaño de salida.
export async function lienzoDe(lamina) {
  const {pag} = lamina
  const texto = await svgCompleto(lamina)
  const url = URL.createObjectURL(new Blob([texto], {type: "image/svg+xml"}))
  try {
    const img = new Image()
    img.decoding = "async"
    img.src = url
    await img.decode()
    const w = Math.round(pag.ancho * pag.factor), h = Math.round(pag.alto * pag.factor)
    const lienzo = Object.assign(document.createElement("canvas"), {width: w, height: h})
    const ctx = lienzo.getContext("2d", {willReadFrequently: true})
    // `decode` resuelve antes de que el SVG termine de cargar sus tipografías:
    // pintado de inmediato, sale sin texto. Se vuelve a pintar hasta que el
    // encabezado (donde siempre hay texto) deja de cambiar.
    const alto = Math.max(1, Math.round(h * 0.12))
    let previa = null
    for (let i = 0; i < 25; i++) {
      ctx.clearRect(0, 0, w, h)
      ctx.drawImage(img, 0, 0, w, h)
      const d = ctx.getImageData(0, 0, w, alto).data
      let firma = 0
      for (let j = 0; j < d.length; j += 64) firma = (firma * 31 + d[j]) | 0
      if (i >= 2 && firma === previa) break
      previa = firma
      await new Promise(r => setTimeout(r, 200))
    }
    return lienzo
  } finally {
    URL.revokeObjectURL(url)
  }
}

const aBlob = (lienzo, tipo, calidad) => new Promise((ok, falla) =>
  lienzo.toBlob(b => b ? ok(b) : falla(new Error("El navegador no pudo armar la imagen.")), tipo, calidad))

// PDF de una página con la lámina en JPEG (DCTDecode), del tamaño del papel.
export async function pdfDe(lienzo, pag, {titulo, autor}) {
  const jpeg = new Uint8Array(await (await aBlob(lienzo, "image/jpeg", 0.92)).arrayBuffer())
  const [w, h] = pag.pulgadas.map(p => n(p * 72))
  const cadena = t => "(" + String(t ?? "").replace(/[\\()]/g, m => "\\" + m).replace(/[^\x20-\x7e]/g, c => {
    const code = c.charCodeAt(0)
    return code < 256 ? "\\" + code.toString(8).padStart(3, "0") : "?"
  }) + ")"
  const contenido = `q ${w} 0 0 ${h} 0 0 cm /Im0 Do Q`
  const partes = []
  const offsets = []
  let largo = 0
  const poner = p => {
    const bytes = typeof p === "string" ? new TextEncoder().encode(p) : p
    partes.push(bytes)
    largo += bytes.length
  }
  const objeto = (i, cuerpo) => { offsets[i] = largo; poner(`${i} 0 obj\n`); cuerpo(); poner("\nendobj\n") }
  poner("%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
  objeto(1, () => poner("<< /Type /Catalog /Pages 2 0 R >>"))
  objeto(2, () => poner("<< /Type /Pages /Kids [3 0 R] /Count 1 >>"))
  objeto(3, () => poner(`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${w} ${h}] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>`))
  objeto(4, () => {
    poner(`<< /Type /XObject /Subtype /Image /Width ${lienzo.width} /Height ${lienzo.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpeg.length} >>\nstream\n`)
    poner(jpeg)
    poner("\nendstream")
  })
  objeto(5, () => poner(`<< /Length ${contenido.length} >>\nstream\n${contenido}\nendstream`))
  objeto(6, () => poner(`<< /Title ${cadena(titulo)} /Author ${cadena(autor || "")} /Creator (Mapo) /Producer (Mapo) >>`))
  const xref = largo
  poner(`xref\n0 7\n0000000000 65535 f \n${offsets.slice(1).map(o => String(o).padStart(10, "0") + " 00000 n \n").join("")}`)
  poner(`trailer\n<< /Size 7 /Root 1 0 R /Info 6 0 R >>\nstartxref\n${xref}\n%%EOF\n`)
  return new Blob(partes, {type: "application/pdf"})
}

export const pngDe = lienzo => aBlob(lienzo, "image/png")

// ------------------------------------------------------------- logo

// Solo PNG o JPEG, por sus primeros bytes (no por el nombre), de hasta 2 MB.
// Un SVG puede traer scripts y referencias externas: queda fuera hasta que la
// sesión 30 decida cómo sanearlo.
export async function leerLogo(archivo) {
  if (archivo.size > 2 * 1024 * 1024) throw new Error("El logo pesa más de 2 MB.")
  const bytes = new Uint8Array(await archivo.slice(0, 8).arrayBuffer())
  const png = bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47
  const jpg = bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff
  if (!png && !jpg) throw new Error("El logo tiene que ser PNG o JPEG.")
  const url = `data:${png ? "image/png" : "image/jpeg"};base64,${base64(await archivo.arrayBuffer())}`
  const img = new Image()
  img.src = url
  await img.decode()
  if (!img.naturalWidth || !img.naturalHeight) throw new Error("No se pudo leer el logo.")
  return {url, proporcion: img.naturalWidth / img.naturalHeight}
}

async function cargarTipografias(opciones) {
  const L = letras(opciones, 1)
  await Promise.all(usadas(L, opciones).map(t => document.fonts.load(`${t.peso} 12px "${t.familia}"`, "Áéíóúñ09")))
}

// ------------------------------------------------------------- área

// Lo que se exporta: el recuadro del plano vivo de la vista previa y, si está
// inclinado, su centro y zoom (`ancho` es el del marco en que se vio).
function vistaDe(map, bounds) {
  return {bounds, center: map.getCenter(), zoom: map.getZoom(), pitch: map.getPitch(), bearing: map.getBearing(), ancho: map.getContainer().clientWidth}
}

const cajaDe = b => [[b.getWest(), b.getSouth()], [b.getEast(), b.getNorth()]]

// La foto de la vista previa no es foto: los metros por unidad y el recuadro
// salen del plano vivo, que se ve por el hueco del papel.
function fotoPrevia(vivo) {
  return async (ancho) => {
    const b = vivo.getBounds()
    const y = vivo.getContainer().clientHeight - 30
    const pxs = vivo.getContainer().clientWidth || ancho
    const metros = vivo.getPitch() > 0 ? null
      : distancia(vivo.unproject([20, y]).toArray(), vivo.unproject([120, y]).toArray()) / 100 * (pxs / ancho)
    return {url: null, metros, marcas: [], recuadro: cajaDe(b)}
  }
}

// El plano vivo: copia del de la persona (estilo, datos y lo inclinado), para
// mover y acercar dentro de la hoja.
async function planoVivo(map, contenedor, vista) {
  const {ml} = await cargar()
  const vivo = new ml.Map({
    container: contenedor,
    style: map.getStyle(),
    attributionControl: false,
    renderWorldCopies: false,
    dragRotate: false,
    pitchWithRotate: false,
    touchPitch: false,
    fadeDuration: 0,
    minZoom: 3,
    maxZoom: 19,
    ...(vista.pitch > 0 ? {center: vista.center, zoom: vista.zoom, pitch: vista.pitch} : {bounds: vista.bounds}),
  })
  vivo.touchZoomRotate.disableRotation()
  vivo.addControl(new ml.NavigationControl({showCompass: false}), "top-right")
  vivo.on("styleimagemissing", e => {
    const im = map.getImage?.(e.id)
    if (im?.data) vivo.addImage(e.id, {width: im.data.width, height: im.data.height, data: im.data.data}, {pixelRatio: im.pixelRatio, sdf: im.sdf})
  })
  await new Promise(r => vivo.once("load", r))
  return vivo
}

// ------------------------------------------------------------- datos

// Los GeoJSON que el plano tiene de cada acetato puesto, tal como se dibujaron.
// "Tus datos" no: ya son del equipo y el plano solo tiene su ubicación.
function coleccionesDe(v, ruta = [], salida = []) {
  if (!v || typeof v !== "object") return salida
  if (v.type === "FeatureCollection" && Array.isArray(v.features)) {
    if (v.features.length) salida.push({ruta, fc: v})
    return salida
  }
  if (Array.isArray(v)) v.forEach((x, i) => coleccionesDe(x, [...ruta, x?.clave || x?.nombre || String(i)], salida))
  else for (const [k, x] of Object.entries(v)) coleccionesDe(x, [...ruta, k], salida)
  return salida
}

const RUTA_VACIA = new Set(["geojson", "datos", "plano", "capas", "features"])

export function tablasPuestas(servidor) {
  const acetatos = document.getElementById("mapa-tecnico")?.acetatosMapo?.()
  if (!acetatos) return []
  const tablas = []
  for (const pestana of document.querySelectorAll("#charola .pestana[data-capa][aria-pressed=true]")) {
    const id = pestana.dataset.capa
    const titulo = limpio(document.querySelector(`#cinta-${id} .cinta-titulo h2`)?.textContent) || id
    if (id === "propios") {
      tablas.push({id, titulo, propia: true, objetos: 0})
      continue
    }
    for (const {ruta, fc} of coleccionesDe(acetatos[id])) {
      const parte = ruta.filter(r => !RUTA_VACIA.has(r))
      tablas.push({
        id,
        nombre: [id, ...parte].join("_"),
        titulo: parte.length ? `${titulo}: ${parte.join(", ")}` : titulo,
        fuentes: servidor?.fuentes_por_capa?.[id] || [],
        objetos: fc.features.length,
        fc,
      })
    }
  }
  return tablas
}

async function pedirDatos(formato, elegidas, servidor) {
  const cuerpo = JSON.stringify({
    titulo: servidor.lugar,
    zona: servidor.lugar,
    fecha: servidor.fecha,
    enlace: servidor.enlace,
    tablas: elegidas.map(t => ({nombre: t.nombre, titulo: t.titulo, fuentes: t.fuentes, objetos: t.fc.features})),
  })
  const token = document.querySelector("meta[name='csrf-token']")?.content
  const r = await fetch(`/mapa/descarga?formato=${encodeURIComponent(formato)}&nombre=${encodeURIComponent(servidor.lugar || "mapo")}`, {
    method: "POST",
    headers: {"content-type": "application/octet-stream", "x-csrf-token": token},
    body: cuerpo,
  })
  if (!r.ok) throw new Error((await r.text()) || `el servidor respondió ${r.status}`)
  const nombre = (r.headers.get("content-disposition") || "").match(/filename="?([^";]+)"?/)?.[1] || `mapo-${formato}`
  return {blob: await r.blob(), nombre: decodeURIComponent(nombre)}
}

// ------------------------------------------------------------- hook

const PREFERENCIAS = "mapo:lamina"
const logoClave = equipo => `mapo:lamina:logo:${equipo || "personal"}`

const leerLocal = (clave, otro) => {
  try { return JSON.parse(localStorage.getItem(clave)) ?? otro } catch { return otro }
}
const guardarLocal = (clave, valor) => {
  try { localStorage.setItem(clave, JSON.stringify(valor)); return true } catch { return false }
}

const nombreArchivo = (titulo, tamano) =>
  `${(titulo || "mapa").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60) || "mapa"}-${tamano}`

const megas = bytes => (bytes / 1048576).toLocaleString("es-MX", {maximumFractionDigits: 1})

function bajar(blob, nombre) {
  const url = URL.createObjectURL(blob)
  const a = Object.assign(document.createElement("a"), {href: url, download: nombre})
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 60000)
}

const sinDeclaracion = svg => svg.replace(/^<\?xml[^>]*>\s*/, "")

// El diálogo "Descargar" (MapoWeb.Descarga): pestaña Mapa (la lámina en PNG,
// PDF o SVG) y pestaña Datos (las tablas de los acetatos). Se abre con
// cualquier botón [data-abrir-lamina]. `data-plano` dice de qué plano sale; si
// ese plano trae `laminaMapo` ({leyenda, tablas, marcas, zona}), de ahí salen
// la leyenda, los datos, las marcas encima y "Toda la zona"; si no, de las
// cintas y la charola de /mapa.
export const Lamina = {
  mounted() {
    this.dialogo = this.el.querySelector("dialog")
    this.form = this.el.querySelector("[data-form-mapa]")
    this.hoja = this.el.querySelector("[data-hoja]")
    this.capaViva = this.el.querySelector("[data-vivo]")
    this.estado = this.el.querySelector("[data-estado]")
    this.estadoDatos = this.el.querySelector("[data-estado-datos]")
    this.generacion = 0
    this.logo = null
    this.alAbrir = e => { if (e.target.closest("[data-abrir-lamina]")) this.abrir() }
    document.addEventListener("click", this.alAbrir)

    for (const [nombre, valor] of Object.entries(leerLocal(PREFERENCIAS, {}))) {
      const campo = this.form.elements[nombre]
      if (campo && typeof valor === "string") campo.value = valor
    }

    let espera = null
    this.form.addEventListener("input", e => {
      if (e.target.name === "logo") return
      this.ajustar()
      clearTimeout(espera)
      espera = setTimeout(() => this.previa(), 350)
    })
    this.form.addEventListener("submit", e => e.preventDefault())
    this.form.addEventListener("change", async e => {
      if (e.target.name !== "logo" || !e.target.files[0]) return
      try {
        this.logo = await leerLogo(e.target.files[0])
        if (!guardarLocal(logoClave(this.servidor?.equipo), this.logo)) this.avisar("El logo sirve en esta lámina; es muy grande para recordarlo en este navegador.")
        this.ajustar()
        this.previa()
      } catch (error) {
        this.avisar(error.message)
      } finally {
        e.target.value = ""
      }
    })
    this.el.querySelector("[data-quitar-logo]").addEventListener("click", () => {
      this.logo = null
      try { localStorage.removeItem(logoClave(this.servidor?.equipo)) } catch {}
      this.ajustar()
      this.previa()
    })
    for (const boton of this.el.querySelectorAll("[data-formato]"))
      boton.addEventListener("click", () => this.descargar(boton.dataset.formato))
    this.el.querySelector("[data-encuadre=pantalla]").addEventListener("click", () => this.encuadrar(recuadroVisible(this.plano())))
    this.el.querySelector("[data-encuadre=zona]").addEventListener("click", () => {
      const propia = this.contenedor()?.laminaMapo?.zona
      const zona = propia ? propia() : this.plano()?.getSource("zsel-f")?.serialize()?.data
      const caja = zona && bordes(zona)
      if (caja) this.encuadrar(caja, 12)
      else this.avisar("No hay una zona elegida: el área es lo que se ve en la pantalla.")
    })
    this.el.querySelector("[data-cerrar]").addEventListener("click", () => this.dialogo.close())
    const pestanas = [...this.el.querySelectorAll("[role=tab]")]
    for (const t of pestanas) {
      t.addEventListener("click", () => this.pestana(t.dataset.pestana))
      // Flechas entre pestañas, como pide el patrón de ARIA.
      t.addEventListener("keydown", e => {
        if (!["ArrowLeft", "ArrowRight"].includes(e.key)) return
        const otra = pestanas[(pestanas.indexOf(t) + (e.key === "ArrowRight" ? 1 : -1) + pestanas.length) % pestanas.length]
        otra.focus()
        this.pestana(otra.dataset.pestana)
      })
    }
    this.el.querySelector("[data-bajar-datos]").addEventListener("click", () => this.descargarDatos())
    // Si la ventana cambia, la hoja cambia de tamaño y el plano vivo la sigue.
    this.observador = new ResizeObserver(() => { if (this.vivo) this.acomodarVivo() })
    this.observador.observe(this.capaViva.parentElement)
    this.dialogo.addEventListener("close", () => {
      this.generacion++
      this.vivo?.remove()
      this.vivo = null
      this.hoja.replaceChildren()
    })
  },

  destroyed() {
    document.removeEventListener("click", this.alAbrir)
    this.observador?.disconnect()
    this.vivo?.remove()
  },

  opciones() {
    const o = Object.fromEntries([...new FormData(this.form).entries()].filter(([k]) => k !== "logo"))
    return {...o, logo: o.modo === "infografia" ? this.logo : null}
  },

  // La orientación no aplica a la de redes; lo de infografía, solo en ella.
  ajustar() {
    const o = this.opciones()
    this.el.querySelector("[data-orientacion]").disabled = o.tamano === "social"
    this.el.querySelector("[data-infografia]").hidden = o.modo !== "infografia"
    const {titulo, bajada, notas, logo, ...resto} = o
    guardarLocal(PREFERENCIAS, resto)
    this.el.querySelector("[data-quitar-logo]").hidden = !this.logo
  },

  avisar(texto) {
    this.estado.textContent = texto
  },

  contenedor() {
    return document.getElementById(this.el.dataset.plano || "mapa-tecnico")
  },

  plano() {
    return this.contenedor()?.planoMapo
  },

  leyenda() {
    return this.contenedor()?.laminaMapo?.leyenda?.() || leerLeyendas()
  },

  pestana(cual) {
    for (const t of this.el.querySelectorAll("[role=tab]")) {
      const activa = t.dataset.pestana === cual
      t.setAttribute("aria-selected", String(activa))
      t.tabIndex = activa ? 0 : -1
      this.el.querySelector(`#${t.getAttribute("aria-controls")}`).hidden = !activa
    }
    if (cual === "datos") this.listarDatos()
    else this.previa()
  },

  abrir() {
    const map = this.plano()
    if (!map) return
    this.pushEvent("lamina", {}, servidor => {
      this.servidor = servidor
      this.vista = vistaDe(map, recuadroVisible(map))
      this.logo = leerLocal(logoClave(servidor.equipo), null)
      const titulo = this.form.elements.titulo
      if (!titulo.value || titulo.value === this.tituloPrevio) titulo.value = servidor.lugar
      this.tituloPrevio = servidor.lugar
      const autor = this.form.elements.autor
      if (!autor.value && servidor.equipo) autor.value = servidor.equipo
      this.ajustar()
      this.avisar("")
      this.estadoDatos.textContent = ""
      this.dialogo.showModal()
      this.pestana("mapa")
    })
  },

  // El área: se mueve el plano vivo; los botones lo llevan a la pantalla o a la zona.
  encuadrar(caja, relleno = 0) {
    if (!this.vivo) return
    this.vivo.fitBounds(caja, {padding: relleno, animate: false})
    this.vista = vistaDe(this.vivo, cajaDe(this.vivo.getBounds()))
    this.previa()
  },

  async previa() {
    if (!this.dialogo.open || this.el.querySelector("#panel-mapa").hidden) return
    const yo = ++this.generacion
    const opciones = this.opciones()
    this.hoja.setAttribute("aria-busy", "true")
    try {
      await cargarTipografias(opciones)
      const {frontera} = await cargar()
      const primera = !this.vivo
      // La primera vez no hay plano vivo: la composición dice dónde va el marco
      // y la escala sale en la segunda vuelta.
      const foto = this.vivo ? fotoPrevia(this.vivo) : async () => ({url: null, metros: null, marcas: [], recuadro: this.vista.bounds})
      const lamina = await componer(opciones, this.servidor, foto, frontera, this.leyenda())
      if (yo !== this.generacion) return
      this.hoja.innerHTML = sinDeclaracion(await svgCompleto(lamina, {incrustar: false}))
      await this.acomodarVivo()
      if (primera && this.vivo && yo === this.generacion) {
        const otra = await componer(opciones, this.servidor, fotoPrevia(this.vivo), frontera, this.leyenda())
        if (yo === this.generacion) this.hoja.innerHTML = sinDeclaracion(await svgCompleto(otra, {incrustar: false}))
      }
    } catch (error) {
      if (yo === this.generacion) this.avisar(`No se pudo armar la vista previa: ${error.message}`)
    } finally {
      if (yo === this.generacion) this.hoja.removeAttribute("aria-busy")
    }
  },

  // El plano vivo, debajo del hueco del papel.
  async acomodarVivo() {
    const marco = this.hoja.querySelector("[data-marco]")
    if (!marco) return
    const caja = marco.getBoundingClientRect(), base = this.capaViva.parentElement.getBoundingClientRect()
    Object.assign(this.capaViva.style, {
      left: `${caja.left - base.left}px`, top: `${caja.top - base.top}px`,
      width: `${caja.width}px`, height: `${caja.height}px`,
    })
    if (!this.vivo) {
      const vivo = await planoVivo(this.plano(), this.capaViva, this.vista)
      if (!this.dialogo.open) return vivo.remove()
      this.vivo = vivo
      let espera = null
      // Solo lo que mueve la persona cambia el área (no el encuadre de código).
      vivo.on("moveend", e => {
        if (!e.originalEvent) return
        this.vista = vistaDe(vivo, cajaDe(vivo.getBounds()))
        clearTimeout(espera)
        espera = setTimeout(() => this.previa(), 300)
      })
    } else {
      this.vivo.resize()
      if (this.vista.pitch > 0) this.vivo.jumpTo({center: this.vista.center, zoom: this.vista.zoom + Math.log2(caja.width / this.vista.ancho)})
      else this.vivo.fitBounds(this.vista.bounds, {padding: 0, animate: false})
    }
  },

  async descargar(formato) {
    const botones = [...this.el.querySelectorAll("[data-formato]")]
    botones.forEach(b => { b.disabled = true })
    const opciones = this.opciones()
    const pag = pagina(opciones)
    const ppp = pag.social ? "1080 x 1350 pixeles" : `${Math.round(pag.factor * 96)} ppp`
    this.avisar(`Armando el ${formato.toUpperCase()} a ${ppp}...`)
    try {
      await cargarTipografias(opciones)
      const {frontera} = await cargar()
      const map = this.plano()
      const vista = this.vista
      const foto = async (ancho, alto) => {
        const f = await fotografiar(map, ancho, alto, pag.factor, vista)
        return {...f, url: formato === "png" ? f.lienzo.toDataURL("image/png") : f.lienzo.toDataURL("image/jpeg", 0.9)}
      }
      const lamina = await componer(opciones, this.servidor, foto, frontera, this.leyenda())
      let blob
      if (formato === "svg") blob = new Blob([await svgCompleto(lamina)], {type: "image/svg+xml"})
      else {
        const lienzo = await lienzoDe(lamina)
        blob = formato === "pdf" ? await pdfDe(lienzo, pag, {titulo: lamina.titulo, autor: opciones.autor}) : await pngDe(lienzo)
      }
      const nombre = `${nombreArchivo(lamina.titulo, opciones.tamano)}.${formato}`
      bajar(blob, nombre)
      this.avisar(`Listo: ${nombre} (${megas(blob.size)} MB).`)
    } catch (error) {
      this.avisar(`No se pudo armar el ${formato.toUpperCase()}: ${error.message}`)
    } finally {
      botones.forEach(b => { b.disabled = false })
    }
  },

  listarDatos() {
    const propias = this.contenedor()?.laminaMapo?.tablas
    this.tablas = propias
      ? propias().filter(t => t.fc?.features?.length).map(t => ({...t, fuentes: this.servidor?.fuentes_por_capa?.[t.id] || [], objetos: t.fc.features.length}))
      : tablasPuestas(this.servidor)
    const lista = this.el.querySelector("[data-lista-datos]")
    lista.replaceChildren()
    const publicas = this.tablas.filter(t => !t.propia)
    for (const [i, t] of this.tablas.entries()) {
      const li = document.createElement("li")
      if (t.propia) {
        li.className = "completo-nota"
        li.textContent = `${t.titulo}: tus archivos se bajan completos desde la página de tu equipo.`
      } else {
        const label = document.createElement("label")
        const caja = Object.assign(document.createElement("input"), {type: "checkbox", checked: true, value: String(i), name: "tabla"})
        const texto = document.createElement("span")
        texto.textContent = `${t.titulo} `
        const cuantos = document.createElement("em")
        cuantos.textContent = `${t.objetos.toLocaleString("es-MX")} ${t.objetos === 1 ? "objeto" : "objetos"}`
        texto.append(cuantos)
        label.append(caja, texto)
        li.append(label)
      }
      lista.append(li)
    }
    this.el.querySelector("[data-sin-datos]").hidden = publicas.length > 0
    this.el.querySelector("[data-bajar-datos]").disabled = publicas.length === 0
  },

  async descargarDatos() {
    const formato = this.el.querySelector("input[name=formato_datos]:checked")?.value || "csv"
    const elegidas = [...this.el.querySelectorAll("[data-lista-datos] input[name=tabla]:checked")].map(c => this.tablas[+c.value])
    if (!elegidas.length) {
      this.estadoDatos.textContent = "Elige al menos un acetato."
      return
    }
    const boton = this.el.querySelector("[data-bajar-datos]")
    boton.disabled = true
    this.estadoDatos.textContent = "Armando el archivo..."
    try {
      const {blob, nombre} = await pedirDatos(formato, elegidas, this.servidor)
      bajar(blob, nombre)
      this.estadoDatos.textContent = `Listo: ${nombre} (${megas(blob.size)} MB).`
    } catch (error) {
      this.estadoDatos.textContent = `No se pudo: ${error.message}`
    } finally {
      boton.disabled = false
    }
  },
}
