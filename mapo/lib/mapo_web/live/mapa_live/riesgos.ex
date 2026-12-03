defmodule MapoWeb.MapaLive.Riesgos do
  @moduledoc """
  El acetato "Riesgos" de /mapa (docs/producto/vista-riesgos.md): los
  peligros elegidos de la zona, cada uno por separado, con cuántos se dibujan
  y su fuente. Lo mismo que /riesgos, puesto sobre el plano. Los eventos le
  llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Cotejo

  attr :form, :any, required: true
  attr :meta, :map, default: nil
  attr :zona, :map, default: nil

  # Los peligros de /riesgos, con su figura y su ícono; la gente cerca se cuenta allá.
  def cinta_riesgos(assigns) do
    ~H"""
    <.form for={@form} id="riesgos_capa_form" phx-submit="mostrar_riesgos" class="cinta-campos">
      <fieldset class="cinta-peligros">
        <legend class="etiqueta">Peligros</legend>

        <label :for={{clave, titulo} <- Cotejo.dibujables()}>
          <input
            type="checkbox"
            name="riesgos_capa[peligros][]"
            value={clave}
            checked={clave in (@form.params["peligros"] || [])}
          /> <span style={"color: var(#{Cotejo.tinta(clave)})"}><.icono nombre={clave} /></span>
          {titulo}
        </label>
      </fieldset>

      <.input
        field={@form[:cerca_m]}
        type="select"
        label="Alrededor"
        options={[
          {"250 m", "250"},
          {"500 m", "500"},
          {"1 km", "1000"},
          {"2 km", "2000"},
          {"5 km", "5000"}
        ]}
        class="cinta-control"
      />
      <.input
        field={@form[:alrededor_km]}
        type="select"
        label="Sismos, volcanes y ciclones a"
        options={MapoWeb.Eventos.alrededores()}
        value={@form.params["alrededor_km"] || "50"}
        class="cinta-control"
      />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @meta, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@meta} type="button" phx-click="quitar_riesgos" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p :if={is_nil(@meta)} class="cinta-texto">
      Dentro de la zona y a su alrededor. Hasta 5,000 km². Cada peligro por separado: cercanía no dice causa.
    </p>

    <ul
      :if={@meta && Cotejo.colores(Enum.map(@meta, & &1["clave"])) != []}
      class="cinta-clases"
      aria-label="Colores"
    >
      <li :for={[variable, texto, hueco] <- Cotejo.colores(Enum.map(@meta, & &1["clave"]))}>
        <span
          class={["muestra-peligro", hueco && "hueca"]}
          style={"--color: var(#{variable})"}
          aria-hidden="true"
        ></span> {texto}
      </li>
    </ul>

    <ul :if={@meta} class="cinta-fuentes">
      <li :for={c <- @meta}>
        <b>{c["titulo"]}</b>{cuantos(c)}: {c["fuente"]}<span :if={c["fecha_dato"] not in [nil, ""]}>, {c["fecha_dato"]}</span>.
      </li>

      <li :if={@zona}>
        <.link
          class="enlace"
          navigate={
            ~p"/riesgos" <>
              "?" <>
              MapoWeb.ZonaSelector.query(
                zona: @zona["clave"],
                cerca: @form.params["cerca_m"],
                alrededor: MapoWeb.Eventos.en_url(@form.params["alrededor_km"])
              )
          }
        >
          Cuánta gente vive cerca
        </.link>
      </li>
    </ul>
    """
  end

  defp cuantos(%{"dibujados" => n, "total" => total}) when n < total,
    do: " (#{cifra(n)} de #{cifra(total)})"

  defp cuantos(%{"puntos" => true, "total" => total}), do: " (#{cifra(total)})"
  defp cuantos(_capa), do: ""

  def evento("mostrar_riesgos", %{"riesgos_capa" => params}, socket),
    do: {:noreply, socket |> poner_riesgos(params) |> sincronizar_url()}

  def evento("quitar_riesgos", _params, socket) do
    {:noreply,
     socket
     |> assign(riesgos_meta: nil)
     |> push_event("capa_riesgos", %{activa: false})
     |> sincronizar_url()}
  end

  def poner_riesgos(socket, params) do
    zona = socket.assigns.zona
    pedidos = List.wrap(params["peligros"])
    peligros = for {c, _} <- Cotejo.dibujables(), c in pedidos, do: c

    cerca =
      if params["cerca_m"] in ~w(250 500 1000 2000 5000), do: params["cerca_m"], else: "1000"

    alrededor =
      if params["alrededor_km"] in MapoWeb.Eventos.alrededores_validos(),
        do: params["alrededor_km"],
        else: "50"

    socket =
      assign(socket,
        riesgos_form:
          to_form(%{"peligros" => peligros, "cerca_m" => cerca, "alrededor_km" => alrededor},
            as: "riesgos_capa"
          )
      )

    cond do
      is_nil(zona) ->
        put_flash(socket, :error, "Elige una zona primero.")

      peligros == [] ->
        put_flash(socket, :error, "Elige al menos un peligro.")

      true ->
        case MapoCore.riesgos_capas(
               zona["clave"],
               String.to_integer(cerca),
               peligros,
               String.to_integer(alrededor)
             ) do
          {:ok, %{"capas" => capas}} ->
            socket
            |> assign(riesgos_meta: Enum.map(capas, &meta_riesgo/1))
            |> push_event("capa_riesgos", %{
              activa: true,
              zona: zona["geojson"],
              capas: Enum.map(capas, &Map.take(&1, ["clave", "datos"]))
            })
            |> actualizar_mesa()

          error ->
            error_de_zona(socket, "Riesgos", error)
        end
    end
  end

  defp meta_riesgo(capa) do
    datos = capa["datos"]
    n = length(datos["features"])

    capa
    |> Map.delete("datos")
    |> Map.merge(%{
      "dibujados" => n,
      "total" => datos["total"] || n,
      "puntos" => match?([%{"geometry" => %{"type" => "Point"}} | _], datos["features"])
    })
  end

  def riesgos_de_url(socket, %{"riesgos" => texto} = params) when is_binary(texto) do
    peligros = texto |> String.split(",") |> Enum.filter(&Cotejo.dibujable?/1)

    if peligros == [],
      do: socket,
      else:
        poner_riesgos(socket, %{
          "peligros" => peligros,
          "cerca_m" => params["cerca"],
          "alrededor_km" => params["alrededor"]
        })
  end

  def riesgos_de_url(socket, _params), do: socket
end
