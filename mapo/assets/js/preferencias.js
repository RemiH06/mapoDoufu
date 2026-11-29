// Preferencias de la cuenta que lee el JS (MapoWeb.Preferencias las pone como
// data-* en <html> y /configuracion las cambia sin recargar con
// "phx:mapo:preferencias").

const raiz = document.documentElement

const LOCALES = {punto: "de-DE", espacio: "fr-FR"}

// El locale de Intl con los separadores que pidió la cuenta: coma y punto
// (es-MX) por omisión, punto y coma (de-DE) o espacio angosto y coma (fr-FR).
export const localeCifras = () => LOCALES[raiz.dataset.cifras] || "es-MX"

// Menos movimiento: lo pide el sistema operativo o la cuenta.
export const menosMovimiento = () =>
  raiz.dataset.movimiento === "reducido" || matchMedia("(prefers-reduced-motion: reduce)").matches

window.addEventListener("phx:mapo:preferencias", ({detail}) => {
  for (const [clave, valor] of Object.entries(detail)) {
    if (valor == null) delete raiz.dataset[clave]
    else raiz.dataset[clave] = valor
  }
})
