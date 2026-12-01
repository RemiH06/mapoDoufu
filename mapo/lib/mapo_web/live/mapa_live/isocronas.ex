defmodule MapoWeb.MapaLive.Isocronas do
  @moduledoc """
  El acetato "Alcance en auto" de /mapa (docs/producto/isocronas.md): hasta
  cinco alcances apilados, cada uno con su tinta, con la gente dentro de
  cada uno, en todos y en alguno. Los eventos le llegan de
  `MapoWeb.MapaLive.Index`; el clic en el plano que pone el punto, también.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore

  # Alcances apilados: cada uno con una tinta, en este orden.
  @tintas_isocrona ~w(movilidad urbanismo comercio seguridad demografia)
  @max_isocronas length(@tintas_isocrona)

  def max_isocronas, do: @max_isocronas

  attr :form, :any, required: true
  attr :isocronas, :list, required: true
  attr :poniendo?, :boolean, required: true
  attr :poblacion, :map, default: nil

  # Alcances apilados (docs/producto/isocronas.md): cada uno con su tinta y su
  # número, la gente dentro de cada uno y, con dos o más, en todos y en alguno.
  def cinta_isocrona(assigns) do
    assigns = assign(assigns, tope: @max_isocronas, tintas: @tintas_isocrona)

    ~H"""
    <.form for={@form} id="isocrona_capa_form" phx-submit="agregar_isocrona" class="cinta-campos">
      <.input
        field={@form[:minutos]}
        type="number"
        label="Minutos"
        min="1"
        max="120"
        class="cinta-control cinta-corto"
      />
      <div class="cinta-botones">
        <.button
          :if={not @poniendo?}
          class="boton primario"
          disabled={length(@isocronas) >= @tope}
        >
          {if @isocronas == [], do: "Poner", else: "Agregar otro"}
        </.button>

        <.button :if={@poniendo?} type="button" phx-click="cancelar_isocrona" class="boton">
          Cancelar
        </.button>

        <.button :if={@isocronas != []} type="button" phx-click="quitar_isocrona" class="boton">
          Quitar todos
        </.button>
      </div>
    </.form>

    <p class="cinta-texto">
      <%= cond do %>
        <% @poniendo? -> %>
          Haz clic en el plano para elegir el punto de salida.
        <% @isocronas == [] -> %>
          Hasta dónde llegas en auto desde un punto. Se apilan hasta {@tope} para comparar cuánta gente queda dentro de cada uno.
        <% length(@isocronas) >= @tope -> %>
          Ya hay {@tope}: quita uno para agregar otro.
        <% true -> %>
          Agrega otro, con otros minutos o desde otro punto, para compararlos.
      <% end %>
    </p>

    <ol :if={@isocronas != []} class="alcances">
      <li
        :for={{iso, i} <- Enum.with_index(@isocronas)}
        style={"--tinta-escala: var(--f-#{Enum.at(@tintas, i)})"}
      >
        <span class="alcance-numero num" aria-hidden="true">{i + 1}</span>
        <span class="alcance-que">
          {minutos_texto(iso.minutos)} min desde
          <span class="num">{cifra(iso.lat, 4)}, {cifra(iso.lon, 4)}</span>
          <em :if={iso.metodo != "osrm_real"}>(círculo aproximado: OSRM no respondió)</em>
          <b class="num">{personas(@poblacion, i)}</b>
        </span>

        <button
          type="button"
          phx-click="quitar_isocrona"
          phx-value-n={i}
          aria-label={"Quitar el alcance #{i + 1}"}
        >
          Quitar
        </button>
      </li>
    </ol>

    <%!-- Solo para el mapa completo (lamina.js): la suma en una frase. --%>
    <p :if={@poblacion && @poblacion["en_todas"]} hidden data-lamina-nota>
      En todos: {personas(@poblacion["en_todas"])}. En alguno: {personas(@poblacion["en_alguna"])}.
    </p>

    <dl :if={@poblacion && @poblacion["en_todas"]} class="alcances-suma">
      <div>
        <dt>En todos</dt>

        <dd class="num">{personas(@poblacion["en_todas"])}</dd>
      </div>

      <div>
        <dt>En alguno</dt>

        <dd class="num">{personas(@poblacion["en_alguna"])}</dd>
      </div>
    </dl>

    <p :if={@poblacion && @poblacion["en_todas"]} class="cinta-texto" data-lamina-nota>
      {if @poblacion["interseccion"],
        do: "El contorno grueso es la parte que comparten todos.",
        else: "No hay una parte que compartan todos."}
    </p>

    <p :if={@poblacion} class="cinta-texto cinta-metodo">{@poblacion["metodo"]}</p>

    <p :if={@isocronas != [] and is_nil(@poblacion)} class="cinta-texto">
      No se pudo contar la gente dentro: mapo_core no respondió.
    </p>
    """
  end

  defp personas(nil, _i), do: ""
  defp personas(%{"cada_una" => cada}, i), do: personas(Enum.at(cada, i))

  defp personas(%{"personas" => n, "reservados" => r}) when r > 0,
    do:
      "#{cifra(n)} personas, sin #{r} #{if r == 1, do: "lugar", else: "lugares"} con dato reservado"

  defp personas(%{"personas" => n}), do: "#{cifra(n)} personas"
  defp personas(_), do: ""

  # Agregar un alcance deja el plano esperando el clic del punto de salida.
  def evento("agregar_isocrona", %{"isocrona_capa" => %{"minutos" => minutos}}, socket) do
    socket = assign(socket, isocrona_form: to_form(%{"minutos" => minutos}, as: "isocrona_capa"))

    cond do
      length(socket.assigns.isocronas) >= @max_isocronas ->
        {:noreply, socket}

      is_nil(minutos_validos(minutos)) ->
        {:noreply, put_flash(socket, :error, "Los minutos van de 1 a 120.")}

      true ->
        {:noreply,
         socket
         |> assign(isocrona_poniendo?: true, meta_poniendo?: false)
         |> push_event("modo_isocrona", %{activo: true})
         |> actualizar_mesa()}
    end
  end

  def evento("cancelar_isocrona", _params, socket) do
    {:noreply,
     socket
     |> assign(isocrona_poniendo?: false)
     |> push_event("modo_isocrona", %{activo: false})
     |> actualizar_mesa()}
  end

  def evento("quitar_isocrona", %{"n" => n}, socket) do
    case Integer.parse(to_string(n)) do
      {i, ""} when i >= 0 ->
        socket = assign(socket, isocronas: List.delete_at(socket.assigns.isocronas, i))
        {:noreply, socket |> pintar_isocronas() |> sincronizar_url()}

      _ ->
        {:noreply, socket}
    end
  end

  def evento("quitar_isocrona", _params, socket) do
    {:noreply,
     socket
     |> assign(isocronas: [], isocrona_poniendo?: false, isocrona_poblacion: nil)
     |> push_event("modo_isocrona", %{activo: false})
     |> pintar_isocronas()
     |> sincronizar_url()}
  end

  # Un alcance más al final de la pila de alcances. La gente dentro se cuenta
  # aparte (`pintar_isocronas`): al reconstruir de la URL llegan varios juntos.
  def calcular_isocrona(socket, lat, lon, minutos) do
    case MapoCore.isocrona_calcular(lat, lon, minutos) do
      {:ok, %{"poligono" => poligono, "metodo" => metodo}} ->
        iso = %{lat: lat, lon: lon, minutos: minutos, poligono: poligono, metodo: metodo}
        assign(socket, isocronas: socket.assigns.isocronas ++ [iso])

      {:error, _} ->
        put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
    end
  end

  # Cuenta la gente dentro de los alcances y los manda al plano.
  def pintar_isocronas(%{assigns: %{isocronas: []}} = socket) do
    socket
    |> assign(isocrona_poblacion: nil)
    |> push_event("capa_isocrona", %{activa: false})
    |> actualizar_mesa()
  end

  def pintar_isocronas(socket) do
    isocronas = socket.assigns.isocronas

    poblacion =
      case MapoCore.isocronas_poblacion(Enum.map(isocronas, & &1.poligono)) do
        {:ok, %{"cada_una" => _} = p} -> p
        _ -> nil
      end

    socket
    |> assign(isocrona_poblacion: poblacion)
    |> push_event("capa_isocrona", %{
      activa: true,
      isocronas:
        isocronas
        |> Enum.with_index()
        |> Enum.map(fn {iso, i} ->
          %{
            poligono: iso.poligono,
            metodo: iso.metodo,
            origen: %{lat: iso.lat, lon: iso.lon},
            tinta: Enum.at(@tintas_isocrona, i)
          }
        end),
      interseccion: poblacion && poblacion["interseccion"]
    })
    |> actualizar_mesa()
  end

  def minutos_validos(texto) do
    case Float.parse(to_string(texto)) do
      {min, ""} when min >= 1 and min <= 120 -> min
      _ -> nil
    end
  end

  # Hasta cinco alcances; uno con un punto fuera de México o minutos de más se
  # salta sin pedirlo.
  def isocrona_de_url(socket, alcance) when is_binary(alcance) do
    alcance
    |> String.split(";")
    |> Enum.take(@max_isocronas)
    |> Enum.flat_map(fn parte ->
      with [lat, lon, min] <- String.split(parte, ","),
           {lat, ""} when lat >= 14 and lat <= 33.5 <- Float.parse(lat),
           {lon, ""} when lon >= -119 and lon <= -85 <- Float.parse(lon),
           min when is_float(min) <- minutos_validos(min) do
        [{lat, lon, min}]
      else
        _ -> []
      end
    end)
    |> case do
      [] ->
        socket

      puntos ->
        {_, _, ultimo} = List.last(puntos)

        puntos
        |> Enum.reduce(socket, fn {lat, lon, min}, s -> calcular_isocrona(s, lat, lon, min) end)
        |> assign(
          isocrona_form: to_form(%{"minutos" => minutos_texto(ultimo)}, as: "isocrona_capa")
        )
        |> pintar_isocronas()
    end
  end

  def isocrona_de_url(socket, _alcance), do: socket
end
