import {css, bordes} from "./plano"
import {esPuntos, puntoChico, colorPoligono, opacidadPoligono} from "./peligros"
import {claseMinutos, TINTA, datosDeTabla as datosDe} from "./servicios_capa"
import {ALREDEDOR, ampliar, esEvento, eventoChico} from "./eventos"

// Mapas chicos lado a lado (/riesgos y /accesibilidad): uno por peligro o servicio,
// todos con el mismo recuadro, dibujados en lienzos 2D con lo mismo que el LiveView
// manda al plano grande ("zona" y, al mover los minutos, "estilo"). Sin mapa base:
// el contorno y los límites municipales bastan para ubicarse. Cada uno es un botón
// del servidor; aquí solo se dibuja. Sismos, volcanes y ciclones se buscan a
// kilómetros: los tres comparten un recuadro más grande, la zona ampliada.
//
// Lo que llega aquí también lo usan otros (`datosDeTabla`): con la tabla de
// Servicios, el plano grande pinta con estos minutos de todos los servicios
// (servicios_capa.js), y "Descargar" suma las tablas de la plantilla
// (`tablasDeTabla`).

// Lo que bajaban /riesgos y /accesibilidad: la gente por peligro, zona y
// municipio por municipio (sin geometría), y los minutos a cada servicio por
// AGEB y localidad con nombres que se leen. `reemplaza` es la parte del acetato
// que esta tabla sustituye (el plano de Servicios, con sus claves cortas).
export function tablasDeTabla(tipo) {
  const d = datosDe(tipo)
  if (!d) return []
  if (tipo === "riesgos") {
    return d.gente?.length ? [{nombre: "gente", titulo: "Gente por peligro", fc: {
      type: "FeatureCollection",
      // Primero qué y dónde; luego las cifras de la medida, que cambian por peligro.
      features: d.gente.map(({peligro, clave_peligro, lugar, cvegeo, medida, cerca_m, ...cifras}) =>
        ({type: "Feature", geometry: null, properties: {peligro, clave_peligro, lugar, cvegeo, medida, cerca_m, ...cifras}})),
    }}] : []
  }
  const titulos = d.titulos || {}
  return d.plano?.features.length ? [{nombre: "minutos", titulo: "AGEB y localidades: minutos a cada servicio", reemplaza: "plano", fc: {
    type: "FeatureCollection",
    features: d.plano.features.map(({geometry, properties: q}) => ({type: "Feature", geometry, properties: {
      tipo: q.t === "ageb" ? "AGEB" : "localidad", clave: q.c, poblacion: q.p,
      ...Object.fromEntries(Object.keys(titulos).map(k => [`minutos_${k}`, q.m?.[k] ?? null])),
    }})),
  }}] : []
}


const MARGEN = 6

// Grados a pixeles, con la longitud encogida a la latitud del centro.
function proyeccion([[o, s], [e, n]], ancho, alto) {
  const k = Math.cos((s + n) / 2 * Math.PI / 180)
  const escala = Math.min((ancho - 2 * MARGEN) / ((e - o) * k), (alto - 2 * MARGEN) / (n - s))
  const x0 = (ancho - (e - o) * k * escala) / 2, y0 = (alto - (n - s) * escala) / 2
  return ([lon, lat]) => [x0 + (lon - o) * k * escala, y0 + (n - lat) * escala]
}

const anillos = g => g.type === "Polygon" ? g.coordinates : g.type === "MultiPolygon" ? g.coordinates.flat() : []

function trazar(c, geometria, xy) {
  c.beginPath()
  for (const anillo of anillos(geometria)) {
    anillo.forEach((p, i) => {
      const [x, y] = xy(p)
      if (i) c.lineTo(x, y)
      else c.moveTo(x, y)
    })
    c.closePath()
  }
}

