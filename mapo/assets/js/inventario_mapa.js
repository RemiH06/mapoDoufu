import {crearPlano, alListo, clics, css, escapar, fuente, quitar, bordes, margenHoja, MEXICO} from "./plano"

// Plano de /datos (docs/producto/datos.md): los estados o los municipios de uno,
// pintados por UNA fuente. Con marco (AGEB, manzanas o municipios del estado),
// más tinta, más parte cubierta; sin marco (registros sueltos, un dato por
// estado), solo hay o no hay. Sin dato, borde punteado. Nunca un conteo de fuentes.

const raiz = document.documentElement
const TINTA = [0.12, 0.32, 0.55, 0.8]
const CLASES = ["menos de la mitad", "la mitad o más", "90 % o más", "todo"]

// Clase de un lugar: -1 sin dato; 0 a 3 por la parte cubierta; 3 si solo hay o no hay.
export function clase(valor) {
  if (!valor || !valor.con) return -1
  if (!valor.total) return 3
  const p = valor.con / valor.total
  return p >= 1 ? 3 : p >= 0.9 ? 2 : p >= 0.5 ? 1 : 0
}

class Leyenda {
  onAdd() {
    this.el = document.createElement("div")
    this.el.className = "maplibregl-ctrl leyenda-acc"
    return this.el
  }
  onRemove() {
    this.el.remove()
  }
}

export const InventarioMapa = {
  mounted() {
    raiz.dataset.piel = "urbanismo"
    this.listo = crearPlano(this.el, {alTema: () => this._pintar(), margen: margenHoja}).then(({map}) => {
      this.map = map
      this.leyenda = new Leyenda()
      map.addControl(this.leyenda, "bottom-right")
      this.clic = clics(map)
      this.clic.en("inv-lugares", f => this.pushEvent("elegir", {clave: f.properties.cvegeo}))
    })
    const cuando = alListo(this, this.listo)
    this.handleEvent("plano", cuando(datos => this._recibir(datos)))
  },

  _recibir({dibujo, ...resto}) {
    const nuevo = !!dibujo
    if (dibujo) this.dibujo = dibujo
    Object.assign(this, resto)
    this._pintar()
    // Al cambiar de estado se encuadra; al cambiar de fuente o de municipio, no.
    if (nuevo) {
      const caja = this.cve_ent ? bordes(this.dibujo) : MEXICO
      if (caja) requestAnimationFrame(() => this.map.fitBounds(caja, {padding: margenHoja()}))
    }
  },

  _valor(clave) {
    if (this.nivel === "nacional") return this.pais
    // Una fuente con un dato por estado se ve igual en todos sus municipios.
    if (this.nivel === "estado" && this.cve_ent) return this.lugares[this.cve_ent]
    return this.lugares[clave]
  },

  _pintar() {
    const map = this.map
    if (!map || !this.dibujo) return
    quitar(map, "inv-")
    const tinta = css("--f-urbanismo"), linea = css("--line")
    fuente(map, "inv-f", {
      type: "FeatureCollection",
      features: this.dibujo.features.map(f => ({...f, properties: {...f.properties, k: clase(this._valor(f.properties.cvegeo))}})),
    })
    const sin = ["<", ["get", "k"], 0]
    // Sin dato también toma clics (relleno transparente).
    map.addLayer({id: "inv-lugares", type: "fill", source: "inv-f", paint: {
      "fill-color": tinta,
      "fill-opacity": ["case", sin, 0, ["match", ["get", "k"], 0, TINTA[0], 1, TINTA[1], 2, TINTA[2], TINTA[3]]],
    }})
    map.addLayer({id: "inv-borde", type: "line", source: "inv-f", filter: ["!", sin],
      paint: {"line-color": css("--bg"), "line-width": 0.6}})
    map.addLayer({id: "inv-sin", type: "line", source: "inv-f", filter: sin,
      paint: {"line-color": linea, "line-width": 0.8, "line-dasharray": [3, 3]}})
    map.addLayer({id: "inv-elegido", type: "line", source: "inv-f", filter: ["==", ["get", "cvegeo"], this.seleccion || ""],
      paint: {"line-color": css("--text"), "line-width": 2.5}})
    this._leyenda(tinta)
  },

  _leyenda(tinta) {
    const muestra = a => `<span class="muestra" style="background:color-mix(in srgb, ${tinta} ${a * 100}%, var(--bg))"></span>`
    const conMarco = ["ageb", "manzana"].includes(this.nivel) || (this.nivel === "municipio" && !this.cve_ent)
    const unidad = {ageb: "AGEB urbanas", manzana: "manzanas", municipio: "municipios"}[this.nivel]
    const filas = conMarco
      ? CLASES.map((t, i) => `<li>${muestra(TINTA[i])}${escapar(t)}</li>`)
      : [`<li>${muestra(TINTA[3])}hay</li>`]
    filas.push(`<li><span class="muestra vacia"></span>no hay o no se ha cargado</li>`)
    const que = conMarco ? `Parte de sus ${unidad} con dato` : this.nivel === "registros" ? `Con ${escapar(this.unidad)}` : "Con dato"
    this.leyenda.el.innerHTML = `<p>${escapar(this.fuente)}</p><p class="secundario">${que}</p><ul>${filas.join("")}</ul>`
  },

  destroyed() {
    this.cerrado = true
    this.map?.remove()
  },
}
