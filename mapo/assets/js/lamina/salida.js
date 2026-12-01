import {letras, usadas} from "./componer"
import {FAMILIAS, esc, n} from "./texto"

// Salida: SVG completo con sus fuentes, lienzo, PNG y PDF; y el logo, que nunca
// sale del navegador.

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

export async function cargarTipografias(opciones) {
  const L = letras(opciones, 1)
  await Promise.all(usadas(L, opciones).map(t => document.fonts.load(`${t.peso} 12px "${t.familia}"`, "Áéíóúñ09")))
}
