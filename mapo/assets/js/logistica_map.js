import {localeCifras} from "./preferencias"
import {crearPlano, alListo, clics, css, escapar, fuente, quitar, recuadroDePuntos, relleno, margenHoja} from "./plano"
import {conZona} from "./zona_plano"
import {muestraColor, coleccion} from "./lamina/leyenda"

// Plano de /logistica. El estado (paradas, flota, rutas, zona) vive en el
// LiveView; aquí solo se dibuja y se avisa: un clic pone una parada (o el
// depósito de la zona de reparto), el arrastre la mueve y la ficha de cada
// marca cambia su demanda, su horario, qué vehículos pueden llegar, la vuelve
// depósito o la quita. Las rutas se pintan con la tinta de su vehículo sobre un
// halo del color del papel; si dejaron de corresponder a las paradas (vigente:
// false) se quedan desvanecidas y punteadas, igual que las que salieron en
// línea recta (sin geometría de carretera). En la zona de reparto, las entregas
// sorteadas son puntos con la tinta de su vehículo; las que no entraron, huecas.

const TINTAS = ["--f-movilidad", "--f-urbanismo", "--f-demografia", "--f-comercio", "--f-seguridad"]

const raiz = document.documentElement
const cifra = (n, d = 0) => Number(n).toLocaleString(localeCifras(), {maximumFractionDigits: d})

function pin(p) {
  const tipo = p.deposito ? "deposito" : p.omitida ? "omitida" : p.ruta === null ? "pendiente" : ""
  const color = !p.deposito && p.ruta !== null ? `style="--v:var(${TINTAS[p.ruta % TINTAS.length]})"` : ""
  return `<span class="pin ${tipo}" ${color}>${escapar(String(p.etiqueta))}</span>`
}

function textoFicha(p) {
  if (p.fija) return `<div class="ficha"><b>${escapar(p.nombre)}</b>${p.deposito ? "" : `<p>Demanda ${cifra(p.demanda)}</p>`}</div>`
  const quitar = `<button type="button" class="chico" data-accion="quitar" data-id="${p.id}">Quitar</button>`
  if (p.deposito) {
    const dejar = p.quitar_deposito
      ? `<button type="button" class="chico" data-accion="dejar_deposito" data-id="${p.id}">Que sea parada</button>` : ""
    return `<div class="ficha"><b>${escapar(p.nombre)}</b><p>Sus vehículos salen y vuelven aquí.</p>
      <div class="acciones">${dejar}${quitar}</div></div>`
  }
  const v = p.ventana || {ini: "", fin: ""}
  const tipos = p.flota.length > 1
    ? `<fieldset class="tipos"><legend>Pueden llegar</legend>${p.flota.map(t =>
      `<label><input type="checkbox" data-accion="tipo_parada" data-id="${p.id}" data-tipo="${escapar(t.clave)}"
        ${p.tipos.includes(t.clave) ? "checked" : ""}> ${escapar(t.nombre)}</label>`).join("")}</fieldset>`
    : ""
  return `<div class="ficha"><b>${escapar(p.nombre)}</b>
    <div class="linea">Demanda <span class="paso">
      <button type="button" data-accion="demanda" data-id="${p.id}" data-d="-1" aria-label="Menos: demanda" ${p.demanda <= 0 ? "disabled" : ""}>−</button>
      <output class="num">${p.demanda}</output>
      <button type="button" data-accion="demanda" data-id="${p.id}" data-d="1" aria-label="Más: demanda">+</button>
    </span></div>
    <div class="linea ventana" data-id="${p.id}">Recibe de
      <input type="time" aria-label="Desde" data-campo="ini" value="${escapar(v.ini)}"> a
      <input type="time" aria-label="Hasta" data-campo="fin" value="${escapar(v.fin)}">
    </div>
    ${tipos}
    <div class="acciones">
      <button type="button" class="chico" data-accion="volver_deposito" data-id="${p.id}">Volverla depósito</button>
      ${quitar}
    </div></div>`
}

