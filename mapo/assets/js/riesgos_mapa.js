import {localeCifras} from "./preferencias"
import {crearPlano, alListo, clics, css, escapar, fuente, quitar, bordes, circulo, ficha, margenHoja} from "./plano"
import {conZona} from "./zona_plano"
import {cargarPeligros, pintarPeligro, textoPeligro, iconoHtml, tintaDe, tintaVar, coloresDe, esPuntos} from "./peligros"
import {muestraColor, coleccion} from "./lamina/leyenda"
import {ALREDEDOR, ampliar} from "./eventos"

// Plano de /riesgos. El LiveView decide la zona y manda lo que hay que dibujar:
// "previa" (el círculo antes de consultar), "zona" (el contorno y una capa por
// peligro) y "solo" (el peligro elegido en la hoja, o ninguno). Un clic en el
// plano propone el centro de un círculo. Cada capa se prende y apaga sola en la
// leyenda: nunca se suman.

const raiz = document.documentElement

// Leyenda y control a la vez: cada peligro con su ícono, su casilla y cuántos hay.
class ControlCapas {
  constructor(alCambiar) {
    this.alCambiar = alCambiar
  }
  onAdd() {
    this.el = document.createElement("details")
    this.el.className = "maplibregl-ctrl control-capas"
    this.el.hidden = true
    this.el.addEventListener("change", e => this.alCambiar(e.target.value, e.target.checked))
    return this.el
  }
  onRemove() {
    this.el.remove()
  }
  poner(capas, visibles) {
    this.el.hidden = capas.length === 0
    const colores = coloresDe([...visibles])
    this.el.innerHTML = `<summary>En el plano</summary>` + capas.map(({clave, titulo, datos}) =>
      `<label><input type="checkbox" value="${escapar(clave)}" ${visibles.has(clave) ? "checked" : ""}>
        ${iconoHtml(clave, tintaDe(clave))} <span>${escapar(titulo)}${esPuntos(clave) ? ` (${(datos.total ?? datos.features.length).toLocaleString(localeCifras())})` : ""}</span></label>`).join("") +
      (colores.length ? `<ul class="control-colores">${colores.map(([v, t, hueco]) =>
        `<li><span class="muestra${hueco ? " hueca" : ""}" style="--color:var(${v})"></span>${t}</li>`).join("")}</ul>` : "")
  }
}