export const MapasChicos = {
  mounted() {
    this.handleEvent("zona", datos => {
      this.datos = datos
      // Los eventos llegan ya con el DOM al día: el tipo es el de la tabla abierta.
      // Se guarda con el id de su acetato: los mapas chicos de Riesgos son de tipo "peligros".
      this.el.datosTabla = {tipo: this.el.dataset.tipo === "servicios" ? "servicios" : "riesgos", datos}
      this._pedir()
    })
    // Un municipio oculto en la matriz tampoco se ve en los mapas chicos.
    this.handleEvent("municipios_tabla", ({ocultas = []}) => { this.ocultas = new Set(ocultas); this._pedir() })
    this.handleEvent("estilo", ({umbral}) => { if (this.datos) { this.datos.umbral = umbral; this._pedir() } })
    // Al mostrarse (la vista cambia) o cambiar de ancho, y con el tema.
    this.tamano = new ResizeObserver(() => this._pedir())
    this.tamano.observe(this.el)
    this.tema = new MutationObserver(() => this._pedir())
    this.tema.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme", "data-contraste", "data-daltonismo"]})
  },

  destroyed() {
    this.tamano.disconnect()
    this.tema.disconnect()
    cancelAnimationFrame(this.cuadro)
  },

  _pedir() {
    cancelAnimationFrame(this.cuadro)
    this.cuadro = requestAnimationFrame(() => this._dibujar())
  },

  _dibujar() {
    if (!this.datos || this.el.hidden || this.el.clientWidth === 0) return
    const caja = bordes(this.datos.zona)
    if (!caja) return
    for (const lienzo of this.el.querySelectorAll("canvas")) {
      const ancho = lienzo.parentElement.clientWidth
      if (!ancho) continue
      const alto = Math.round(ancho * 0.82), dpr = Math.min(window.devicePixelRatio || 1, 2)
      lienzo.width = ancho * dpr
      lienzo.height = alto * dpr
      lienzo.style.height = `${alto}px`
      const c = lienzo.getContext("2d")
      c.scale(dpr, dpr)
      const lejos = ALREDEDOR.has(lienzo.dataset.clave)
      const xy = proyeccion(lejos ? ampliar(caja, this.datos.alrededor_km || 50) : caja, ancho, alto)
      if (this.el.dataset.tipo === "servicios") this._servicio(c, lienzo.dataset.clave, xy)
      else this._peligro(c, lienzo.dataset.clave, xy, false)
      c.lineJoin = "round"
      c.strokeStyle = css("--line")
      c.lineWidth = 0.6
      for (const f of this.datos.limites?.features || []) { trazar(c, f.geometry, xy); c.stroke() }
      c.strokeStyle = css("--text")
      c.lineWidth = 1.3
      trazar(c, this.datos.zona, xy)
      c.stroke()
      if (this.el.dataset.tipo !== "servicios") this._peligro(c, lienzo.dataset.clave, xy, true)
      c.fillStyle = css("--bg")
      for (const f of this.datos.limites?.features || [])
        if (this.ocultas?.has(f.properties.cvegeo)) { trazar(c, f.geometry, xy); c.fill("evenodd") }
    }
  },

  // Las áreas debajo de los límites; los puntos, encima.
  _peligro(c, clave, xy, puntos) {
    const capa = this.datos.capas.find(x => x.clave === clave)
    if (!capa || esPuntos(clave) !== puntos) return
    for (const f of capa.datos.features) {
      if (esEvento(clave)) eventoChico(c, clave, f, xy, capa.datos.features.length, trazar)
      else if (puntos) {
        const [x, y] = xy(f.geometry.coordinates)
        puntoChico(c, clave, f.properties, x, y, capa.datos.features.length > 200 ? 2 : 3)
      } else {
        c.globalAlpha = opacidadPoligono(clave, f.properties)
        c.fillStyle = colorPoligono(clave, f.properties)
        trazar(c, f.geometry, xy)
        c.fill("evenodd")
        c.globalAlpha = 1
      }
    }
  },

  _servicio(c, clave, xy) {
    c.fillStyle = css("--f-movilidad")
    for (const f of this.datos.plano.features) {
      const k = claseMinutos(f.properties.m?.[clave], this.datos.umbral)
      if (k < 0) continue
      c.globalAlpha = TINTA[k]
      if (f.geometry.type === "Point") {
        const [x, y] = xy(f.geometry.coordinates)
        c.beginPath()
        c.arc(x, y, 1.5, 0, Math.PI * 2)
      } else trazar(c, f.geometry, xy)
      c.fill("evenodd")
    }
    c.globalAlpha = 1
  },
}