export const LogisticaMap = {
  mounted() {
    raiz.dataset.piel = "movilidad"
    this.marcadores = new Map()
    this.paradas = []
    this.rutas = []
    this.vigente = true
    this.entregas = {puntos: [], deposito: null, zona: null}
    this.deposito = null

    this.listo = crearPlano(this.el, {
      alTema: () => { this._marcas(); this._rutas(); this._entregas(); this.zonaComun.repintar() },
      margen: margenHoja,
    }).then(({map, ml}) => {
      this.map = map
      this.ml = ml
      this.clic = clics(map, {
        vacio: lugar => this.pushEvent("poner", {lat: lugar.lat, lon: lugar.lng}),
        cursor: () => "crosshair",
      })
      this.clic.cursor()
    })
    const cuando = alListo(this, this.listo)
    this.zonaComun = conZona(this, cuando)

    // Para "Descargar" (lamina.js): las paradas son marcadores HTML que la foto
    // del plano no copia; van encima como marcas, con la tinta de su ruta.
    this.el.laminaMapo = {
      leyenda: () => this._leyenda(),
      tablas: () => this._tablas(),
      marcas: () => this._marcasLamina(),
      zona: () => this.entregas.zona || this._puntos(),
    }

    // Botones de las fichas (viven dentro del mapa, en el popup).
    this.el.addEventListener("click", e => {
      const b = e.target.closest("button[data-accion]")
      if (!b) return
      const id = Number(b.dataset.id)
      if (b.dataset.accion !== "demanda") this.marcadores.get(id)?.getPopup()?.remove()
      if (b.dataset.accion === "demanda") this.pushEvent("demanda", {campo: id, d: Number(b.dataset.d)})
      else this.pushEvent(b.dataset.accion, {id})
    })
    // Escape cierra la ficha abierta (tiene campos con foco y en celular
    // acostado tapa medio plano); el foco vuelve al plano.
    this.alEscape = e => {
      if (e.key !== "Escape") return
      for (const m of this.marcadores.values()) {
        const popup = m.getPopup()
        if (popup?.isOpen()) {
          popup.remove()
          this.el.focus({preventScroll: true})
        }
      }
    }
    document.addEventListener("keydown", this.alEscape)
    // Horario y tipos: al cambiar, sin cerrar la ficha.
    this.el.addEventListener("change", e => {
      const t = e.target
      if (t.dataset.accion === "tipo_parada") {
        this.pushEvent("tipo_parada", {id: Number(t.dataset.id), tipo: t.dataset.tipo})
      } else if (t.closest(".ventana")) {
        const caja = t.closest(".ventana")
        const valor = campo => caja.querySelector(`[data-campo="${campo}"]`).value
        this.pushEvent("ventana", {id: Number(caja.dataset.id), ini: valor("ini"), fin: valor("fin")})
      }
    })

    // Pasar sobre una fila de la hoja resalta su marca, y al revés.
    this.alPasar = e => {
      const fila = e.target.closest?.("[data-fila]")
      if (fila) this._resaltar(Number(fila.dataset.fila), e.type === "mouseover")
    }
    document.addEventListener("mouseover", this.alPasar)
    document.addEventListener("mouseout", this.alPasar)

    // Sin encuadrar al poner paradas: quien hace clic ya está viendo dónde
    // la puso, y reencuadrar movería el mapa bajo el cursor.
    this.handleEvent("paradas", cuando(({paradas, vigente}) => {
      this.paradas = paradas
      this.vigente = vigente
      this._marcas()
      this._rutas()
    }))
    this.handleEvent("rutas", cuando(({rutas}) => {
      const nuevas = rutas.length && JSON.stringify(rutas) !== JSON.stringify(this.rutas)
      this.rutas = rutas
      this._rutas()
      if (nuevas) this._encuadrar()
    }))
    // La zona de reparto: su contorno lo dibuja este hook (el provisional del
    // selector sobra), y en el modo de paradas no hay zona.
    this.handleEvent("entregas", cuando(({puntos, deposito, zona}) => {
      this.entregas = {puntos, deposito, zona}
      this.zonaComun.limpiar()
      this._entregas()
    }))
  },

  // Las marcas se actualizan en su lugar (no se rehacen) para que la ficha
  // abierta no se cierre al cambiar la demanda.
  _marcas() {
    const vivas = new Set(this.paradas.map(p => p.id))
    for (const [id, m] of this.marcadores) {
      if (!vivas.has(id)) { m.remove(); this.marcadores.delete(id) }
    }
    this.paradas.forEach(p => {
      let m = this.marcadores.get(p.id)
      if (!m) {
        const el = document.createElement("div")
        el.className = "marca-parada"
        m = new this.ml.Marker({element: el, draggable: !p.fija})
          .setLngLat([p.lon, p.lat])
          // En este orden: `addTo` quita el oyente de Enter y espacio que pone `setPopup`.
          .addTo(this.map)
          .setPopup(new this.ml.Popup({offset: 16, focusAfterOpen: false, maxWidth: "300px"}))
        m.on("dragend", () => {
          const {lat, lng} = m.getLngLat()
          this.pushEvent("mover", {id: p.id, lat, lon: lng})
        })
        el.addEventListener("mouseenter", () => this._resaltar(p.id, true))
        el.addEventListener("mouseleave", () => this._resaltar(p.id, false))
        this.marcadores.set(p.id, m)
      } else {
        m.setLngLat([p.lon, p.lat])
      }
      const el = m.getElement()
      el.innerHTML = pin(p)
      el.title = p.nombre
      el.setAttribute("aria-label", p.nombre)
      el.style.zIndex = p.deposito ? 2 : 1
      // Con la ficha abierta y el foco en un campo de hora, no se rehace: se
      // perdería lo que se está escribiendo.
      const popup = m.getPopup()
      if (!popup.isOpen() || !popup.getElement()?.contains(document.activeElement)) popup.setHTML(textoFicha(p))
    })
  },

  _rutas() {
    const map = this.map
    quitar(map, "log-r")
    if (!this.rutas.length) return
    const features = this.rutas.map((r, k) => ({
      type: "Feature",
      properties: {k: (r.k ?? k) % TINTAS.length, recta: !r.geometria || !this.vigente},
      geometry: r.geometria || {type: "LineString", coordinates: r.puntos.map(([lat, lon]) => [lon, lat])},
    }))
    fuente(map, "log-rutas-f", {type: "FeatureCollection", features})
    const tinta = ["match", ["get", "k"], ...TINTAS.flatMap((t, k) => [k, css(t)]), css(TINTAS[0])]
    const recta = ["get", "recta"]
    const bordes = {"line-cap": "round", "line-join": "round"}
    const antes = map.getLayer("log-ent") ? "log-ent" : undefined
    map.addLayer({id: "log-rhalo", type: "line", source: "log-rutas-f", layout: bordes,
      paint: {"line-color": css("--bg"), "line-width": 8, "line-opacity": this.vigente ? 0.85 : 0.4}}, antes)
    map.addLayer({id: "log-ruta", type: "line", source: "log-rutas-f", filter: ["!", recta], layout: bordes,
      paint: {"line-color": tinta, "line-width": 4, "line-opacity": this.vigente ? 1 : 0.45}}, antes)
    // El guion se mide en anchos de línea: 8 y 7 px con 4 de ancho.
    map.addLayer({id: "log-recta", type: "line", source: "log-rutas-f", filter: recta,
      paint: {"line-color": tinta, "line-width": 4, "line-opacity": this.vigente ? 1 : 0.45, "line-dasharray": [2, 1.75]}}, antes)
  },

  // Zona de reparto: entregas sorteadas y el depósito, como capa (pueden ser 150).
  _entregas() {
    const map = this.map
    quitar(map, "log-ent")
    quitar(map, "log-zona")
    const {puntos, deposito, zona} = this.entregas
    if (zona) {
      fuente(map, "log-zona-f", zona)
      map.addLayer({id: "log-zona", type: "line", source: "log-zona-f",
        paint: {"line-color": css("--text"), "line-width": 2, "line-dasharray": [2, 1.5]}}, map.getLayer("log-rhalo") ? "log-rhalo" : undefined)
    }
    if (puntos.length) {
      fuente(map, "log-ent-f", {type: "FeatureCollection", features: puntos.map(([lon, lat, k]) => ({
        type: "Feature", properties: {k: k < 0 ? -1 : k % TINTAS.length}, geometry: {type: "Point", coordinates: [lon, lat]},
      }))})
      const tinta = ["match", ["get", "k"], -1, css("--bg"), ...TINTAS.flatMap((t, k) => [k, css(t)]), css(TINTAS[0])]
      map.addLayer({id: "log-ent", type: "circle", source: "log-ent-f", paint: {
        "circle-radius": ["interpolate", ["linear"], ["zoom"], 9, 3.5, 14, 6.5],
        "circle-color": tinta,
        "circle-stroke-color": ["case", ["==", ["get", "k"], -1], css("--accent"), css("--bg")],
        "circle-stroke-width": ["case", ["==", ["get", "k"], -1], 2, 1],
      }})
    }
    // El depósito, con el mismo sello que en las paradas.
    if (deposito && !this.deposito) {
      const el = document.createElement("div")
      el.className = "marca-parada"
      el.innerHTML = `<span class="pin deposito">D</span>`
      el.setAttribute("aria-label", "Depósito de la zona")
      this.deposito = new this.ml.Marker({element: el}).setLngLat(deposito).addTo(map)
    } else if (deposito) {
      this.deposito.setLngLat(deposito)
    } else if (this.deposito) {
      this.deposito.remove()
      this.deposito = null
    }
  },

  _tinta(k) {
    return k === null || k === undefined || k < 0 ? null : css(TINTAS[k % TINTAS.length])
  },

  _leyenda() {
    const filas = this.rutas.map((r, k) => ({
      muestra: muestraColor(this._tinta(r.k ?? k), "linea", {ancho: 3, guiones: !r.geometria || !this.vigente}),
      texto: [r.nombre || `Ruta ${k + 1}`, r.km != null && `${cifra(r.km, 1)} km`, r.minutos != null && `${cifra(r.minutos)} min`].filter(Boolean).join(", "),
    }))
    const deposito = {muestra: muestraColor(css("--text")), texto: "Depósito"}
    const extra = []
    if (this.entregas.zona) {
      extra.push({muestra: muestraColor(css("--text"), "linea", {ancho: 2, guiones: true}), texto: "Zona de reparto"}, deposito)
      if (this.entregas.puntos.some(([, , k]) => k < 0)) extra.push({muestra: muestraColor(css("--accent"), "contorno", {ancho: 2}), texto: "Entrega que no entró"})
    } else {
      if (this.paradas.some(p => p.deposito)) extra.push(deposito)
      if (this.paradas.some(p => p.omitida)) extra.push({muestra: muestraColor(css("--accent"), "contorno", {ancho: 2}), texto: "Parada que no entró"})
      if (this.paradas.some(p => !p.deposito && p.ruta === null && !p.omitida)) extra.push({muestra: muestraColor(css("--accent"), "contorno", {ancho: 1}), texto: "Parada sin ruta"})
    }
    return {bloques: [{titulo: "Rutas", partes: [{tipo: "filas", filas: [...filas, ...extra]}]}], notas: [], capas: ["rutas"]}
  },

  _tablas() {
    const nombreRuta = k => k === null || k === undefined || k < 0 ? "" : this.rutas[k]?.nombre || `Ruta ${k + 1}`
    const punto = ([lon, lat], properties) => ({type: "Feature", properties, geometry: {type: "Point", coordinates: [lon, lat]}})
    const tablas = []
    if (this.paradas.length) tablas.push({id: "paradas", nombre: "paradas", titulo: "Paradas", fc: {type: "FeatureCollection",
      features: this.paradas.map(p => punto([p.lon, p.lat], {
        etiqueta: String(p.etiqueta), nombre: p.nombre, deposito: p.deposito, demanda: p.deposito ? null : p.demanda,
        recibe_de: p.ventana?.ini || "", recibe_hasta: p.ventana?.fin || "",
        ruta: p.ruta_nombre ?? nombreRuta(p.ruta), no_entro: !!p.omitida,
      }))}})
    if (this.entregas.puntos.length) tablas.push({id: "entregas", nombre: "entregas", titulo: "Entregas sorteadas", fc: {type: "FeatureCollection",
      features: this.entregas.puntos.map(([lon, lat, k], i) => punto([lon, lat], {entrega: i + 1, ruta: nombreRuta(k), no_entro: k < 0}))}})
    if (this.entregas.deposito) tablas.push({id: "deposito", nombre: "deposito", titulo: "Depósito", fc: {type: "FeatureCollection",
      features: [punto(this.entregas.deposito, {nombre: "Depósito"})]}})
    if (this.rutas.length) tablas.push({id: "rutas", nombre: "rutas", titulo: "Rutas", fc: {type: "FeatureCollection",
      features: this.rutas.map((r, k) => ({type: "Feature",
        properties: {vehiculo: nombreRuta(k), km: r.km ?? null, minutos: r.minutos ?? null, linea_recta: !r.geometria, vigente: this.vigente},
        geometry: r.geometria || {type: "LineString", coordinates: r.puntos.map(([lat, lon]) => [lon, lat])}}))}})
    if (this.entregas.zona) tablas.push({id: "zona", nombre: "zona", titulo: "Zona de reparto", fc: coleccion(this.entregas.zona)})
    return tablas
  },

  _marcasLamina() {
    const marcas = this.paradas.map(p => ({
      lugar: [p.lon, p.lat], texto: String(p.etiqueta), punto: true,
      color: p.deposito ? css("--text") : this._tinta(p.ruta) || css("--accent"),
    }))
    if (this.entregas.deposito) marcas.push({lugar: this.entregas.deposito, texto: "D", punto: true, color: css("--text")})
    return marcas
  },

  _puntos() {
    const coords = [...this.paradas.map(p => [p.lon, p.lat]), ...this.entregas.puntos.map(([lon, lat]) => [lon, lat])]
    return coords.length ? {type: "MultiPoint", coordinates: coords} : null
  },

  _resaltar(id, si) {
    document.querySelector(`[data-fila="${id}"]`)?.classList.toggle("resalta", si)
    this.marcadores.get(id)?.getElement()?.querySelector(".pin")?.classList.toggle("resalta", si)
  },

  // Encuadra en el hueco que deja la hoja: a la izquierda en escritorio,
  // abajo en celular, a la derecha en celular acostado.
  _encuadrar() {
    const puntos = [
      ...this.paradas.map(p => [p.lon, p.lat]),
      ...this.entregas.puntos.map(([lon, lat]) => [lon, lat]),
      ...this.rutas.flatMap(r => r.puntos.map(([lat, lon]) => [lon, lat])),
    ]
    if (puntos.length < 2) return
    const hoja = document.getElementById("hoja").getBoundingClientRect()
    const margen = hoja.top > innerHeight / 3
      ? relleno([20, 170], [20, innerHeight - hoja.top + 20])
      : hoja.left > innerWidth / 3
        ? relleno([20, 100], [innerWidth - hoja.left + 20, 20])
        : relleno([hoja.right + 20, 60], [60, 40])
    this.map.fitBounds(recuadroDePuntos(puntos), {padding: margen, maxZoom: 14})
  },

  destroyed() {
    this.cerrado = true
    document.removeEventListener("mouseover", this.alPasar)
    document.removeEventListener("mouseout", this.alPasar)
    document.removeEventListener("keydown", this.alEscape)
    raiz.dataset.piel = "urbanismo"
    this.map?.remove()
  },
}