export const RiesgosMapa = {
  mounted() {
    raiz.dataset.piel = "laboral"
    cargarPeligros(this.el)
    this.capas = []
    this.visibles = new Set()
    this.listo = crearPlano(this.el, {alTema: () => { this._pintar(); this.zonaComun.repintar() }, margen: margenHoja}).then(({map, ml}) => {
      this.map = map
      this.ml = ml
      this.control = new ControlCapas((clave, si) => {
        if (si) this.visibles.add(clave)
        else this.visibles.delete(clave)
        this._visibilidad()
      })
      map.addControl(this.control, "top-right")
      this.clic = clics(map, {
        vacio: lugar => this.pushEvent("punto", {lat: lugar.lat, lon: lugar.lng}),
        cursor: () => "crosshair",
      })
      this.clic.cursor()
    })
    const cuando = alListo(this, this.listo)
    this.zonaComun = conZona(this, cuando)

    // Para "Descargar" (lamina.js): la leyenda es lo prendido en el plano; los
    // datos, la zona y todos los peligros consultados, aunque estén apagados.
    this.el.laminaMapo = {
      leyenda: () => this._leyenda(),
      tablas: () => !this.zona ? [] : [
        {id: "zona", nombre: "zona", titulo: "Zona consultada", fc: coleccion(this.zona)},
        ...this.capas.map(({clave, titulo, datos}) => ({id: clave, nombre: clave, titulo, fc: datos})),
      ],
      zona: () => this.zona,
    }

    this.handleEvent("previa", cuando(({lat, lon, radio_m}) => {
      this.previa = circulo([lon, lat], radio_m)
      this._pintarPrevia()
    }))
    this.handleEvent("zona", cuando(datos => this._dibujar(datos)))
    this.handleEvent("solo", cuando(({clave}) => {
      this._elegir(clave)
      this._visibilidad()
      // Sismos, volcanes y ciclones se buscan a kilómetros: se aleja para verlos.
      const caja = this.zona && bordes(this.zona)
      if (ALREDEDOR.has(clave) && caja) this.map.fitBounds(ampliar(caja, this.alrededor || 50), {padding: margenHoja()})
    }))
  },

  // Con uno elegido, solo ese. Sin elegir, los de puntos: los de áreas (acuíferos,
  // sequía, ANP) taparían todo, y los de alrededor caen lejos de la zona.
  _elegir(clave) {
    this.visibles = new Set(this.capas.map(c => c.clave).filter(c => clave ? c === clave : esPuntos(c) && !ALREDEDOR.has(c)))
  },

  // Un bloque "En el plano" con la zona y los peligros de un solo color; los de
  // varios (semáforo, sequía) llevan bloque propio.
  _leyenda() {
    const sueltos = this.zona ? [{muestra: muestraColor(css("--text"), "contorno", {ancho: 2.5}), texto: "Zona consultada"}] : []
    const propios = []
    const capas = this.capas.filter(c => this.visibles.has(c.clave))
    for (const {clave, titulo, datos} of capas) {
      const cuantos = esPuntos(clave) ? ` (${(datos.total ?? datos.features.length).toLocaleString(localeCifras())})` : ""
      const colores = coloresDe([clave])
      if (colores.length > 1) propios.push({titulo: titulo + cuantos, partes: [{tipo: "filas", filas: colores.map(([v, texto, hueco]) =>
        ({muestra: muestraColor(css(v), hueco ? "contorno" : "caja", {ancho: 2}), texto}))}]})
      else sueltos.push({muestra: muestraColor(css(colores[0]?.[0] || tintaVar(clave))), texto: titulo + cuantos})
    }
    const bloques = sueltos.length ? [{titulo: "En el plano", partes: [{tipo: "filas", filas: sueltos}]}, ...propios] : propios
    return {bloques, notas: [], capas: capas.map(c => c.clave)}
  },

  _visibilidad() {
    for (const {clave} of this.capas) {
      const v = this.visibles.has(clave) ? "visible" : "none"
      for (const id of [`r-${clave}`, `r-${clave}-borde`]) if (this.map.getLayer(id)) this.map.setLayoutProperty(id, "visibility", v)
    }
    this.control.poner(this.capas, this.visibles)
  },

  _pintarPrevia() {
    const map = this.map
    quitar(map, "previa")
    if (!this.previa) return
    fuente(map, "previa-f", this.previa)
    map.addLayer({id: "previa", type: "line", source: "previa-f",
      paint: {"line-color": css("--accent"), "line-width": 2, "line-dasharray": [3, 3]}})
  },

  _dibujar({zona, limites, capas, solo, alrededor_km}) {
    this.previa = null
    this.alrededor = alrededor_km
    this.zonaComun.limpiar()
    this.zona = zona
    this.limites = limites
    this.capas = capas
    this._elegir(solo)
    this._pintar()
    const caja = bordes(zona)
    // La hoja puede acabar de cambiar de ancho (lista o matriz). Abierta, la
    // leyenda tapaba los datos donde el plano es angosto.
    requestAnimationFrame(() => {
      const hoja = document.getElementById("hoja").getBoundingClientRect()
      this.control.el.open = window.innerWidth - hoja.right > 700
      if (caja) this.map.fitBounds(ALREDEDOR.has(solo) ? ampliar(caja, alrededor_km || 50) : caja, {padding: margenHoja()})
    })
  },

  _pintar() {
    const map = this.map
    if (!map) return
    this._pintarPrevia()
    quitar(map, "r-")
    this.clic.fuera("r-")
    if (!this.zona) return
    quitar(map, "zona")
    fuente(map, "zona-l-f", this.limites)
    fuente(map, "zona-f", this.zona)
    // Las áreas debajo de los límites y los puntos encima de todo.
    const poner = capa => {
      for (const id of [].concat(pintarPeligro(map, "r-", capa, this.visibles.has(capa.clave))))
        this.clic.en(id, (f, lugar) => ficha(map, this.ml, lugar, textoPeligro(capa.clave, capa.datos.features[f.properties._i].properties)))
    }
    this.capas.filter(c => !esPuntos(c.clave)).forEach(poner)
    map.addLayer({id: "zona-l", type: "line", source: "zona-l-f", paint: {"line-color": css("--line"), "line-width": 1}})
    map.addLayer({id: "zona", type: "line", source: "zona-f", paint: {"line-color": css("--text"), "line-width": 2.5}})
    this.capas.filter(c => esPuntos(c.clave)).forEach(poner)
    this._visibilidad()
  },

  destroyed() {
    this.cerrado = true
    this.map?.remove()
  },
}
