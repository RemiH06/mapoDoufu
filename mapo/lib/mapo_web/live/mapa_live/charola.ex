defmodule MapoWeb.MapaLive.Charola do
  @moduledoc """
  La charola de /mapa: una pestaña por acetato en el orden de la pila, la de
  "Tus marcas" y la de descargar. Arrastrar una pestaña reordena la pila
  (hook `Charola`); en pantallas angostas se pliega en una lista.
  """

  use MapoWeb, :html

  alias MapoWeb.MapaLive.Cobertura

  attr :orden, :list, required: true
  attr :activas, :list, required: true, doc: "los acetatos puestos"
  attr :elegida, :string, default: nil
  attr :sesion, :any, default: nil
  attr :capas, :map, required: true
  attr :cuenta?, :boolean, default: true
  attr :cobertura, :map, default: nil, doc: "la de MapaLive.Cobertura"

  def charola(assigns) do
    ~H"""
    <nav
      id="charola"
      class="charola"
      aria-label="Acetatos"
      aria-describedby="charola-ayuda"
      phx-hook="Charola"
    >
      <p id="charola-ayuda" class="sr-only">
        Arrastra una pestaña para cambiar el orden de la pila; con teclado, abre su cinta y usa Más arriba o Más abajo.
      </p>
      <%!-- Solo en pantallas angostas: la charola se pliega en una lista. --%>
      <button
        type="button"
        class="charola-boton"
        aria-expanded="false"
        aria-controls="charola"
        phx-click={
          JS.toggle_class("abierta", to: "#charola")
          |> JS.toggle_attribute({"aria-expanded", "true", "false"})
        }
      >
        <b>Acetatos</b> <em>{encima(@activas, @sesion)}</em> <span aria-hidden="true">▴</span>
      </button>

      <button
        type="button"
        class="pestana"
        phx-click={elegir_js("marcas")}
        aria-pressed={to_string(@sesion != nil)}
        aria-expanded={to_string(@elegida == "marcas")}
        aria-controls="cinta-marcas"
        style="--capa: var(--accent)"
      >
        <span class="pelicula lapiz" aria-hidden="true"></span> <b>Tus marcas</b>
        <em>{if @sesion, do: @sesion.nombre, else: "sin sesión"}</em>
      </button>

      <%!-- En el celular el rótulo no cabe: la descarga se abre desde aquí. --%>
      <button :if={@cuenta?} type="button" class="pestana pestana-lamina" data-abrir-lamina>
        <span class="pelicula" aria-hidden="true"></span> <b>Descargar</b>
        <em>mapa o datos</em>
      </button>

      <button
        :for={id <- @orden}
        id={"pestana-#{id}"}
        type="button"
        class={["pestana", Cobertura.estado(@cobertura, id) == :nada && "sin-dato"]}
        data-capa={id}
        phx-click={elegir_js(id)}
        aria-pressed={to_string(id in @activas)}
        aria-expanded={to_string(@elegida == id)}
        aria-controls={"cinta-#{id}"}
        style={"--capa: var(--f-#{@capas[id].enfoque})"}
      >
        <span class="pelicula" aria-hidden="true"></span> <b>{@capas[id].nombre}</b>
        <em>{if id in @activas, do: "encima", else: Cobertura.rotulo(@cobertura, id)}</em>
      </button>
    </nav>
    """
  end

  # Elegir una pestaña también pliega la charola en pantallas angostas.
  defp elegir_js(capa) do
    JS.push("elegir", value: %{capa: capa})
    |> JS.remove_class("abierta", to: "#charola")
    |> JS.set_attribute({"aria-expanded", "false"}, to: "#charola .charola-boton")
  end

  defp encima(activas, sesion) do
    case length(activas) + if(sesion, do: 1, else: 0) do
      0 -> "nada encima"
      n -> "#{n} encima"
    end
  end
end
