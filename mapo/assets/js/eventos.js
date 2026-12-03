import {localeCifras} from "./preferencias"
import {css, escapar, fuente} from "./plano"

// Lo que ha pasado cerca (sesión 32, MapoWeb.Eventos) en el plano de /riesgos, en el
// acetato "Riesgos" de /mapa y en los mapas chicos. Como los peligros
// (peligros.js), cada uno con su figura, que basta sin color: hexágono, sismo
// (más grande con más magnitud); triángulo de punta abajo, movimiento en masa;
// pentágono, hundimiento, y línea, grieta; trapecio, volcán (hueco si no está
// activo ni durmiente); línea por categoría y aspa en el toque en tierra, ciclón;
// el municipio relleno, declaratoria.

export const EVENTOS = new Set(["sismos", "masa", "subsidencia", "volcanes", "ciclones", "declaratorias"])
// Se buscan a kilómetros: no se prenden solos y piden un recuadro más grande.
export const ALREDEDOR = new Set(["sismos", "volcanes", "ciclones"])
export const esEvento = clave => EVENTOS.has(clave)

const ZOOM_ICONO = 12
const FIGURA = {sismos: "hexagono", masa: "triangulo_inv", subsidencia: "pentagono", volcanes: "trapecio", ciclones: "aspa"}
const TINTA = {sismos: "--e-sismo", masa: "--e-masa", subsidencia: "--e-subsidencia", volcanes: "--e-volcan",
  declaratorias: "--e-declaratoria"}
const TONOS = {ciclones: ["c0", "c1", "c3", "c4"], volcanes: ["vivo", "hueco"]}

// Categoría de Saffir-Simpson en cuatro tintas: depresión o tormenta, 1 y 2, 3, 4 y 5.
export const claseCiclon = cat => !cat ? 0 : cat <= 2 ? 1 : cat === 3 ? 3 : 4
const tintaCiclon = k => css(`--e-ciclon-${k}`)

const tonoDe = (clave, p) => clave === "ciclones" ? `c${claseCiclon(p.categoria)}`
  : clave === "volcanes" ? (["Activo", "Durmiente"].includes(p.condicion) ? "vivo" : "hueco") : "u"
const colorDe = (clave, tono) => clave === "ciclones" ? tintaCiclon(tono.slice(1)) : css(TINTA[clave])

function poligono(c, puntos) {
  puntos.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y))
  c.closePath()
}

const regular = (x, y, r, n, giro) =>
  Array.from({length: n}, (_, i) => [x + r * Math.cos(giro + i * 2 * Math.PI / n), y + r * Math.sin(giro + i * 2 * Math.PI / n)])

export function trazarEvento(c, figura, x, y, r) {
  c.beginPath()
  if (figura === "hexagono") poligono(c, regular(x, y, r * 1.12, 6, 0))
  else if (figura === "pentagono") poligono(c, regular(x, y, r * 1.12, 5, -Math.PI / 2))
  else if (figura === "triangulo_inv") poligono(c, [[x - r * 1.12, y - r * 0.85], [x + r * 1.12, y - r * 0.85], [x, y + r * 1.15]])
  else if (figura === "trapecio") poligono(c, [[x - r * 0.5, y - r * 0.85], [x + r * 0.5, y - r * 0.85], [x + r * 1.2, y + r * 0.85], [x - r * 1.2, y + r * 0.85]])
  else {
    // Aspa: una cruz de brazos de ancho 0.5 r, girada 45°.
    const a = r * 0.27, l = r * 1.15, k = Math.SQRT1_2
    const cruz = [[-a, -l], [a, -l], [a, -a], [l, -a], [l, a], [a, a], [a, l], [-a, l], [-a, a], [-l, a], [-l, -a], [-a, -a]]
    poligono(c, cruz.map(([u, v]) => [x + (u - v) * k, y + (u + v) * k]))
  }
}

