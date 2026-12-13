import {cargar, bordes} from "./plano"
import {componer, pagina} from "./lamina/componer"
import {pedirDatos, tablasPuestas} from "./lamina/datos"
import {cajaDe, fotoPrevia, fotografiar, fotografiarHojas, planoVivo, recuadroVisible, vistaDe} from "./lamina/foto"
import {caja, leerLeyendas} from "./lamina/leyenda"
import {cargarTipografias, leerLogo, lienzoDe, pdfDe, pngDe, svgCompleto} from "./lamina/salida"

// Mapa completo (docs/producto/mapa-completo.md): el plano de /mapa compuesto
// como lámina, con título, leyenda, escala gráfica, norte, mapa de ubicación,
// fuentes con su versión, atribución de OpenStreetMap, autor y notas de
// método. Todo se arma aquí, en el navegador: la lámina es un SVG (texto y
// leyenda vectoriales, el plano como imagen a la resolución de salida) y de
// él salen el PNG (el SVG pintado en un lienzo) y el PDF (ese lienzo en JPEG
// dentro de un PDF de una página). El logo nunca sale del navegador.
//
// La leyenda se lee de las cintas de los acetatos puestos: son las mismas que
// ve la persona, con los colores ya calculados. Lo que el DOM no tiene (cada
// fuente con su versión, el enlace permanente, el equipo) lo da el servidor
// con el evento "lamina".
// ------------------------------------------------------------- hook

const PREFERENCIAS = "mapo:lamina"
const logoClave = equipo => `mapo:lamina:logo:${equipo || "personal"}`

const leerLocal = (clave, otro) => {
  try { return JSON.parse(localStorage.getItem(clave)) ?? otro } catch { return otro }
}
const guardarLocal = (clave, valor) => {
  try { localStorage.setItem(clave, JSON.stringify(valor)); return true } catch { return false }
}

const nombreArchivo = (titulo, tamano) =>
  `${(titulo || "mapa").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60) || "mapa"}-${tamano}`

const megas = bytes => (bytes / 1048576).toLocaleString("es-MX", {maximumFractionDigits: 1})

function bajar(blob, nombre) {
  const url = URL.createObjectURL(blob)
  const a = Object.assign(document.createElement("a"), {href: url, download: nombre})
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 60000)
}

const sinDeclaracion = svg => svg.replace(/^<\?xml[^>]*>\s*/, "")

