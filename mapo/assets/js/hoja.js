// La cinta de /mapa en celular es una hoja que sube desde abajo (sesión 29):
// asomada (título y asa), mitad o completa. La altura vive en `data-hoja` de
// <html>, así que se conserva al cambiar de acetato y no la toca LiveView. El
// asa se arrastra (al soltar se queda en la altura más cercana) o se toca (pasa
// a la siguiente). En escritorio el asa no se ve y nada de esto aplica.

const ALTURAS = ["asomada", "mitad", "completa"]

const raiz = document.documentElement

function siguiente() {
  const i = ALTURAS.indexOf(raiz.dataset.hoja)
  raiz.dataset.hoja = ALTURAS[(i + 1) % ALTURAS.length]
}

export function prepararHoja() {
  if (raiz.dataset.hojaLista) return
  raiz.dataset.hojaLista = "1"
  if (!raiz.dataset.hoja) raiz.dataset.hoja = "mitad"
  let arrastre = null

  document.addEventListener("pointerdown", e => {
    const asa = e.target.closest?.("[data-asa]")
    if (!asa) return
    const cinta = asa.closest(".cinta")
    arrastre = {cinta, y0: e.clientY, alto0: cinta.getBoundingClientRect().height, movio: false}
    asa.setPointerCapture?.(e.pointerId)
    cinta.classList.add("arrastrando")
  })

  document.addEventListener("pointermove", e => {
    if (!arrastre) return
    const dy = arrastre.y0 - e.clientY
    if (Math.abs(dy) > 6) arrastre.movio = true
    if (arrastre.movio) arrastre.cinta.style.height = `${Math.max(60, arrastre.alto0 + dy)}px`
  })

  const soltar = () => {
    if (!arrastre) return
    const {cinta, movio} = arrastre
    const alto = cinta.getBoundingClientRect().height
    cinta.classList.remove("arrastrando")
    cinta.style.height = ""
    arrastre = null
    if (!movio) return siguiente()
    raiz.dataset.hoja = alto < innerHeight * 0.25 ? "asomada" : alto < innerHeight * 0.6 ? "mitad" : "completa"
  }
  document.addEventListener("pointerup", soltar)
  document.addEventListener("pointercancel", soltar)

  // Con teclado (Enter o espacio) llega solo el clic, sin puntero.
  document.addEventListener("click", e => {
    if (e.detail === 0 && e.target.closest?.("[data-asa]")) siguiente()
  })
}
