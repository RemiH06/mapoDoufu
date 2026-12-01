import {cargar, distancia} from "../plano"

// El plano como imagen: la foto de MapLibre a la resolución de salida y el área
// que se recorta.

// ------------------------------------------------------------- plano

// Lo que se ve del plano: lo que no tapan la hoja ni la cinta.
export function recuadroVisible(map) {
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
export async function fotografiar(map, ancho, alto, razon, vista) {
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

// ------------------------------------------------------------- área

// Lo que se exporta: el recuadro del plano vivo de la vista previa y, si está
// inclinado, su centro y zoom (`ancho` es el del marco en que se vio).
export function vistaDe(map, bounds) {
  return {bounds, center: map.getCenter(), zoom: map.getZoom(), pitch: map.getPitch(), bearing: map.getBearing(), ancho: map.getContainer().clientWidth}
}

export const cajaDe = b => [[b.getWest(), b.getSouth()], [b.getEast(), b.getNorth()]]

// La foto de la vista previa no es foto: los metros por unidad y el recuadro
// salen del plano vivo, que se ve por el hueco del papel.
export function fotoPrevia(vivo) {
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
export async function planoVivo(map, contenedor, vista) {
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