// El diálogo "Descargar" (MapoWeb.Descarga): pestaña Mapa (la lámina en PNG,
// PDF o SVG) y pestaña Datos (las tablas de los acetatos). Se abre con
// cualquier botón [data-abrir-lamina]. `data-plano` dice de qué plano sale; si
// ese plano trae `laminaMapo` ({leyenda, tablas, marcas, zona}), de ahí salen
// la leyenda, los datos, las marcas encima y "Toda la zona"; si no, de las
// cintas y la charola de /mapa.
export const Lamina = {
  mounted() {
    this.dialogo = this.el.querySelector("dialog")
    this.form = this.el.querySelector("[data-form-mapa]")
    this.hoja = this.el.querySelector("[data-hoja]")
    this.capaViva = this.el.querySelector("[data-vivo]")
    this.estado = this.el.querySelector("[data-estado]")
    this.estadoDatos = this.el.querySelector("[data-estado-datos]")
    this.generacion = 0
    this.logo = null
    this.alAbrir = e => { if (e.target.closest("[data-abrir-lamina]")) this.abrir() }
    document.addEventListener("click", this.alAbrir)

    for (const [nombre, valor] of Object.entries(leerLocal(PREFERENCIAS, {}))) {
      const campo = this.form.elements[nombre]
      if (campo && typeof valor === "string") campo.value = valor
    }

    let espera = null
    this.form.addEventListener("input", e => {
      if (e.target.name === "logo") return
      this.ajustar()
      clearTimeout(espera)
      espera = setTimeout(() => this.previa(), 350)
    })
    this.form.addEventListener("submit", e => e.preventDefault())
    this.form.addEventListener("change", async e => {
      if (e.target.name !== "logo" || !e.target.files[0]) return
      try {
        this.logo = await leerLogo(e.target.files[0])
        if (!guardarLocal(logoClave(this.servidor?.equipo), this.logo)) this.avisar("El logo sirve en esta lámina; es muy grande para recordarlo en este navegador.")
        this.ajustar()
        this.previa()
      } catch (error) {
        this.avisar(error.message)
      } finally {
        e.target.value = ""
      }
    })
    this.el.querySelector("[data-quitar-logo]").addEventListener("click", () => {
      this.logo = null
      try { localStorage.removeItem(logoClave(this.servidor?.equipo)) } catch {}
      this.ajustar()
      this.previa()
    })
    for (const boton of this.el.querySelectorAll("[data-formato]"))
      boton.addEventListener("click", () => this.descargar(boton.dataset.formato))
    this.el.querySelector("[data-encuadre=pantalla]").addEventListener("click", () => this.encuadrar(recuadroVisible(this.plano())))
    this.el.querySelector("[data-encuadre=zona]").addEventListener("click", () => {
      const propia = this.contenedor()?.laminaMapo?.zona
      const zona = propia ? propia() : this.plano()?.getSource("zsel-f")?.serialize()?.data
      const caja = zona && bordes(zona)
      if (caja) this.encuadrar(caja, 12)
      else this.avisar("No hay una zona elegida: el área es lo que se ve en la pantalla.")
    })
    this.el.querySelector("[data-cerrar]").addEventListener("click", () => this.dialogo.close())
    const pestanas = [...this.el.querySelectorAll("[role=tab]")]
    for (const t of pestanas) {
      t.addEventListener("click", () => this.pestana(t.dataset.pestana))
      // Flechas entre pestañas, como pide el patrón de ARIA.
      t.addEventListener("keydown", e => {
        if (!["ArrowLeft", "ArrowRight"].includes(e.key)) return
        const otra = pestanas[(pestanas.indexOf(t) + (e.key === "ArrowRight" ? 1 : -1) + pestanas.length) % pestanas.length]
        otra.focus()
        this.pestana(otra.dataset.pestana)
      })
    }
    this.el.querySelector("[data-bajar-datos]").addEventListener("click", () => this.descargarDatos())
    this.el.querySelector("[name=incluir_oculto]").addEventListener("change", () => this.listarDatos())
    // Si la ventana cambia, la hoja cambia de tamaño y el plano vivo la sigue.
    this.observador = new ResizeObserver(() => { if (this.vivo) this.acomodarVivo() })
    this.observador.observe(this.capaViva.parentElement)
    this.dialogo.addEventListener("close", () => {
      this.generacion++
      this.vivo?.remove()
      this.vivo = null
      this.cacheHojas = null
      this.hoja.replaceChildren()
    })
  },

  destroyed() {
    document.removeEventListener("click", this.alAbrir)
    this.observador?.disconnect()
    this.vivo?.remove()
  },

  opciones() {
    const o = Object.fromEntries([...new FormData(this.form).entries()].filter(([k]) => k !== "logo"))
    return {...o, logo: o.modo === "infografia" ? this.logo : null}
  },

  explotada() {
    return this.opciones().vista === "explotada" && !!this.el.querySelector("[name=vista]")
  },

  // La pila de acetatos de arriba abajo, para las hojas de la explotada.
  pila() {
    return this.leyenda().bloques.map(b => b.id).filter(Boolean)
  },

  // Las hojas de la vista previa tardan: se reusan mientras no cambien el
  // área, el tamaño del marco ni la pila.
  async hojasPrevia(ancho, alto) {
    const pila = this.pila()
    const clave = JSON.stringify([this.vista.bounds, ancho, alto, pila])
    if (this.cacheHojas?.clave !== clave) {
      const f = await fotografiarHojas(this.plano(), ancho, alto, 1, this.vista, pila)
      this.cacheHojas = {clave, valor: {...f, w: ancho, h: alto, hojas: f.hojas.map(h => ({id: h.id, url: h.lienzo.toDataURL("image/png")}))}}
    }
    return this.cacheHojas.valor
  },

  // La orientación no aplica a la de redes; lo de infografía, solo en ella.
  ajustar() {
    const o = this.opciones()
    this.el.querySelector("[data-orientacion]").disabled = o.tamano === "social"
    this.el.querySelector("[data-infografia]").hidden = o.modo !== "infografia"
    const {titulo, bajada, notas, logo, ...resto} = o
    guardarLocal(PREFERENCIAS, resto)
    this.el.querySelector("[data-quitar-logo]").hidden = !this.logo
  },

  avisar(texto) {
    this.estado.textContent = texto
  },

  contenedor() {
    return document.getElementById(this.el.dataset.plano || "mapa-tecnico")
  },

  plano() {
    return this.contenedor()?.planoMapo
  },

  leyenda() {
    return this.contenedor()?.laminaMapo?.leyenda?.() || leerLeyendas()
  },

  pestana(cual) {
    for (const t of this.el.querySelectorAll("[role=tab]")) {
      const activa = t.dataset.pestana === cual
      t.setAttribute("aria-selected", String(activa))
      t.tabIndex = activa ? 0 : -1
      this.el.querySelector(`#${t.getAttribute("aria-controls")}`).hidden = !activa
    }
    if (cual === "datos") this.listarDatos()
    else this.previa()
  },

  abrir() {
    const map = this.plano()
    if (!map) return
    this.pushEvent("lamina", {}, servidor => {
      this.servidor = servidor
      this.vista = vistaDe(map, recuadroVisible(map))
      this.logo = leerLocal(logoClave(servidor.equipo), null)
      const titulo = this.form.elements.titulo
      if (!titulo.value || titulo.value === this.tituloPrevio) titulo.value = servidor.lugar
      this.tituloPrevio = servidor.lugar
      const autor = this.form.elements.autor
      if (!autor.value && servidor.equipo) autor.value = servidor.equipo
      this.ajustar()
      this.avisar("")
      this.estadoDatos.textContent = ""
      this.dialogo.showModal()
      this.pestana("mapa")
    })
  },

  // El área: se mueve el plano vivo; los botones lo llevan a la pantalla o a la zona.
  encuadrar(caja, relleno = 0) {
    if (!this.vivo) return
    this.vivo.fitBounds(caja, {padding: relleno, animate: false})
    this.vista = vistaDe(this.vivo, cajaDe(this.vivo.getBounds()))
    this.previa()
  },

  async previa() {
    if (!this.dialogo.open || this.el.querySelector("#panel-mapa").hidden) return
    const yo = ++this.generacion
    const opciones = this.opciones()
    this.hoja.setAttribute("aria-busy", "true")
    try {
      await cargarTipografias(opciones)
      const {frontera} = await cargar()
      // La explotada se ve ya compuesta (con fotos a 96 ppp); el área se mueve en planta.
      const explotada = this.explotada()
      this.capaViva.hidden = explotada
      if (explotada) {
        this.avisar("Armando las hojas...")
        const lamina = await componer(opciones, this.servidor, (w, h) => this.hojasPrevia(w, h), frontera, this.leyenda())
        if (yo !== this.generacion) return
        this.hoja.innerHTML = sinDeclaracion(await svgCompleto(lamina, {incrustar: false}))
        this.avisar("Para mover el área, vuelve a «En planta».")
        return
      }
      if (this.estado.textContent.startsWith("Para mover el área")) this.avisar("")
      const primera = !this.vivo
      // La primera vez no hay plano vivo: la composición dice dónde va el marco
      // y la escala sale en la segunda vuelta.
      const foto = this.vivo ? fotoPrevia(this.vivo) : async () => ({url: null, metros: null, marcas: [], recuadro: this.vista.bounds})
      const lamina = await componer(opciones, this.servidor, foto, frontera, this.leyenda())
      if (yo !== this.generacion) return
      this.hoja.innerHTML = sinDeclaracion(await svgCompleto(lamina, {incrustar: false}))
      await this.acomodarVivo()
      if (primera && this.vivo && yo === this.generacion) {
        const otra = await componer(opciones, this.servidor, fotoPrevia(this.vivo), frontera, this.leyenda())
        if (yo === this.generacion) this.hoja.innerHTML = sinDeclaracion(await svgCompleto(otra, {incrustar: false}))
      }
    } catch (error) {
      if (yo === this.generacion) this.avisar(`No se pudo armar la vista previa: ${error.message}`)
    } finally {
      if (yo === this.generacion) this.hoja.removeAttribute("aria-busy")
    }
  },

  // El plano vivo, debajo del hueco del papel.
  async acomodarVivo() {
    const marco = this.hoja.querySelector("[data-marco]")
    if (!marco) return
    const caja = marco.getBoundingClientRect(), base = this.capaViva.parentElement.getBoundingClientRect()
    Object.assign(this.capaViva.style, {
      left: `${caja.left - base.left}px`, top: `${caja.top - base.top}px`,
      width: `${caja.width}px`, height: `${caja.height}px`,
    })
    if (!this.vivo) {
      const vivo = await planoVivo(this.plano(), this.capaViva, this.vista)
      if (!this.dialogo.open) return vivo.remove()
      this.vivo = vivo
      let espera = null
      // Solo lo que mueve la persona cambia el área (no el encuadre de código).
      vivo.on("moveend", e => {
        if (!e.originalEvent) return
        this.vista = vistaDe(vivo, cajaDe(vivo.getBounds()))
        clearTimeout(espera)
        espera = setTimeout(() => this.previa(), 300)
      })
    } else {
      this.vivo.resize()
      if (this.vista.pitch > 0) this.vivo.jumpTo({center: this.vista.center, zoom: this.vista.zoom + Math.log2(caja.width / this.vista.ancho)})
      else this.vivo.fitBounds(this.vista.bounds, {padding: 0, animate: false})
    }
  },

  async descargar(formato) {
    const botones = [...this.el.querySelectorAll("[data-formato]")]
    botones.forEach(b => { b.disabled = true })
    const opciones = this.opciones()
    const pag = pagina(opciones)
    const ppp = pag.social ? "1080 x 1350 pixeles" : `${Math.round(pag.factor * 96)} ppp`
    this.avisar(`Armando el ${formato.toUpperCase()} a ${ppp}...`)
    try {
      await cargarTipografias(opciones)
      const {frontera} = await cargar()
      const map = this.plano()
      const vista = this.vista
      const foto = this.explotada()
        // Las hojas salen más chicas que el marco: basta 70 % de la resolución.
        // Los acetatos llevan transparencia: van en PNG; el mapa base, en JPEG.
        ? async (ancho, alto) => {
          const f = await fotografiarHojas(map, ancho, alto, pag.factor * 0.7, vista, this.pila())
          const url = h => h.id === "base" && formato !== "png" ? h.lienzo.toDataURL("image/jpeg", 0.9) : h.lienzo.toDataURL("image/png")
          return {...f, w: ancho, h: alto, hojas: f.hojas.map(h => ({id: h.id, url: url(h)}))}
        }
        : async (ancho, alto) => {
          const f = await fotografiar(map, ancho, alto, pag.factor, vista)
          return {...f, url: formato === "png" ? f.lienzo.toDataURL("image/png") : f.lienzo.toDataURL("image/jpeg", 0.9)}
        }
      const lamina = await componer(opciones, this.servidor, foto, frontera, this.leyenda())
      let blob
      if (formato === "svg") blob = new Blob([await svgCompleto(lamina)], {type: "image/svg+xml"})
      else {
        const lienzo = await lienzoDe(lamina)
        blob = formato === "pdf" ? await pdfDe(lienzo, pag, {titulo: lamina.titulo, autor: opciones.autor}) : await pngDe(lienzo)
      }
      const nombre = `${nombreArchivo(lamina.titulo, opciones.tamano)}.${formato}`
      bajar(blob, nombre)
      this.avisar(`Listo: ${nombre} (${megas(blob.size)} MB).`)
    } catch (error) {
      this.avisar(`No se pudo armar el ${formato.toUpperCase()}: ${error.message}`)
    } finally {
      botones.forEach(b => { b.disabled = false })
    }
  },

  listarDatos() {
    const propias = this.contenedor()?.laminaMapo?.tablas
    this.tablas = propias
      ? propias().filter(t => t.fc?.features?.length).map(t => ({...t, fuentes: this.servidor?.fuentes_por_capa?.[t.id] || [], objetos: t.fc.features.length}))
      : tablasPuestas(this.servidor, this.el.querySelector("[name=incluir_oculto]").checked)
    const lista = this.el.querySelector("[data-lista-datos]")
    lista.replaceChildren()
    const publicas = this.tablas.filter(t => !t.propia)
    const ocultas = this.tablas.reduce((n, t) => n + (t.ocultas || 0), 0)
    this.el.querySelector("[data-incluir-oculto]").hidden = !ocultas
    this.el.querySelector("[data-ocultas]").textContent = ocultas.toLocaleString("es-MX")
    for (const [i, t] of this.tablas.entries()) {
      const li = document.createElement("li")
      if (t.propia) {
        li.className = "completo-nota"
        li.textContent = `${t.titulo}: tus archivos se bajan completos desde la página de tu equipo.`
      } else {
        const label = document.createElement("label")
        const caja = Object.assign(document.createElement("input"), {type: "checkbox", checked: true, value: String(i), name: "tabla"})
        const texto = document.createElement("span")
        texto.textContent = `${t.titulo} `
        const cuantos = document.createElement("em")
        cuantos.textContent = `${t.objetos.toLocaleString("es-MX")} ${t.objetos === 1 ? "objeto" : "objetos"}`
        texto.append(cuantos)
        label.append(caja, texto)
        li.append(label)
      }
      lista.append(li)
    }
    this.el.querySelector("[data-sin-datos]").hidden = publicas.length > 0
    this.el.querySelector("[data-bajar-datos]").disabled = publicas.length === 0
  },

  async descargarDatos() {
    const formato = this.el.querySelector("input[name=formato_datos]:checked")?.value || "csv"
    const elegidas = [...this.el.querySelectorAll("[data-lista-datos] input[name=tabla]:checked")].map(c => this.tablas[+c.value])
    if (!elegidas.length) {
      this.estadoDatos.textContent = "Elige al menos un acetato."
      return
    }
    const boton = this.el.querySelector("[data-bajar-datos]")
    boton.disabled = true
    this.estadoDatos.textContent = "Armando el archivo..."
    try {
      const {blob, nombre} = await pedirDatos(formato, elegidas, this.servidor)
      bajar(blob, nombre)
      this.estadoDatos.textContent = `Listo: ${nombre} (${megas(blob.size)} MB).`
    } catch (error) {
      this.estadoDatos.textContent = `No se pudo: ${error.message}`
    } finally {
      boton.disabled = false
    }
  },
}
