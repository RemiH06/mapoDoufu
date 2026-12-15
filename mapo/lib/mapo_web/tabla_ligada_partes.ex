defmodule MapoWeb.TablaLigadaPartes do
  @moduledoc """
  Lo que se dibuja igual en todas las tablas ligadas al plano
  (docs/producto/tablas.md): las acciones sobre lo elegido y el apartado "Oculto".
  Cada tabla pone su `id` (de ahí salen `#ID-cuenta`, a donde regresa el foco, y
  `#ID-ocultas`) y el prefijo de sus eventos, que van a `TablaLigada.aplicar/4`.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  alias MapoWeb.TablaLigada

  attr :id, :string, required: true
  attr :evento, :string, required: true, doc: "el prefijo: `tabla_`, `meta_tabla_`..."
  attr :tabla, :any, required: true
  attr :pista, :string, required: true, doc: "qué hacer cuando no hay nada elegido"

  def acciones(assigns) do
    assigns = assign(assigns, elegidas: MapSet.size(assigns.tabla.elegidas))

    ~H"""
    <div class="tabla-acciones">
      <button
        type="button"
        class="enlace"
        phx-click={JS.push(@evento <> "ocultar") |> JS.focus(to: "##{@id}-cuenta")}
        disabled={@elegidas == 0}
      >
        Ocultar{if @elegidas > 0, do: " #{@elegidas}"}
      </button>
      <button
        :if={@elegidas > 0}
        type="button"
        class="enlace"
        phx-click={JS.push(@evento <> "soltar") |> JS.focus(to: "##{@id}-cuenta")}
      >
        Quitar la selección
      </button>
      <span :if={@elegidas == 0} class="leyenda">{@pista}</span>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :evento, :string, required: true
  attr :tabla, :any, required: true
  attr :filas, :list, required: true, doc: "`%{clave, nombre}` y, si hay, `cifra` y `nota`"

  # Como una papelera que no se vacía: se ve qué hay sin regresarlo a la tabla.
  def ocultas(assigns) do
    ~H"""
    <div :if={MapSet.size(@tabla.ocultas) > 0} class="ocultas">
      <button
        type="button"
        class="ocultas-titulo"
        phx-click={@evento <> "desplegar"}
        aria-expanded={to_string(@tabla.abierta?)}
        aria-controls={"#{@id}-ocultas"}
      >
        <.icon name="hero-eye-slash" class="size-4" /> Oculto ({MapSet.size(@tabla.ocultas)})
      </button>

      <div :if={@tabla.abierta?} id={"#{@id}-ocultas"}>
        <ul>
          <li :for={f <- @filas}>
            {f.nombre}<span :if={f[:cifra]}> · <span class="num">{cifra(f.cifra)}</span></span>
            <span :if={f[:nota]} class="leyenda">({f.nota})</span>
            <button
              type="button"
              class="enlace"
              phx-click={JS.push(@evento <> "mostrar") |> JS.focus(to: "##{@id}-cuenta")}
              phx-value-clave={f.clave}
              aria-label={"Mostrar #{f.nombre}"}
            >
              Mostrar
            </button>
          </li>
        </ul>

        <button
          type="button"
          class="enlace"
          phx-click={JS.push(@evento <> "mostrar") |> JS.focus(to: "##{@id}-cuenta")}
        >
          Mostrar todo
        </button>
      </div>

      <p :if={!TablaLigada.en_enlace?(@tabla.ocultas)} class="leyenda">
        Son más de {TablaLigada.max_en_enlace()}: el enlace no lleva lo oculto. Para conservarlo,
        guárdalo en un mapa.
      </p>
    </div>
    """
  end

  @doc "\"1 oculta\", \"3 ocultos\": `genero` es la letra de lo que se cuenta."
  def cuantas(n, genero \\ "a")
  def cuantas(1, genero), do: "1 ocult#{genero}"
  def cuantas(n, genero), do: "#{cifra(n)} ocult#{genero}s"
end
