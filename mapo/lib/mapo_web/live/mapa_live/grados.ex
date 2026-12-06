defmodule MapoWeb.MapaLive.Grados do
  @moduledoc """
  El acetato "Rezago y marginación" de /mapa (docs/producto/escalas.md,
  "Grados"): el grado de rezago social de CONEVAL o el de marginación urbana de
  CONAPO de cada AGEB de la zona, uno a la vez. Es un grado, no un número: se
  pinta en sus cinco clases fijas, de muy bajo a muy alto, con la leyenda de
  cuántas AGEB y cuánta gente hay en cada una. Los eventos le llegan de
  `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras, only: [cifra: 1]
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Escala

  # {clave, nombre en la cinta, fuente de la cita, qué se cita}
  @fuentes [
    {"rezago", "Rezago social (CONEVAL)", "rezago", "Grado de rezago social"},
    {"marginacion", "Marginación urbana (CONAPO)", "imu", "Grado de marginación urbana"}
  ]
  @claves Enum.map(@fuentes, &elem(&1, 0))
  @grados ["Muy bajo", "Bajo", "Medio", "Alto", "Muy alto"]

  # Cinco clases fijas, una por grado (1 a 5): el corte no depende de la zona,
  # así que el mismo color dice el mismo grado en cualquier parte del país.
  # Naranja a rojo: más rezago, más tinta.
  @escala %{paleta: "orrd", metodo: "manual", clases: 5, invertir: false, cortes: [1, 2, 3, 4]}

  def fuentes, do: @claves

  @doc "La fuente del catálogo de citas y qué se cita, de una clave del acetato."
  def cita(clave) do
    {_, _, fuente, que} = List.keyfind(@fuentes, clave, 0)
    {fuente, que}
  end

  attr :form, :any, required: true
  attr :puesta, :string, default: nil
  attr :resumen, :map, default: nil

  def cinta_grados(assigns) do
    assigns = assign(assigns, opciones: Enum.map(@fuentes, fn {c, n, _, _} -> {n, c} end))

    ~H"""
    <.form for={@form} id="grados_capa_form" phx-submit="mostrar_grados" class="cinta-campos">
      <.input field={@form[:fuente]} type="select" label="Grado" options={@opciones} class="cinta-control" />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @puesta, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@puesta} type="button" phx-click="quitar_grados" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p class="cinta-texto">
      El grado de 2020 tal como lo publica cada institución, por AGEB urbana. No es un puntaje de
      Mapo ni pobreza por ingreso, y los dos no se juntan: miden con indicadores distintos.
    </p>

    <ul :if={@resumen} class="cinta-clases" aria-label="Grados">
      <li :for={c <- @resumen.clases}>
        <span class="muestra-grado" style={"--c: #{c.claro}; --c-osc: #{c.oscuro}"} aria-hidden="true">
        </span>
        {c.grado}: {cifra(c.agebs)} AGEB{personas(c.personas)}
      </li>

      <li :if={@resumen.sin_dato > 0}>
        <span class="muestra-grado sin-dato" aria-hidden="true"></span>
        Sin dato: {cifra(@resumen.sin_dato)} AGEB
      </li>
    </ul>
    """
  end

  defp personas(nil), do: ""
  defp personas(p), do: ", #{cifra(p)} personas"

  def evento("mostrar_grados", %{"grados_capa" => %{"fuente" => fuente}}, socket) do
    {:noreply, socket |> poner_grados(fuente) |> sincronizar_url()}
  end

  def evento("quitar_grados", _params, socket) do
    {:noreply,
     socket
     |> assign(grados_fuente: nil, grados_resumen: nil)
     |> push_event("capa_grados", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  def poner_grados(socket, fuente) when fuente in @claves do
    socket = assign(socket, grados_form: to_form(%{"fuente" => fuente}, as: "grados_capa"))

    case socket.assigns.zona do
      nil ->
        put_flash(socket, :error, "Elige una zona primero.")

      zona ->
        case MapoCore.grados_agebs(fuente, zona["clave"]) do
          {:ok, %{"features" => []}} ->
            put_flash(socket, :error, "Mapo no tiene AGEB cargadas en esa zona todavía.")

          {:ok, %{"features" => features} = geojson} ->
            escala = Escala.construir(Enum.map(features, & &1["properties"]["valor_choropleth"]), @escala)

            socket
            |> assign(grados_fuente: fuente, grados_resumen: resumen(features, escala))
            |> push_event("capa_grados", %{
              activa: true,
              titulo: fuente |> cita() |> elem(1),
              geojson: geojson,
              escala: Escala.para_plano(escala || %{cortes: @escala.cortes, colores: nil, opacidades: nil})
            })
            |> actualizar_mesa()

          error ->
            error_de_zona(socket, "Rezago y marginación", error)
        end
    end
  end

  def poner_grados(socket, _fuente), do: socket

  def grados_de_url(socket, fuente) when fuente in @claves, do: poner_grados(socket, fuente)
  def grados_de_url(socket, _), do: socket

  @doc """
  Cuántas AGEB y cuánta gente hay en cada grado, con su color; y cuántas no
  traen grado. Sin personas cuando la fuente las reserva en todas las de ese
  grado.
  """
  def resumen(features, escala) do
    props = Enum.map(features, & &1["properties"])
    colores = (escala && escala.colores) || %{claro: List.duplicate(nil, 5), oscuro: List.duplicate(nil, 5)}

    clases =
      for {grado, i} <- Enum.with_index(@grados),
          de_este = Enum.filter(props, &(&1["valor_choropleth"] == i + 1)),
          de_este != [] do
        gente = de_este |> Enum.map(& &1["pobtot"]) |> Enum.reject(&is_nil/1)

        %{
          grado: grado,
          agebs: length(de_este),
          personas: if(gente != [], do: Enum.sum(gente)),
          claro: Enum.at(colores.claro, i),
          oscuro: Enum.at(colores.oscuro, i)
        }
      end

    %{clases: clases, sin_dato: Enum.count(props, &is_nil(&1["valor_choropleth"]))}
  end
end
