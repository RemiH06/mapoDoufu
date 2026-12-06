import {MEXICO} from "../plano"
import {color, leerLeyendas, varCSS} from "./leyenda"
import {altoTexto, esc, letra, n, partir, textoSVG} from "./texto"
import {hojasSVG} from "./explotada"

// La lámina como SVG: tamaños de página, piezas (escala, norte, ubicación,
// bloques de leyenda) y el acomodo de todo según el tamaño y la orientación.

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

export function pagina({tamano, orientacion}) {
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
export function letras(opciones, k) {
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
  // En la explotada, las hojas apiladas en vez del plano.
  const imagen = tomada.url
  const hojas = tomada.hojas
  let svg = ""
  if (hojas) {
    const nombres = id => id === "base" ? "Mapa base" : id === "marcas" ? "Marcas a mano"
      : bloques.find(b => b.id === id)?.titulo || id
    svg += hojasSVG({hojas, nombres, x: xp, y: yp, ancho: anchoPlano, alto: altoPlano, w: tomada.w, h: tomada.h, L, c, k: plan.k})
  } else if (imagen) {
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
  const placaW = (hojas ? 165 : 30) * plan.k + (barra.ancho ? barra.ancho + 26 * plan.k : 0) + 12
  const placaH = Math.max(34 * plan.k, barra.alto + 14)
  const px = xp + 8, py = yp + altoPlano - placaH - 8
  svg += `<rect x="${n(px)}" y="${n(py)}" width="${n(placaW)}" height="${n(placaH)}" fill="${c.papel}" fill-opacity="0.88" stroke="${c.linea}" stroke-width="0.5"/>`
  if (!hojas) svg += `<g transform="translate(${n(px + 8)} ${n(py + 5)}) scale(${n(plan.k)})">${norte(letra("IBM Plex Sans Condensed", 700, 7), c.tinta, c.papel)}</g>`
  if (barra.ancho) svg += `<g transform="translate(${n(px + 30 * plan.k + 14)} ${n(py + (placaH - barra.alto) / 2 + 2)})">${barra.svg}</g>`
  else if (tomada.metros === null) svg += textoSVG([hojas ? "Vista explotada: sin escala ni norte" : "Vista inclinada: sin escala"], hojas ? px + 8 : px + 30 * plan.k + 10, py + placaH / 2 - L.cifra.tam / 2, L.cifra, c.tenue)

  // Mapa de ubicación.
  const ub = ubicacion(frontera, tomada.recuadro, plan.ubicacion.ancho, c.tinta, c.tenue, c.acento, c.papel)
  svg += `<g transform="translate(${n(plan.ubicacion.x)} ${n(plan.ubicacion.y)})">${textoSVG(["Ubicación"], 0, 0, L.seccion, c.tinta)}<g transform="translate(0 ${n(L.seccion.tam * 1.5)})">${ub.svg}</g></g>`

  const fondo = imagen || hojas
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

export function usadas(L, opciones) {
  const set = new Map()
  for (const t of Object.values(L)) set.set(`${t.familia}|${t.peso}`, t)
  set.set("IBM Plex Sans Condensed|700", letra("IBM Plex Sans Condensed", 700, 7))
  return [...set.values()]
}
