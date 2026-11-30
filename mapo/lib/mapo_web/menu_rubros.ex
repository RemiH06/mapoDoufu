defmodule MapoWeb.MenuRubros do
  @moduledoc """
  El menú de rubros (sesión 29c): los rubros de DENUE en sus sectores, plegados,
  con un filtro que entiende los mismos sinónimos que el analizador. Lo usan el
  buscador y, desde la 29, el "Giro" de `/mapa` (Área por negocio y la meta de
  sucursal). Cada botón manda `evento` con `que` = `rubro:CLAVE` o `sector:CLAVE`.
  """

  use Phoenix.Component

  alias Phoenix.LiveView.JS

  attr :id, :string, required: true
  attr :catalogo, :map, required: true
  attr :evento, :string, required: true

  # Los 183 rubros en sus sectores (la tabla curada), plegados, con un filtro
  # que entiende los mismos sinónimos que el analizador (`buscar` del
  # catálogo). Es un popover: Esc y el clic fuera lo cierran solos. No depende
  # de la plantilla, así LiveView no lo vuelve a pintar y el filtro se queda.
  def menu(assigns) do
    ~H"""
    <div
      id={@id}
      popover
      phx-hook=".MenuRubros"
      class="menu-rubros pegado"
      role="dialog"
      aria-label="Elige un rubro o un sector"
    >
      <%!-- text y no search: en search, el primer Esc borra el texto en vez de cerrar. --%>
      <input
        type="text"
        class="campo"
        placeholder="Filtra: tacos, farmacia, gimnasio..."
        aria-label="Filtrar rubros"
        autocomplete="off"
      />
      <p class="sin-coincidencias" hidden>Ningún rubro ni sector dice eso.</p>

      <details
        :for={s <- @catalogo["sectores"]}
        class="sector"
        phx-mounted={JS.ignore_attributes(["open", "hidden"])}
      >
        <summary>{s["nombre"]} <span class="num">{length(s["rubros"])}</span></summary>

        <ul>
          <li data-buscar={s["buscar"]} phx-mounted={JS.ignore_attributes(["hidden"])}>
            <button type="button" phx-click={@evento} phx-value-que={"sector:#{s["sector"]}"}>
              Todo el sector
            </button>
          </li>

          <li
            :for={r <- s["rubros"]}
            data-buscar={"#{r["buscar"]} | #{s["buscar"]}"}
            phx-mounted={JS.ignore_attributes(["hidden"])}
          >
            <button type="button" phx-click={@evento} phx-value-que={"rubro:#{r["rubro"]}"}>
              {r["nombre"]}
            </button>
          </li>
        </ul>
      </details>
    </div>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".MenuRubros">
      // Igual que rubros.normalizar de mapo_core: sin acentos ni signos.
      const normalizar = t => t.normalize("NFD").replace(/\p{Mn}/gu, "").toLowerCase()
        .replace(/[^a-z0-9]+/g, " ").trim()

      export default {
        mounted() {
          this.filtro = this.el.querySelector("input")
          this.filtro.addEventListener("input", () => this.filtrar())
          this.filtro.addEventListener("keydown", e => {
            if (e.key !== "Enter") return
            e.preventDefault()
            this.el.querySelector("details:not([hidden]) li:not([hidden]) button")?.click()
          })
          // Se limpia antes de mostrarse (beforetoggle corre en el momento) y el
          // foco va cuando ya se ve: toggle llega después y pisaría lo tecleado.
          this.el.addEventListener("beforetoggle", e => {
            if (e.newState !== "open") return
            this.filtro.value = ""
            this.filtrar()
            this.el.querySelectorAll("details").forEach(d => { d.open = false })
          })
          this.el.addEventListener("toggle", e => {
            if (e.newState === "open") this.filtro.focus()
          })
          this.el.addEventListener("click", e => {
            if (e.target.closest("button[phx-click]")) this.el.hidePopover()
          })
        },
        filtrar() {
          const q = normalizar(this.filtro.value)
          let alguno = false
          for (const sector of this.el.querySelectorAll("details")) {
            let n = 0
            for (const li of sector.querySelectorAll("li")) {
              li.hidden = !!q && !li.dataset.buscar.includes(q)
              if (!li.hidden) n++
            }
            sector.hidden = n === 0
            if (q) sector.open = n > 0
            alguno ||= n > 0
          }
          this.el.querySelector(".sin-coincidencias").hidden = alguno
        }
      }
    </script>
    """
  end
end