// La figura con su halo; con `trazos`, su ícono adentro.
function imagen(clave, tono, r, trazos) {
  const escala = 2, lado = Math.ceil(r * 2.7 + 4)
  const lienzo = document.createElement("canvas")
  lienzo.width = lienzo.height = lado * escala
  const c = lienzo.getContext("2d")
  c.scale(escala, escala)
  const color = colorDe(clave, tono), m = lado / 2, hueco = tono === "hueco"
  trazarEvento(c, FIGURA[clave], m, m, r)
  c.lineWidth = hueco ? 5 : 3
  c.strokeStyle = css("--bg")
  c.stroke()
  c.fillStyle = hueco ? css("--bg") : color
  c.fill()
  if (hueco) {
    c.lineWidth = 2
    c.strokeStyle = color
    c.stroke()
  }
  if (trazos && clave !== "ciclones") {
    const ancho = r * 1.05
    c.translate(m - ancho / 2, m - ancho / 2 + (clave === "volcanes" ? r * 0.15 : clave === "masa" ? -r * 0.15 : 0))
    c.scale(ancho / 15, ancho / 15)
    c.fillStyle = hueco ? color : css("--bg")
    for (const d of trazos) c.fill(new Path2D(d))
  }
  return c.getImageData(0, 0, lienzo.width, lienzo.height)
}

const coleccion = features => ({type: "FeatureCollection", features})

// Pone las capas de un evento con el prefijo `p`; regresa los ids que toman clics.
// Las líneas (grietas, trayectorias) van en `<id>-borde`, debajo de los puntos.
export function pintarEvento(map, p, {clave, datos}, visible, trazos) {
  const id = `${p}${clave}`, layout = {visibility: visible ? "visible" : "none"}
  const todas = datos.features.map((f, i) => ({type: "Feature", geometry: f.geometry, properties: {
    _i: i, t: tonoDe(clave, f.properties), m: f.properties.magnitud || 0, k: claseCiclon(f.properties.categoria),
    n: f.properties.cuenta || 0}}))
  if (clave === "declaratorias") {
    fuente(map, `${id}-f`, coleccion(todas))
    map.addLayer({id, type: "fill", source: `${id}-f`, layout,
      paint: {"fill-color": css(TINTA.declaratorias), "fill-opacity": ["case", [">", ["get", "n"], 0], 0.3, 0.04]}})
    map.addLayer({id: `${id}-borde`, type: "line", source: `${id}-f`, layout,
      paint: {"line-color": css(TINTA.declaratorias), "line-width": 1.2}})
    return [id]
  }
  const ids = []
  const lineas = todas.filter(f => f.geometry.type !== "Point")
  if (lineas.length) {
    fuente(map, `${id}-l`, coleccion(lineas))
    const ciclon = clave === "ciclones"
    map.addLayer({id: `${id}-borde`, type: "line", source: `${id}-l`,
      layout: {...layout, "line-cap": "round", "line-join": "round"},
      paint: {
        "line-color": ciclon ? ["match", ["get", "k"], 1, tintaCiclon(1), 3, tintaCiclon(3), 4, tintaCiclon(4), tintaCiclon(0)]
          : css(TINTA[clave]),
        "line-width": ciclon ? ["match", ["get", "k"], 0, 1.5, 1, 2.5, 3, 3.5, 4.5] : 2.5,
      }})
    ids.push(`${id}-borde`)
  }
  for (const tono of TONOS[clave] || ["u"]) {
    for (const [sufijo, r, iconos] of [["s", 5, null], ["g", 11, trazos]]) {
      const nombre = `evento-${clave}-${tono}-${sufijo}`
      if (map.hasImage(nombre)) map.removeImage(nombre)
      map.addImage(nombre, imagen(clave, tono, r, iconos), {pixelRatio: 2})
    }
  }
  fuente(map, `${id}-f`, coleccion(todas.filter(f => f.geometry.type === "Point")))
  const base = ["concat", `evento-${clave}-`, ["get", "t"]]
  map.addLayer({id, type: "symbol", source: `${id}-f`, layout: {
    ...layout,
    "icon-image": ["step", ["zoom"], ["concat", base, "-s"], ZOOM_ICONO, ["concat", base, "-g"]],
    "icon-size": clave === "sismos" ? ["interpolate", ["linear"], ["get", "m"], 4, 0.7, 6, 1.1, 8, 1.7] : 1,
    "icon-allow-overlap": true,
    "icon-ignore-placement": true,
    // Los sismos fuertes encima de los chicos.
    "symbol-sort-key": clave === "sismos" ? ["get", "m"] : 0,
  }})
  return [id, ...ids]
}

