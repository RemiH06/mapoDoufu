// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/mapo"
import topbar from "../vendor/topbar"
import "./preferencias"
import {CollabMap} from "./collab_map"
import {MapaTecnico} from "./mapa_tecnico"
import {Charola} from "./charola"
import {LogisticaMap} from "./logistica_map"
import {InventarioMapa} from "./inventario_mapa"
import {MapasChicos} from "./mapas_chicos"
import {PerfilMapa} from "./perfil_mapa"
import {Passkey, PasskeyNueva} from "./passkey"
import {Lamina} from "./lamina"
import {FotoPerfil} from "./foto_perfil"
import {Hora3d} from "./hora_3d"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {
    ...colocatedHooks,
    CollabMap,
    MapaTecnico,
    Lamina,
    Charola,
    LogisticaMap,
    InventarioMapa,
    MapasChicos,
    PerfilMapa,
    Passkey,
    PasskeyNueva,
    FotoPerfil,
    Hora3d,
  },
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// Una tabla ligada al plano (docs/producto/tablas.md): el renglón de lo que se tocó.
window.addEventListener("phx:a_la_vista", ({detail}) => document.getElementById(detail.id)?.scrollIntoView({block: "center"}))

// connect if there are any LiveViews on the page
liveSocket.connect()

// La portada no es LiveView y es la única que anima con anime.js: se carga
// aparte (esbuild --splitting) para no sumarlo a las demás páginas.
const portada = document.getElementById("portada")
if (portada) import("./portada").then(({iniciarPortada}) => iniciarPortada(portada))

// Imprimir una sola pieza (la ficha A4 de /perfil): se copia hasta arriba del
// body y la hoja de impresión oculta todo lo demás (perfil.css). Copiada, la
// pieza no depende de dónde la ponga LiveView ni de lo que la rodee.
window.addEventListener("mapo:imprimir", ({detail}) => {
  const pieza = document.getElementById(detail?.id)
  if (!pieza) return
  const copia = Object.assign(document.createElement("div"), {id: "impresion"})
  const clon = pieza.cloneNode(true)
  clon.removeAttribute("id")
  copia.append(clon)
  document.body.append(copia)
  document.body.classList.add("con-impresion")
  const quitar = () => {
    copia.remove()
    document.body.classList.remove("con-impresion")
  }
  window.addEventListener("afterprint", quitar, {once: true})
  window.print()
})

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

