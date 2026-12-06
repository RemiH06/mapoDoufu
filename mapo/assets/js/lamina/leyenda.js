// Colores y leyenda: lo que se lee de las cintas de los acetatos puestos.

// ------------------------------------------------------------- colores

// Los colores calculados pueden venir como rgb(), color(srgb ...) o lo que el
// navegador use (oklch): todo sale en rgb con su alfa aparte, que Inkscape y
// los visores de PDF entienden.
const lienzoColor = Object.assign(document.createElement("canvas"), {width: 1, height: 1}).getContext("2d", {willReadFrequently: true})

export function color(c) {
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

export const varCSS = (el, nombre) => getComputedStyle(el).getPropertyValue(nombre).trim()

// ------------------------------------------------------------- leyenda

export const limpio = t => (t || "").replace(/\s+/g, " ").trim()

// Lo que hay en la pila, de arriba abajo, cada acetato con su leyenda. Los
// planos sin cintas (/riesgos, /accesibilidad, /logistica) dan la suya con
// `el.laminaMapo.leyenda()` en el mismo formato: {bloques, notas}.
export function leerLeyendas() {
  const bloques = [], notas = []
  for (const pestana of document.querySelectorAll("#charola .pestana[data-capa][aria-pressed=true]")) {
    const cinta = document.getElementById(`cinta-${pestana.dataset.capa}`)
    if (!cinta) continue
    const bloque = {
      id: pestana.dataset.capa,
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

export function caja(el) {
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
