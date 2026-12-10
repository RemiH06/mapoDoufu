// La barra de la hora de los edificios en 3D (MapaLive.Edificios3d, docs/producto/caminabilidad.md,
// "Sombra y viento en 3D"). Va de la salida a la puesta del sol en el centro del plano, en la
// temporada elegida: edificios_3d.js las calcula y las manda en "mapo:dia" (y las deja en
// window.mapoDia para la barra que se monte después). La barra es de este hook (phx-update="ignore");
// el servidor le da la hora en data-minuto y data-mes.
//
// Al arrastrar, la luz se mueve en el navegador ("mapo:sol") y el servidor se entera al soltar
// (phx-debounce). "Recorrer el día" va de la salida a la puesta en unos diez segundos y deja la
// última hora en el enlace; con movimiento reducido no corre.
//
// Sin edificios en 3D (solo la sombra por manzana puesta, data-marcas) la barra se detiene en las
// tres horas que tienen indicador: 9, 12 y 15 h. De noche (data-noche) la barra se apaga.

const MS_POR_MINUTO = 10 // unas 13 h de sol en 8 s
const reducido = () => matchMedia("(prefers-reduced-motion: reduce)").matches

const reloj = minuto => `${Math.floor(minuto / 60)}:${String(Math.floor(minuto % 60)).padStart(2, "0")} h`

const clave = (mes, minuto) => {
  const m = Math.floor(minuto % 60)
  return `${mes}_${String(Math.floor(minuto / 60)).padStart(2, "0")}${m ? String(m).padStart(2, "0") : ""}`
}

export const Hora3d = {
  mounted() {
    this.dia = window.mapoDia ?? null
    this.alDia = e => {
      this.dia = e.detail
      this.ajustar()
    }
    window.addEventListener("mapo:dia", this.alDia)
    this.el.addEventListener("input", e => {
      if (e.target.type === "range") this.avisar(Number(e.target.value))
    })
    this.el.addEventListener("click", e => {
      if (e.target.closest("[data-recorrer]")) this.recorriendo ? this.detener() : this.recorrer()
    })
    this.ajustar()
  },
  updated() {
    this.ajustar()
  },
  destroyed() {
    cancelAnimationFrame(this.cuadro)
    window.removeEventListener("mapo:dia", this.alDia)
  },
  rango() { return this.el.querySelector("input[type=range]") },
  mes() { return this.el.dataset.mes },
  // Los límites de la temporada y la hora del servidor, dentro de ellos. Si la hora quedó fuera
  // (cambiar a invierno a las 19 h), se corre al límite y se le avisa al servidor.
  ajustar() {
    const r = this.rango()
    const boton = this.el.querySelector("[data-recorrer]")
    boton?.setAttribute("aria-pressed", String(!!this.recorriendo))
    if (boton) boton.textContent = this.recorriendo ? "Detener" : "Recorrer el día"
    const d = this.dia?.[this.mes()]
    const marcas = "marcas" in this.el.dataset
    const noche = "noche" in this.el.dataset
    r.step = marcas ? "180" : "5"
    r.disabled = noche
    if (noche && this.recorriendo) return this.detener()
    if (noche) {
      this.el.querySelector("[data-dia]").textContent =
        "De noche no hay sol ni sombra: las calles se encienden con el alumbrado que vio el censo. La hora vuelve con «Volver al día»."
    } else if (marcas) {
      [r.min, r.max] = ["540", "900"]
      this.el.querySelector("[data-dia]").textContent =
        "La sombra por manzana existe a las 9, 12 y 15 h. Con los edificios en 3D, la barra va de la salida a la puesta del sol."
    } else if (d?.sale != null && d?.pone != null) {
      r.min = String(Math.ceil(d.sale / 5) * 5)
      r.max = String(Math.floor(d.pone / 5) * 5)
      this.el.querySelector("[data-dia]").textContent =
        `Sale el sol a las ${reloj(d.sale)} y se pone a las ${reloj(d.pone)}, en el centro del plano.`
    }
    if (this.recorriendo) return
    if (noche) {
      this.el.querySelector("[data-reloj]").textContent = "noche"
      return
    }
    const servidor = Number(this.el.dataset.minuto)
    const minuto = Math.min(Number(r.max), Math.max(Number(r.min), servidor))
    r.value = String(minuto)
    this.mostrar(minuto)
    if (minuto !== servidor) {
      this.avisar(minuto)
      this.pushEvent("sol_3d", {sol: clave(this.mes(), minuto)})
    }
  },
  mostrar(minuto) {
    const texto = reloj(minuto)
    this.el.querySelector("[data-reloj]").textContent = texto
    this.rango().setAttribute("aria-valuetext", texto)
  },
  avisar(minuto) {
    this.mostrar(minuto)
    window.dispatchEvent(new CustomEvent("mapo:sol", {detail: clave(this.mes(), minuto)}))
  },
  recorrer() {
    if (reducido()) return
    const r = this.rango()
    const [inicio, fin] = [Number(r.min), Number(r.max)]
    // Desde donde está la barra; si ya está al final, desde la salida del sol.
    let minuto = Number(r.value) >= fin ? inicio : Number(r.value)
    let antes = performance.now()
    this.recorriendo = true
    this.ajustar()
    const paso = ahora => {
      minuto = Math.min(fin, minuto + (ahora - antes) / MS_POR_MINUTO)
      antes = ahora
      r.value = String(Math.floor(minuto / 5) * 5)
      this.avisar(minuto)
      if (minuto >= fin) return this.detener()
      this.cuadro = requestAnimationFrame(paso)
    }
    this.cuadro = requestAnimationFrame(paso)
  },
  detener() {
    cancelAnimationFrame(this.cuadro)
    this.recorriendo = false
    const minuto = Number(this.rango().value)
    this.avisar(minuto)
    this.pushEvent("sol_3d", {sol: clave(this.mes(), minuto)})
    // El servidor confirma la hora y ajustar() repinta el botón.
    this.el.dataset.minuto = String(minuto)
    this.ajustar()
  },
}
