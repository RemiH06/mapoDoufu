defmodule MapoWeb.Mapas.Ligado do
  @moduledoc """
  Lo que dice el papel "Guardar en mapa" de un mapa que sigue a otro
  (docs/producto/mapas-guardados.md, "Mapas ligados"): a cuál, qué cambió en él y
  cómo va cada parte. Los eventos los atiende `MapoWeb.GuardarMapa`.
  """

  use MapoWeb, :html

  alias MapoWeb.GuardarMapa
  alias MapoWeb.Mapas.Seguir

  @doc "El aviso al abrir, o `nil` si no hay nada que traer."
  def aviso(scope, mapa) do
    with true <- Mapo.Mapas.mio?(scope, mapa),
         %{} = original <- Seguir.original(scope, mapa),
         [_ | _] = cambios <- mapa |> Seguir.estados(original) |> Seguir.cambios() do
      "Cambió «#{original.nombre}», el mapa que sigue este: #{nombres(cambios)}. " <>
        "Para traerlo, abre «Guardar en mapa»."
    else
      _ -> nil
    end
  end

  def nombres(partes), do: Enum.map_join(partes, ", ", &Seguir.nombre/1)

  attr :mapa, :map, required: true, doc: "con los parámetros que hay puestos ahora"
  attr :original, :any, required: true
  attr :guardado?, :boolean, required: true
  attr :target, :any, required: true

  def ligado(assigns) do
    estados = Seguir.estados(assigns.mapa, assigns.original)
    assigns = assign(assigns, estados: estados, cambios: Seguir.cambios(estados))

    ~H"""
    <div id="ligado" class="ligado">
      <p :if={@original}>
        Sigue a <.link navigate={GuardarMapa.ruta(@original)} class="enlace">{@original.nombre}</.link>. {if @cambios ==
                                                                                                               [],
                                                                                                             do:
                                                                                                               "No hay nada nuevo que traer."}
      </p>
      <p :if={!@original} class="aviso">
        Seguía a «{@mapa.sigue["nombre"]}», que ya no se puede ver. Se queda con lo último que trajo.
      </p>

      <div :if={@cambios != []} id="ligado-cambios">
        <p class="aviso">El original cambió: {nombres(@cambios)}.</p>
        <button
          type="button"
          class="boton primario"
          phx-click="traer"
          phx-target={@target}
          phx-disable-with="Trayendo..."
          disabled={not @guardado?}
        >
          Traer los cambios
        </button>
      </div>
      <p :if={@original && not @guardado?} class="leyenda">
        Para traer algo del original, guarda primero tus cambios.
      </p>

      <details :if={@original} id="ligado-partes" phx-mounted={JS.ignore_attributes(["open"])}>
        <summary>Qué sigue</summary>
        <ul>
          <li :for={{parte, estado} <- @estados} id={"ligado-#{parte}"}>
            <span>{Seguir.nombre(parte)}</span>
            <span class="leyenda">{estado(estado)}</span>
            <button
              :if={estado == :propia and Seguir.vuelve?(@estados, parte)}
              type="button"
              class="enlace"
              phx-click="volver"
              phx-value-parte={parte}
              phx-target={@target}
              disabled={not @guardado?}
              aria-label={"Volver a lo del original: #{Seguir.nombre(parte)}"}
            >
              Volver a lo del original
            </button>
          </li>
        </ul>
      </details>

      <button type="button" class="enlace" phx-click="dejar_de_seguir" phx-target={@target}>
        Dejar de seguirlo
      </button>
    </div>
    """
  end

  defp estado(:igual), do: "Igual que el original"
  defp estado(:cambio), do: "Cambió en el original"
  defp estado(:propia), do: "Propia de este mapa"
end
