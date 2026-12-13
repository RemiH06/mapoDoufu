defmodule MapoWeb.MapaLive.Charola do
  @moduledoc """
  La charola de /mapa: "Tus marcas", la de descargar, una pestaña por cada
  acetato que está en el plano o con su cinta abierta (en el orden de la pila) y
  "Añadir capa", que abre el catálogo (`MapaLive.Anadir`). Arrastrar una pestaña
  reordena la pila (hook `Charola`); en pantallas angostas se pliega en una lista.
  """

  use MapoWeb, :html

  alias MapoWeb.MapaLive.Cobertura

  attr :orden, :list, required: true

  attr :puestas, :list,
    required: true,
    doc: "lo que está en el plano (`MapaLive.Anadir.puestas/1`)"

  attr :elegida, :string, default: nil
  attr :sesion, :any, default: nil
  attr :capas, :map, required: true
  attr :cuenta?, :boolean, default: true
  attr :cobertura, :map, default: nil, doc: "la de MapaLive.Cobertura"

  def charola(assigns) do
    assigns =
      assign(assigns, activas: Enum.filter(assigns.puestas, &is_map_key(assigns.capas, &1)))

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
        :if={@cuenta?}
        type="button"
        class="pestana pestana-lamina"
        popovertarget="guardar-mapa"
      >
        <span class="pelicula" aria-hidden="true"></span> <b>Guardar en mapa</b>
        <em>para otro día</em>
      </button>

      <button
        :for={id <- en_charola(@orden, @activas, @elegida)}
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

      <button
        type="button"
        id="pestana-anadir"
        class="pestana pestana-anadir"
        phx-click={elegir_js("anadir")}
        aria-expanded={to_string(@elegida == "anadir")}
        aria-controls="cinta-anadir"
        style="--capa: var(--accent)"
      >
        <span class="pelicula mas" aria-hidden="true"></span> <b>Añadir capa</b>
        <em>{length(MapoWeb.Catalogo.capas())} en el catálogo</em>
      </button>
    </nav>
    """
  end

  @doc "Los acetatos con pestaña: los puestos y el de la cinta abierta, en el orden de la pila."
  def en_charola(orden, activas, elegida),
    do: Enum.filter(orden, &(&1 in activas or &1 == elegida))

  @doc """
  Más arriba o más abajo: `capa` cambia de lugar en la pila con su vecina entre
  las pestañas `visibles` (las que no están en la charola no cuentan).
  """
  def mover(orden, visibles, capa, hacia) do
    i = Enum.find_index(visibles, &(&1 == capa))
    j = i && if(hacia == "arriba", do: i - 1, else: i + 1)

    if is_nil(i) or j < 0 or j >= length(visibles) do
      orden
    else
      vecina = Enum.at(visibles, j)

      Enum.map(orden, fn
        ^capa -> vecina
        ^vecina -> capa
        id -> id
      end)
    end
  end

  @doc """
  El arrastre manda las pestañas de la charola en su orden nuevo: ocupan los
  mismos lugares de la pila y las demás no se mueven. `nil` si no son capas de
  la pila o se repiten.
  """
  def reordenar(orden, nuevo) do
    if nuevo != [] and Enum.uniq(nuevo) == nuevo and Enum.all?(nuevo, &(&1 in orden)) do
      {orden, []} =
        Enum.map_reduce(orden, nuevo, fn id, resto ->
          if id in nuevo, do: {hd(resto), tl(resto)}, else: {id, resto}
        end)

      orden
    end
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
