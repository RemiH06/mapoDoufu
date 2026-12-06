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
// persona, del tamaño del marco y a la resolución de salida. `trabajo(clon)`
// corre con el plano ya cargado; al terminar, el plano se tira.
async function conClon(map, ancho, alto, razon, vista, trabajo) {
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
    return await trabajo(clon)
  } finally {
    clon.remove()
    el.remove()
  }
}

// Se copia dentro del cuadro en que se pinta: después, algunos navegadores ya
// limpiaron el búfer de WebGL aunque se pida conservarlo. Con `fondo`, sobre
// ese color; sin él, transparente.
function copiar(clon, fondo) {
  const lienzo = clon.getCanvas()
  const copia = Object.assign(document.createElement("canvas"), {width: lienzo.width, height: lienzo.height})
  const ctx = copia.getContext("2d", {willReadFrequently: true})
  return new Promise(listo => {
    clon.once("render", () => {
      if (fondo) {
        ctx.fillStyle = fondo
        ctx.fillRect(0, 0, copia.width, copia.height)
      }
      ctx.drawImage(lienzo, 0, 0)
      listo({copia, ctx})
    })
    clon.triggerRepaint()
  })
}

const papel = () => getComputedStyle(document.documentElement).getPropertyValue("--bg") || "#fff"

const ERROR_LIENZO = "el navegador no dejó leer la imagen del plano. Pasa con la protección contra huellas digitales (Firefox o LibreWolf con resistFingerprinting, Brave): permite leer el lienzo en este sitio o usa otro navegador."

// Regresa el lienzo copiado, cuántos metros mide una unidad abajo del marco,
// las marcas en unidades del marco y el recuadro que cubre.
export function fotografiar(map, ancho, alto, razon, vista) {
  return conClon(map, ancho, alto, razon, vista, async clon => {
    const {copia, ctx} = await copiar(clon, papel())
    if (lienzoVacio(ctx, copia.width, copia.height)) throw new Error(ERROR_LIENZO)
    // La escala se mide abajo, donde va la barra; inclinado no hay una sola.
    const y = alto - 30
    const metros = vista.pitch > 0 ? null : distancia(clon.unproject([20, y]).toArray(), clon.unproject([120, y]).toArray()) / 100
    const propias = map.getContainer().laminaMapo?.marcas?.() || []
    const marcas = [...(map._marcasMapo?.paraLamina() || []), ...propias].map(m => {
      const p = clon.project(m.lugar)
      return {...m, x: p.x, y: p.y}
    }).filter(m => m.x >= 0 && m.y >= 0 && m.x <= ancho && m.y <= alto)
    return {lienzo: copia, metros, marcas, recuadro: cajaDe(clon.getBounds())}
  })
}

// Vista explotada (docs/producto/mapa-completo.md): una foto por hoja, con
// solo sus capas prendidas. La de abajo es el mapa base (con el contorno de
// la zona) sobre papel; cada acetato (`a-<id>:`) y las marcas a mano van
// transparentes. `ids` es la pila de arriba abajo; regresa las hojas de abajo
// arriba, solo las que tienen algo.
export function fotografiarHojas(map, ancho, alto, razon, vista, ids) {
  return conClon(map, ancho, alto, razon, vista, async clon => {
    const hojaDe = capa => capa.startsWith("a-") ? capa.slice(2, capa.indexOf(":")) : capa.startsWith("marcas") ? "marcas" : "base"
    const capas = clon.getStyle().layers.map(l => ({id: l.id, hoja: hojaDe(l.id), visible: l.layout?.visibility !== "none"}))
    const orden = ["base", ...[...ids].reverse(), "marcas"]
    const hojas = []
    for (const hoja of orden) {
      const suyas = capas.filter(c => c.hoja === hoja && c.visible)
      if (!suyas.length) continue
      for (const c of capas) if (c.visible) clon.setLayoutProperty(c.id, "visibility", c.hoja === hoja ? "visible" : "none")
      await new Promise(listo => clon.once("idle", listo))
      const {copia, ctx} = await copiar(clon, hoja === "base" ? papel() : null)
      if (hoja === "base" && lienzoVacio(ctx, copia.width, copia.height)) throw new Error(ERROR_LIENZO)
      // Un acetato sin nada en el recuadro (las marcas de una sesión vacía) no es hoja.
      if (hoja !== "base" && transparente(ctx, copia.width, copia.height)) continue
      hojas.push({id: hoja, lienzo: copia})
    }
    return {hojas, metros: null, marcas: [], recuadro: cajaDe(clon.getBounds())}
  })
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

function transparente(ctx, w, h) {
  const d = ctx.getImageData(0, 0, w, h).data
  for (let i = 3; i < d.length; i += 16) if (d[i] > 0) return false
  return true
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
