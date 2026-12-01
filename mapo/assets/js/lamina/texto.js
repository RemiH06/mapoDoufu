import {color} from "./leyenda"

// Tipografías de la lámina, medir y partir renglones, y texto en SVG.

// ------------------------------------------------------------- tipografías

// Las de Mapo (priv/static/fonts), con los pesos que hay de cada una.
export const FAMILIAS = {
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

export const letra = (familia, peso, tam) => ({familia, peso: pesoCercano(familia, peso), tam})

const medidor = document.createElement("canvas").getContext("2d")

function medir(texto, t) {
  medidor.font = `${t.peso} ${t.tam}px "${t.familia}"`
  return medidor.measureText(texto).width
}

// Renglones de `texto` que caben en `ancho`. Una palabra más larga que el
// ancho (un enlace) se corta donde se pueda.
export function partir(texto, t, ancho) {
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

export const esc = t => String(t ?? "").replace(/[&<>"']/g, c =>
  ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"})[c])

export const n = v => Math.round(v * 100) / 100

export function textoSVG(renglones, x, y, t, color, {ancla = "start"} = {}) {
  if (!renglones.length) return ""
  const paso = t.tam * INTERLINEA
  const lineas = renglones.map((r, i) => `<tspan x="${n(x)}" y="${n(y + t.tam + i * paso)}">${esc(r)}</tspan>`).join("")
  return `<text font-family="${esc(t.familia)}" font-weight="${t.peso}" font-size="${n(t.tam)}" fill="${color}" text-anchor="${ancla}">${lineas}</text>`
}

export const altoTexto = (renglones, t) => renglones.length ? t.tam + (renglones.length - 1) * t.tam * INTERLINEA + t.tam * 0.3 : 0
