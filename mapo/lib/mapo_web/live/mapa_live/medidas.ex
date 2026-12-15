defmodule MapoWeb.MapaLive.Medidas do
  @moduledoc """
  "¿Cuáles?" en la cinta de "Calle a pie": las metrópolis con calor, dosel y edificios por
  manzana, con su nombre, sin pedir cuenta (`/datos` sí la pide). Salen de la base, así que la
  lista crece sola al cargar más. Se consulta solo al pedirla (docs/producto/caminabilidad.md).
  """

  use MapoWeb, :html

  import Phoenix.LiveView

  alias Mapo.MapoCore

  attr :medidas, :list, default: nil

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

  attr :medidas, :list, default: nil

  def lista(assigns) do
    ~H"""
    <p id="calle-medidas" class="cinta-texto" hidden={@medidas == nil} aria-live="polite">
      <%= if @medidas do %>
        <strong>{length(@medidas)} metrópolis:</strong> {Enum.join(@medidas, ", ")}.
      <% end %>
    </p>
    """
  end

  def evento("calle_medidas", _params, socket) do
    case MapoCore.Calle.medidas() do
      {:ok, %{"metropolis" => lista}} ->
        {:noreply, assign(socket, calle_medidas: Enum.map(lista, & &1["nombre"]))}

      _ ->
        {:noreply, put_flash(socket, :error, "No se pudo traer la lista. Intenta de nuevo.")}
    end
  end

  def evento("quitar_medidas", _params, socket),
    do: {:noreply, assign(socket, calle_medidas: nil)}
end
