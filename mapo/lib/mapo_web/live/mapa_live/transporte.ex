defmodule MapoWeb.MapaLive.Transporte do
  @moduledoc """
  El acetato "Transporte público" de /mapa (docs/producto/transporte.md):
  las rutas del GTFS con cada cuánto pasan en hora pico, o las de OSM sin
  horarios, con la licencia de cada feed. Los eventos le llegan de
  `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore

  # Con estas rutas o menos, cada una va con el color que le da su GTFS; con
  # más, una sola tinta con el grosor por frecuencia (si no, es confeti).
  @max_rutas_con_color 20

  attr :activa?, :boolean, required: true
  attr :meta, :map, default: nil
  attr :color, :string, default: "frecuencia"

  # Las rutas del GTFS con su frecuencia en hora pico; si ningún GTFS toca el
  # municipio, las de OSM, dichas como tales. Cada feed con su productor, su
  # licencia tal como la declara y la fecha con que se contaron las frecuencias.
  def cinta_transporte(assigns) do
    ~H"""
    <div class="cinta-campos">
      <div class="cinta-botones">
        <.button
          type="button"
          phx-click="mostrar_transporte"
          phx-disable-with="Poniendo..."
          class="boton primario"
        >
          {if @activa?, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@activa?} type="button" phx-click="quitar_transporte" class="boton">
          Quitar
        </.button>
      </div>
    </div>

    <%= cond do %>
      <% is_nil(@meta) -> %>
        <p class="cinta-texto">
          Rutas y paradas de la zona, con cada cuánto pasan de 7 a 9 de la mañana de un día hábil. Hasta 5,000 km²: una metrópoli sí, un estado no.
        </p>
      <% @meta["origen"] == "osm" and @meta["resumen"]["rutas"] == 0 -> %>
        <p class="cinta-texto">
          Ningún GTFS ni OpenStreetMap tiene rutas que pasen por {@meta["zona"]["nombre"]}.
        </p>
      <% @meta["origen"] == "osm" -> %>
        <p class="cinta-texto" data-lamina-nota>
          {cifra(@meta["resumen"]["rutas"])} rutas de OpenStreetMap: ninguna ciudad cercana publica GTFS, así que no hay horarios ni frecuencias, solo el trazo que alguien mapeó.
        </p>
      <% true -> %>
        <p class="cinta-texto" data-lamina-nota>
          {cifra(@meta["resumen"]["rutas"])} rutas pasan por {@meta["zona"]["nombre"]}; {frecuentes(
            @meta
          )} pasan cada {@meta["frecuente_min"]} minutos o menos {@meta["pico"]}.
        </p>

        <.form
          :if={@meta["con_color"] > 0}
          for={%{}}
          as={:rutas}
          id="transporte_color_form"
          phx-change="color_rutas"
          class="cinta-campos"
        >
          <label>
            <span class="etiqueta">Color de las rutas</span>
            <select name="color" class="cinta-control">
              {Phoenix.HTML.Form.options_for_select(
                [{"Una tinta, por frecuencia", "frecuencia"}, {"El de cada ruta (GTFS)", "ruta"}],
                @color
              )}
            </select>
          </label>
        </.form>

        <p class="cinta-texto">
          {if @color == "ruta",
            do: "Cada ruta con el color que le da su GTFS; el grosor dice cada cuánto pasa.",
            else: "Más gruesa y con más tinta, pasa más seguido."} Toca una para resaltarla.
        </p>

        <ul class={["cinta-clases", @color == "ruta" && "sin-tinta"]} aria-label="Cada cuánto pasa">
          <li :for={c <- ~w(10 15 30 mas sin_dato)} :if={@meta["resumen"]["por_clase"][c]}>
            <span class={"muestra-linea linea-#{c}"} aria-hidden="true"></span> {@meta["clases"][c]}: {cifra(
              @meta["resumen"]["por_clase"][c]
            )}
          </li>
        </ul>
    <% end %>

    <MapoWeb.MapaLive.Demanda.demanda
      :if={@meta && @meta["demanda"] not in [nil, []]}
      filas={@meta["demanda"]}
    />
    <ul :if={@meta && @meta["feeds"] != []} class="cinta-fuentes">
      <li :for={f <- @meta["feeds"]}>
        <b>{f["productor"]}</b>: {f["titulo"]}. {licencia_feed(f)}<span :if={f["fecha_ref"]}>; frecuencias del {f[
          "fecha_ref"
        ]}</span><span :if={f["vencido"]}>; vencido el {f["vigencia_fin"]}</span>.
        <span :if={!f["frecuencia_util"] and f["feed"] != "osm"}>
          Trae la misma frecuencia en casi todas sus rutas (de relleno): no se usa.
        </span>
        <span :if={f["padron"] && f["padron"]["faltan"] != []}>
          En la ZMG, el
          <a href={f["padron"]["pagina"]} target="_blank" rel="noopener" class="enlace">padrón de rutas de {f[
            "padron"
          ]["productor"]}</a>
          ({f["padron"]["corte"]}) tiene {cifra(length(f["padron"]["faltan"]))} de {cifra(
            f["padron"]["claves"]
          )} rutas que este GTFS no trae ({cifra(f["padron"]["vehiculos_faltan"])} de {cifra(
            f["padron"]["vehiculos"]
          )} vehículos): {Enum.map_join(f["padron"]["faltan"], ", ", & &1["clave"])}. No salen en el plano porque no se sabe por dónde pasan.
        </span>
      </li>
    </ul>
    """
  end

  defp frecuentes(%{"resumen" => %{"por_clase" => c}}),
    do: cifra((c["10"] || 0) + (c["15"] || 0))

  defp licencia_feed(%{"licencia" => nil}), do: "Sin licencia declarada"
  defp licencia_feed(%{"licencia" => l}), do: "Licencia #{String.replace(l, "-", " ")}"

  def evento("mostrar_transporte", _params, socket) do
    {:noreply, socket |> poner_transporte() |> sincronizar_url()}
  end

  def evento("color_rutas", %{"color" => color}, socket)
      when color in ~w(frecuencia ruta) do
    {:noreply,
     socket |> assign(transporte_color: color) |> push_event("color_rutas", %{color: color})}
  end

  def evento("quitar_transporte", _params, socket) do
    {:noreply,
     socket
     |> assign(transporte_activa?: false, transporte_meta: nil)
     |> push_event("capa_transporte", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  def poner_transporte(socket) do
    zona = socket.assigns.zona

    if is_nil(zona) do
      put_flash(socket, :error, "Elige una zona primero.")
    else
      case MapoCore.transporte_zona(zona["clave"]) do
        {:ok, %{"rutas" => rutas, "paradas" => paradas} = respuesta} ->
          con_color = Enum.count(rutas["features"], & &1["properties"]["col"])
          total = length(rutas["features"])

          # Al ponerlo, el color de cada ruta si son pocas; luego decide la persona.
          color =
            if socket.assigns.transporte_activa?,
              do: socket.assigns.transporte_color,
              else:
                if(con_color > 0 and total <= @max_rutas_con_color,
                  do: "ruta",
                  else: "frecuencia"
                )

          color = if con_color == 0, do: "frecuencia", else: color

          socket
          |> assign(
            transporte_activa?: true,
            transporte_color: color,
            transporte_meta:
              respuesta |> Map.drop(["rutas", "paradas"]) |> Map.put("con_color", con_color)
          )
          |> push_event("capa_transporte", %{
            activa: true,
            rutas: rutas,
            paradas: paradas,
            origen: respuesta["origen"],
            modos: respuesta["modos"],
            clases: respuesta["clases"],
            color: color
          })
          |> actualizar_mesa()

        error ->
          error_de_zona(socket, "Transporte", error)
      end
    end
  end
end