// Un evento en un mapa chico (mapas_chicos.js); `n` es cuántos hay.
export function eventoChico(c, clave, f, xy, n, trazar) {
  const p = f.properties, g = f.geometry
  if (clave === "declaratorias") {
    c.globalAlpha = p.cuenta > 0 ? 0.35 : 0.06
    c.fillStyle = css(TINTA.declaratorias)
    trazar(c, g, xy)
    c.fill("evenodd")
    c.globalAlpha = 1
    return
  }
  const tono = tonoDe(clave, p), color = colorDe(clave, tono)
  if (g.type === "LineString" || g.type === "MultiLineString") {
    c.strokeStyle = color
    c.lineWidth = clave === "ciclones" ? [1, 1.6, 2.2, 2.8][[0, 1, 3, 4].indexOf(claseCiclon(p.categoria))] : 1.4
    c.beginPath()
    for (const linea of g.type === "LineString" ? [g.coordinates] : g.coordinates) {
      linea.forEach((q, i) => { const [x, y] = xy(q); i ? c.lineTo(x, y) : c.moveTo(x, y) })
    }
    c.stroke()
    return
  }
  const [x, y] = xy(g.coordinates)
  const r = clave === "sismos" ? Math.max(1.5, (p.magnitud - 3) * 1.1) : n > 200 ? 2 : 3
  trazarEvento(c, FIGURA[clave], x, y, r)
  if (tono === "hueco") {
    c.lineWidth = 1.2
    c.strokeStyle = color
    c.stroke()
  } else {
    c.fillStyle = color
    c.fill()
  }
}

// El recuadro de la zona ampliado `km` hacia cada lado.
export function ampliar([[o, s], [e, n]], km) {
  const dlat = km / 111, dlon = km / (111 * Math.cos((s + n) / 2 * Math.PI / 180))
  return [[o - dlon, s - dlat], [e + dlon, n + dlat]]
}

const numero = (n, d = 0) => Number(n).toLocaleString(localeCifras(), {maximumFractionDigits: d})
const km = x => x < 0.05 ? "dentro de la zona" : `a ${numero(x, x < 10 ? 1 : 0)} km de la zona`

export function textoEvento(clave, p) {
  const filas = {
    sismos: () => [`<b>Sismo de magnitud ${numero(p.magnitud, 1)}</b>`, escapar(p.fecha), km(p.km), escapar(p.catalogo)],
    masa: () => [`<b>Movimiento en masa</b>`, escapar([p.tipo, p.clase].filter(Boolean).join(", ")),
      p.anio ? `Año: ${escapar(p.anio)}` : "Sin año en el inventario"],
    subsidencia: () => [`<b>${p.capa === "subsidencia_linea" ? "Grieta" : "Hundimiento"}</b>`,
      `Causa: ${escapar(p.causa || "sin dato")}`, `Intensidad: ${escapar(p.intensidad || "sin dato")}`],
    volcanes: () => [`<b>${escapar(p.nombre || "Volcán sin nombre")}</b>`, escapar(p.tipo),
      escapar(p.condicion || "Sin condición en el inventario"), km(p.km)],
    ciclones: () => [`<b>${escapar(p.nombre === "UNNAMED" ? "Sin nombre" : p.nombre)}</b> (${escapar(p.fecha)})`,
      escapar(p.fuerza), p.tipo === "toque" ? "Tocó tierra aquí" : `Pasó ${km(p.km)}`],
    declaratorias: () => [`<b>${escapar(p.nombre)}</b>`, `${escapar(p.detalle)} de 2018 a 2025`],
  }[clave]
  return filas ? filas().filter(Boolean).join("<br>") : ""
}
