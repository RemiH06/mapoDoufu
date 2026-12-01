defmodule MapoWeb.MapaLive.Coloreado do
  @moduledoc """
  El acetato "Municipios" de /mapa: los municipios de los estados que toca
  la zona, coloreados de modo que dos vecinos nunca comparten tono. Los
  eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore

  attr :activa?, :boolean, required: true

  def cinta_coloreado(assigns) do
    ~H"""
    <div class="cinta-campos">
      <div class="cinta-botones">
        <.button phx-click="mostrar_coloreado" class="boton primario">
          {if @activa?, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@activa?} type="button" phx-click="quitar_coloreado" class="boton">
          Quitar
        </.button>
      </div>
    </div>

    <p class="cinta-texto" data-lamina-nota={@activa?}>
      Los municipios de los estados que toca la zona, sin dos vecinos del mismo tono.
    </p>
    """
  end

  def evento("mostrar_coloreado", _params, socket) do
    {:noreply, socket |> poner_coloreado() |> sincronizar_url()}
  end

  def evento("quitar_coloreado", _params, socket) do
    {:noreply,
     socket
     |> assign(coloreado_activa?: false)
     |> push_event("capa_coloreado", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  def poner_coloreado(socket) do
    zona = socket.assigns.zona

    if is_nil(zona) do
      put_flash(socket, :error, "Elige una zona primero.")
    else
      case MapoCore.coloreado_municipios(zona["clave"]) do
        {:ok, %{"features" => []}} ->
          put_flash(socket, :error, "Mapo no tiene municipios cargados en esa zona todavía.")

        {:ok, geojson} ->
          socket
          |> assign(coloreado_activa?: true)
          |> push_event("capa_coloreado", %{activa: true, geojson: geojson})
          |> actualizar_mesa()

        {:error, _} ->
          put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
      end
    end
  end
end
