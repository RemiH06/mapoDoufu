defmodule MapoWeb.BuscadorLive.Caja do
  @moduledoc """
  La caja donde se escribe la pregunta de /buscador, con sus sugerencias
  (docs/producto/buscador.md, "Autocompletado").
  """

  use MapoWeb, :html

  attr :texto, :string, required: true
  attr :sugerencias, :list, required: true

  def caja(assigns) do
    ~H"""
    <div id="caja-pregunta" class="caja-pregunta" phx-hook=".Sugerencias">
      <input
        id="pregunta-texto"
        type="text"
        name="pregunta[texto]"
        value={@texto}
        maxlength="300"
        placeholder="¿Dónde pongo una florería en Zapopan?"
        aria-label="Pregunta"
        class="campo"
        autocomplete="off"
        phx-debounce="120"
        role="combobox"
        aria-autocomplete="list"
        aria-controls="sugerencias"
        aria-expanded={to_string(@sugerencias != [])}
      />
      <ul
        :if={@sugerencias != []}
        id="sugerencias"
        role="listbox"
        aria-label="Sugerencias"
        class="sugerencias"
        phx-remove={
          JS.hide(transition: {"sugerencias-salida", "", "sugerencias-fuera"}, time: 180)
        }
      >
        <li
          :for={{s, i} <- Enum.with_index(@sugerencias)}
          id={"sugerencia-#{i}"}
          role="option"
          aria-selected="false"
          data-texto={s["texto"]}
        >
          <span class="previo">{previo(s)}</span><b>{s["completa"]}</b>
          <span :if={pista?(s)} class="pista">{s["nombre"]}</span> <em>{s["tipo"]}</em>
        </li>
      </ul>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Sugerencias">
      // Flechas para recorrer las sugerencias, Enter o Tab para tomar la
      // marcada (sin marcada, Enter pregunta). Tomarla completa el texto
      // en el navegador: LiveView no toca el valor de una caja con foco.
      export default {
        mounted() {
          this.caja = this.el.querySelector("input")
          this.activa = -1
          this.caja.addEventListener("keydown", e => {
            const ops = this.opciones()
            if (!ops.length) return
            if (e.key === "ArrowDown" || e.key === "ArrowUp") {
              e.preventDefault()
              const n = ops.length
              this.activa = e.key === "ArrowDown"
                ? (this.activa + 1 >= n ? -1 : this.activa + 1)
                : (this.activa - 1 < -1 ? n - 1 : this.activa - 1)
              this.marcar()
            } else if ((e.key === "Enter" || e.key === "Tab") && this.activa >= 0) {
              e.preventDefault()
              this.tomar(ops[this.activa])
            } else if (e.key === "Escape") {
              this.el.querySelector(".sugerencias")?.setAttribute("hidden", "")
              this.caja.setAttribute("aria-expanded", "false")
            }
          })
          // mousedown y no click: así la caja no pierde el foco.
          this.el.addEventListener("mousedown", e => {
            const op = e.target.closest("[role=option]")
            if (op) { e.preventDefault(); this.tomar(op) }
          })
        },
        updated() {
          this.activa = -1
          this.marcar()
        },
        opciones() {
          const lista = this.el.querySelector(".sugerencias:not([hidden])")
          return lista ? [...lista.querySelectorAll("[role=option]")] : []
        },
        marcar() {
          this.opciones().forEach((op, i) => op.setAttribute("aria-selected", String(i === this.activa)))
          const op = this.opciones()[this.activa]
          if (op) this.caja.setAttribute("aria-activedescendant", op.id)
          else this.caja.removeAttribute("aria-activedescendant")
        },
        tomar(op) {
          const texto = op.dataset.texto
          this.caja.value = texto.endsWith(" ") ? texto : texto + " "
          this.caja.setSelectionRange(this.caja.value.length, this.caja.value.length)
          this.caja.dispatchEvent(new Event("input", {bubbles: true}))
        }
      }
    </script>
    """
  end

  # El nombre oficial solo si dice algo más que lo completado ("flores" es
  # Florería; "florería" ya lo dice).
  defp pista?(%{"nombre" => nil}), do: false
  defp pista?(%{"nombre" => n, "completa" => c}), do: String.downcase(n) != String.downcase(c)

  # Lo que ya estaba escrito antes del pedazo completado; de una pregunta
  # larga, solo el final, que es lo que da contexto.
  defp previo(%{"texto" => texto, "completa" => completa}) do
    previo = String.slice(texto, 0, String.length(texto) - String.length(completa))
    if String.length(previo) > 26, do: "…" <> String.slice(previo, -24..-1//1), else: previo
  end
end
