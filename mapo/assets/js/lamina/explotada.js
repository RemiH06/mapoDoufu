import {esc, n, partir, textoSVG} from "./texto"

// Vista explotada (docs/producto/mapa-completo.md): cada hoja (mapa base,
// cada acetato, las marcas) es la foto del mismo recuadro con solo sus capas,
// puesta en axonometría y separada de la de abajo. Es una transformación
// afín de cada foto: en el SVG cada hoja sigue siendo una imagen aparte, que
// se puede mover o apagar en Inkscape.

// Giro de la hoja y cuánto se aplasta en vertical (0.5: axonometría de 2:1).
const GIRO = (30 * Math.PI) / 180
const APLASTE = 0.5
// Separación entre hojas, en fracción del alto proyectado de una hoja.
const SEPARACION_MAX = 0.62
const SEPARACION_MIN = 0.3

// La matriz de una hoja de `w` x `h` a escala `s`, con su esquina de arriba en (x, y).
const matriz = (s, x, y) => [s * Math.cos(GIRO), s * APLASTE * Math.sin(GIRO), -s * Math.sin(GIRO), s * APLASTE * Math.cos(GIRO), x, y]
const aplicar = ([a, b, c, d, e, f], [x, y]) => [a * x + c * y + e, b * x + d * y + f]

// `hojas` de abajo arriba ({id, url}); `nombres` da el rótulo de cada id. Todo
// cabe en el marco (x, y, ancho, alto); los rótulos van a la izquierda, con
// una guía a la esquina de su hoja.
export function hojasSVG({hojas, nombres, x, y, ancho, alto, w, h, L, c, k}) {
  if (!hojas.length) return ""
  const margen = 14 * k
  const columna = Math.min(ancho * 0.3, 150 * k)
  // Caja de una hoja proyectada, sin escala: de su esquina izquierda a la derecha.
  const cajaW = w * Math.cos(GIRO) + h * Math.sin(GIRO)
  const cajaH = APLASTE * (w * Math.sin(GIRO) + h * Math.cos(GIRO))
  const pisos = hojas.length - 1
  const libreW = ancho - columna - 2 * margen, libreH = alto - 2 * margen
  // La separación más grande que deja la hoja al menos tan ancha como cabe.
  const sAncho = libreW / cajaW
  const sep = pisos ? Math.min(SEPARACION_MAX, Math.max(SEPARACION_MIN, (libreH / sAncho - cajaH) / (pisos * cajaH))) : 0
  const s = Math.min(sAncho, libreH / (cajaH * (1 + pisos * sep)))
  const altoTotal = s * cajaH * (1 + pisos * sep)
  const izquierda = x + columna + margen + (libreW - s * cajaW) / 2
  const arriba = y + margen + (libreH - altoTotal) / 2
  let svg = ""
  hojas.forEach((hoja, i) => {
    // La de abajo (i = 0) va hasta abajo; cada una sube una separación.
    const dy = (pisos - i) * sep * s * cajaH
    const m = matriz(s, izquierda + s * h * Math.sin(GIRO), arriba + dy)
    const base = hoja.id === "base"
    svg += `<g transform="matrix(${m.map(n).join(" ")})">`
    if (!base) svg += `<rect width="${n(w)}" height="${n(h)}" fill="${c.papel}" fill-opacity="0.18"/>`
    svg += `<image width="${n(w)}" height="${n(h)}" href="${hoja.url}" preserveAspectRatio="none"/>`
    svg += `<rect width="${n(w)}" height="${n(h)}" fill="none" stroke="${base ? c.tinta : c.tenue}" stroke-width="${base ? 1.2 : 0.8}" vector-effect="non-scaling-stroke"/>`
    svg += "</g>"
    // Rótulo a la izquierda, a la altura de la esquina izquierda de su hoja.
    const [ex, ey] = aplicar(m, [0, h])
    const renglones = partir(nombres(hoja.id), L.fila, columna - 6)
    const ty = ey - (renglones.length * L.fila.tam * 1.25) / 2
    svg += textoSVG(renglones, x + columna - 6, ty, L.fila, c.tinta, {ancla: "end"})
    svg += `<line x1="${n(x + columna - 2)}" y1="${n(ey)}" x2="${n(ex - 2)}" y2="${n(ey)}" stroke="${c.tenue}" stroke-width="0.5" stroke-dasharray="2 2"/>`
    svg += `<circle cx="${n(ex)}" cy="${n(ey)}" r="1.6" fill="${c.tinta}"/>`
  })
  return `<g data-explotada="${esc(hojas.length)}">${svg}</g>`
}
