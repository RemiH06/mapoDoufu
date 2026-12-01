defmodule MapoWeb.MapaLive.Voronoi do
  @moduledoc """
  El acetato "Área por negocio" de /mapa: un Voronoi de los negocios de
  DENUE de la zona, de todos o de un giro, con cuántos se dibujan. Los
  eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.Limite
  alias Mapo.MapoCore

  attr :form, :any, required: true
  attr :activa?, :boolean, required: true
  attr :resumen, :string, default: nil

  attr :lista?, :boolean, default: false

  def cinta_voronoi(assigns) do
    ~H"""
    <.form for={@form} id="voronoi_capa_form" phx-submit="mostrar_voronoi" class="cinta-campos">
      <.input
        field={@form[:clase_actividad]}
        type="text"
        label="Giro"
        placeholder="florería, policía..."
        class="cinta-control"
      />
      <button
        :if={@lista?}
        type="button"
        class="enlace elegir-de-lista"
        popovertarget="menu-rubros-mapa"
        aria-haspopup="dialog"
      >
        Elegir de la lista
      </button>
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @activa?, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@activa?} type="button" phx-click="quitar_voronoi" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p class="cinta-texto" data-lamina-nota={@activa? and @resumen != nil}>
      {@resumen ||
        "Cada celda es la parte de la zona más cerca de ese negocio que de otro. Celda grande, poca oferta. Los de fuera a 5 km o menos también compiten."}
    </p>
    """
  end

  def evento(
        "mostrar_voronoi",
        %{"voronoi_capa" => %{"clase_actividad" => clase_actividad}},
        socket
      ) do
    {:noreply, socket |> poner_voronoi(clase_actividad) |> sincronizar_url()}
  end

  def evento("quitar_voronoi", _params, socket) do
    {:noreply,
     socket
     |> assign(voronoi_activa?: false, voronoi_resumen: nil)
     |> push_event("capa_voronoi", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  def poner_voronoi(socket, clase_actividad) do
    zona = socket.assigns.zona
    clase_actividad = vacio_para_nil(clase_actividad)

    cond do
      is_nil(zona) ->
        put_flash(socket, :error, "Elige una zona primero.")

      not Limite.pesada?(Limite.quien(socket.assigns), :voronoi) ->
        put_flash(socket, :error, Limite.aviso_pesadas(Limite.quien(socket.assigns)))

      true ->
        case MapoCore.voronoi_denue(zona["clave"], clase_actividad) do
          {:ok, %{"celdas" => geojson} = respuesta} ->
            socket
            |> assign(
              voronoi_activa?: true,
              voronoi_resumen: resumen_voronoi(respuesta),
              voronoi_form: to_form(%{"clase_actividad" => clase_actividad}, as: "voronoi_capa")
            )
            |> push_event("capa_voronoi", %{activa: true, geojson: geojson})
            |> actualizar_mesa()

          {:error, {:status, 422, body}} ->
            mensaje = if is_map(body), do: body["detail"], else: nil
            put_flash(socket, :error, mensaje || "No hay suficientes negocios con ese filtro.")

          {:error, {:status, 404, _}} ->
            put_flash(socket, :error, "Esa zona no toca nada cargado en Mapo.")

          {:error, _} ->
            put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
        end
    end
  end

  # El giro es texto libre, como en la cinta: mapo_core lo pasa por la tabla
  # de rubros o lo busca como texto con parámetros, nunca en el SQL.
  def voronoi_de_url(socket, giro) when is_binary(giro) do
    giro = String.trim(giro)
    if String.length(giro) <= 60, do: poner_voronoi(socket, giro), else: socket
  end

  def voronoi_de_url(socket, _giro), do: socket

  # Dice qué se dibujó: el filtro pudo reconocer un rubro de la tabla.
  defp resumen_voronoi(%{"num_negocios" => n} = r) do
    que = if is_binary(r["filtro"]), do: "#{r["filtro"]}: ", else: ""

    fuera =
      case r["num_fuera"] do
        f when is_integer(f) and f > 0 ->
          " y #{cifra(f)} de fuera a #{div(r["competencia_m"] || 5000, 1000)} km o menos que compiten"

        _ ->
          ""
      end

    sin_denue =
      if (r["sin_denue"] || []) != [],
        do:
          " Del otro lado del límite hay un estado sin DENUE en Mapo: ahí no se ve la competencia.",
        else: ""

    "#{que}#{cifra(n)} en la zona#{fuera}. Celda grande, poca oferta.#{sin_denue}"
  end

  defp resumen_voronoi(_respuesta), do: nil
end
