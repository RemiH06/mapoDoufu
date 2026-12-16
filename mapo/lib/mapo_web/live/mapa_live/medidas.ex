defmodule MapoWeb.MapaLive.Medidas do
  @moduledoc """
  "¿Cuáles?" en la cinta de "Calle a pie": las metrópolis y las demás ciudades con
  calor, dosel y edificios por manzana, con su nombre, sin pedir cuenta (`/datos` sí la pide). Salen de la base, así que la
  lista crece sola al cargar más. Se consulta solo al pedirla (docs/producto/caminabilidad.md).
  """

  use MapoWeb, :html

  import Phoenix.LiveView

  alias Mapo.MapoCore

  attr :medidas, :map, default: nil

  @doc "El botón, dentro del texto de la cinta."
  def cuales(assigns) do
    ~H"""
    <button
      type="button"
      id="calle-cuales"
      class="enlace"
      phx-click={if @medidas, do: "quitar_medidas", else: "calle_medidas"}
      aria-expanded={to_string(@medidas != nil)}
      aria-controls="calle-medidas"
    >{if @medidas, do: "ocultar cuáles", else: "ver cuáles"}</button>
    """
  end

  attr :medidas, :map, default: nil

  def lista(assigns) do
    ~H"""
    <div id="calle-medidas" class="cinta-texto space-y-1" hidden={@medidas == nil} aria-live="polite">
      <%= if @medidas do %>
        <p>
          <strong>{length(@medidas.metropolis)} metrópolis:</strong>
          {Enum.join(@medidas.metropolis, ", ")}.
        </p>
        <%= if @medidas.estados != [] do %>
          <p>
            <strong>{@medidas.ciudades} ciudades fuera de ellas</strong>, por estado:
          </p>
          <ul class="space-y-1">
            <li :for={{estado, nombres} <- @medidas.estados}>
              <strong>{estado}:</strong> {Enum.join(nombres, ", ")}.
            </li>
          </ul>
        <% end %>
      <% end %>
    </div>
    """
  end

  def evento("calle_medidas", _params, socket) do
    case MapoCore.Calle.medidas() do
      {:ok, %{"metropolis" => metropolis, "localidades" => localidades}} ->
        # Ya vienen por estado: solo se juntan las seguidas.
        estados =
          for [%{"estado" => e} | _] = grupo <- Enum.chunk_by(localidades, & &1["estado"]),
              do: {e, Enum.map(grupo, & &1["nombre"])}

        medidas = %{
          metropolis: Enum.map(metropolis, & &1["nombre"]),
          ciudades: length(localidades),
          estados: estados
        }

        {:noreply, assign(socket, calle_medidas: medidas)}

      _ ->
        {:noreply, put_flash(socket, :error, "No se pudo traer la lista. Intenta de nuevo.")}
    end
  end

  def evento("quitar_medidas", _params, socket),
    do: {:noreply, assign(socket, calle_medidas: nil)}
end
