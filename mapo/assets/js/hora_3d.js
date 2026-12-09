// La barra de la hora de los edificios en 3D (MapaLive.Edificios3d, docs/producto/caminabilidad.md,
// "Sombra y viento en 3D"). Al arrastrar, la luz se mueve en el navegador ("mapo:sol", que escucha
// edificios_3d.js) y el servidor se entera al soltar (phx-debounce). "Recorrer el día" avanza la
// hora de las 5 a las 21 h en unos diez segundos y deja la última en el enlace; con movimiento
// reducido no corre.

const MS_POR_MINUTO = 10 // 16 h del día en 9.6 s
const reducido = () => matchMedia("(prefers-reduced-motion: reduce)").matches

const reloj = minuto => `${Math.floor(minuto / 60)}:${String(Math.floor(minuto % 60)).padStart(2, "0")} h`

const clave = (mes, minuto) => {
  const m = Math.floor(minuto % 60)
  return `${mes}_${String(Math.floor(minuto / 60)).padStart(2, "0")}${m ? String(m).padStart(2, "0") : ""}`
}

export const Hora3d = {
  mounted() {
    this.el.addEventListener("input", e => {
      if (e.target.type === "range") this.avisar(Number(e.target.value))
    })
    this.el.addEventListener("click", e => {
      if (e.target.closest("[data-recorrer]")) this.recorriendo ? this.detener(true) : this.recorrer()
    })
  },
  updated() {
    // Un cambio del servidor (otro mes, otra hora) re-pinta el botón: sigue en su estado.
    this.boton().setAttribute("aria-pressed", String(!!this.recorriendo))
    this.boton().textContent = this.recorriendo ? "Detener" : "Recorrer el día"
  },
  destroyed() {
    cancelAnimationFrame(this.cuadro)
  },
  rango() { return this.el.querySelector("input[type=range]") },
  boton() { return this.el.querySelector("[data-recorrer]") },
  mes() { return this.el.querySelector("select[name=mes]").value },
  avisar(minuto) {
    const r = this.rango()
    const texto = reloj(minuto)
    this.el.querySelector("[data-reloj]").textContent = texto
    r.setAttribute("aria-valuetext", texto)
    window.dispatchEvent(new CustomEvent("mapo:sol", {detail: clave(this.mes(), minuto)}))
  },
  recorrer() {
    if (reducido()) return
    const r = this.rango()
    const [inicio, fin] = [Number(r.min), Number(r.max)]
    // Desde donde está la barra; si ya está al final, desde el principio.
    let minuto = Number(r.value) >= fin ? inicio : Number(r.value)
    let antes = performance.now()
    this.recorriendo = true
    this.updated()
    const paso = ahora => {
      minuto = Math.min(fin, minuto + (ahora - antes) / MS_POR_MINUTO)
      antes = ahora
      r.value = String(Math.floor(minuto / 15) * 15)
      this.avisar(minuto)
      if (minuto >= fin) return this.detener(true)
      this.cuadro = requestAnimationFrame(paso)
    }
    this.cuadro = requestAnimationFrame(paso)
  },
  detener(guardar) {
    cancelAnimationFrame(this.cuadro)
    this.recorriendo = false
    this.updated()
    const minuto = Number(this.rango().value)
    this.avisar(minuto)
    if (guardar) this.pushEvent("sol_3d", {sol: clave(this.mes(), minuto)})
  },
}
