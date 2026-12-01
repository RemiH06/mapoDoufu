defmodule MapoWeb.MapaLive.Servicios do
  @moduledoc """
  El acetato "Servicios" de /mapa (docs/producto/accesibilidad.md): cuántos
  minutos a pie o en auto hay a un servicio desde cada lugar de la zona, con
  su escala y el umbral. Lo mismo que /accesibilidad, puesto sobre el plano.
  Los eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Escalas
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Cotejo
  alias MapoWeb.Escala
  alias MapoWeb.Leyenda

  attr :form, :any, required: true
  attr :meta, :map, default: nil
  attr :zona, :map, default: nil
  attr :escala, :map, default: nil
  attr :opciones, :map, required: true

  # Los minutos a un servicio, como en /accesibilidad; los grupos de gente, allá.
  # Su escala, como la del censo (por omisión, los cortes del umbral).
  def cinta_servicios(assigns) do
    assigns = assign(assigns, servicio: assigns.meta && servicio_puesto(assigns.meta))

    ~H"""
    <.form
      for={@form}
      id="servicios_capa_form"
      phx-change="cambiar_servicios"
      phx-submit="mostrar_servicios"
      class="cinta-campos"
    >
      <.input
        field={@form[:servicio]}
        type="select"
        label="Servicio"
        options={for {c, _, t} <- Cotejo.servicios(@form.params["modo"]), do: {t, c}}
        class="cinta-control"
      />
      <.input
        field={@form[:modo]}
        type="select"
        label="Cómo se llega"
        options={[{"A pie", "pie"}, {"En auto", "auto"}]}
        class="cinta-control"
      />
      <.input
        field={@form[:umbral]}
        type="number"
        min="1"
        max="120"
        step="1"
        label="Lejos (min)"
        class="cinta-control"
      />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @meta, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@meta} type="button" phx-click="quitar_servicios" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p :if={is_nil(@meta)} class="cinta-texto">
      Minutos por calle de cada AGEB y localidad al más cercano. Hasta 5,000 km²; hoy solo está calculado Jalisco.
    </p>

    <p :if={@servicio} class="cinta-texto" data-lamina-nota>
      {cifra(Cotejo.resumen(@servicio, @meta["umbral"]).fuera)} {@servicio["grupo_etiqueta"]} a más de {@meta[
        "umbral"
      ]} minutos {frase_modo(@meta["modo"])}.
    </p>

    <div :if={@servicio && @escala} class="cinta-leyendas">
      <Leyenda.clases
        escala={@escala}
        tinta="movilidad"
        titulo={"Minutos a: #{@servicio["titulo"]}"}
        unidad="min"
      />
      <.form_escala
        id="servicios_escala"
        evento="escala_servicios"
        tinta="movilidad"
        opciones={@opciones}
      />
    </div>

    <ul :if={@servicio} class="cinta-fuentes">
      <li>{@servicio["fuente"]}. {@servicio["red"]}. Calculado el {@servicio["fecha"]}.</li>

      <li :if={@zona}>
        <.link
          class="enlace"
          navigate={
            ~p"/accesibilidad" <>
              "?" <>
              MapoWeb.ZonaSelector.query(
                zona: @zona["clave"],
                modo: @meta["modo"],
                umbral: @meta["umbral"],
                servicio: @servicio["clave"]
              )
          }
        >
          Todos los servicios de la zona
        </.link>
      </li>
    </ul>
    """
  end

  def servicio_puesto(meta),
    do: Enum.find(meta["servicios"], &(&1["clave"] == meta["servicio"]))

  defp frase_modo("auto"), do: "en auto"
  defp frase_modo(_modo), do: "a pie"

  # Al pasar a auto se van los servicios que solo van a pie.
  def evento("cambiar_servicios", %{"servicios_capa" => params}, socket),
    do: {:noreply, assign(socket, servicios_form: form_servicios(params))}

  def evento("mostrar_servicios", %{"servicios_capa" => params}, socket),
    do: {:noreply, socket |> poner_servicios(params) |> sincronizar_url()}

  # Otra escala para los minutos: los mismos lugares, otros cortes y colores.
  def evento("escala_servicios", %{"escala" => params}, socket) do
    a = socket.assigns
    opciones = Escala.opciones(params)
    socket = assign(socket, servicios_opciones: opciones)

    socket =
      if a.servicios_meta && a.servicios_valores do
        escala = Escala.construir(a.servicios_valores, opciones)

        socket
        |> assign(servicios_escala: escala)
        |> push_event("escala_servicios", %{escala: Escala.para_plano(escala)})
      else
        socket
      end

    {:noreply, sincronizar_url(socket)}
  end

  def evento("quitar_servicios", _params, socket) do
    {:noreply,
     socket
     |> assign(servicios_meta: nil, servicios_valores: nil, servicios_escala: nil)
     |> push_event("capa_servicios", %{activa: false})
     |> sincronizar_url()}
  end

  defp form_servicios(params) do
    modo = if params["modo"] in ~w(pie auto), do: params["modo"], else: "pie"
    claves = for {c, _, _} <- Cotejo.servicios(modo), do: c
    servicio = if params["servicio"] in claves, do: params["servicio"], else: hd(claves)

    umbral =
      case Integer.parse(params["umbral"] || "") do
        {u, ""} when u in 1..120 -> "#{u}"
        _ -> "15"
      end

    to_form(%{"servicio" => servicio, "modo" => modo, "umbral" => umbral}, as: "servicios_capa")
  end

  def poner_servicios(socket, params) do
    zona = socket.assigns.zona
    form = form_servicios(params)
    socket = assign(socket, servicios_form: form)
    %{"servicio" => clave, "modo" => modo, "umbral" => umbral} = form.params
    umbral = String.to_integer(umbral)

    if is_nil(zona) do
      put_flash(socket, :error, "Elige una zona primero.")
    else
      case MapoCore.accesibilidad_zona(zona["clave"], modo) do
        {:ok, %{"servicios" => servicios} = r} ->
          s = Enum.find(servicios, &(&1["clave"] == clave))

          if s && s["calculado"] do
            plano = solo_servicio(r["plano"], clave)
            valores = Enum.map(plano["features"], & &1["properties"]["m"][clave])
            meta_nueva = %{"umbral" => umbral}

            escala =
              Escala.construir(
                valores,
                opciones_servicios(socket.assigns.servicios_opciones, meta_nueva)
              )

            socket
            |> assign(servicios_valores: valores, servicios_escala: escala)
            |> assign(
              servicios_meta:
                r
                |> Map.take(["servicios", "modo", "zona"])
                |> Map.merge(%{"servicio" => clave, "umbral" => umbral})
            )
            |> push_event("capa_servicios", %{
              activa: true,
              zona: r["zona"]["geojson"],
              plano: plano,
              destinos: r["destinos"],
              servicio: clave,
              umbral: umbral,
              escala: Escala.para_plano(escala),
              titulo: s["titulo"]
            })
            |> actualizar_mesa()
          else
            put_flash(
              socket,
              :error,
              "Ese servicio no se calcula #{frase_modo(modo)} en #{zona["nombre"]}."
            )
          end

        error ->
          error_de_zona(socket, "Servicios", error)
      end
    end
  end

  # La escala de los minutos: la que eligió la persona o, por omisión, la
  # lectura de /accesibilidad (la mitad, el umbral y el doble, en la tinta).
  def opciones_servicios(%{} = opciones, _meta), do: opciones
  def opciones_servicios(nil, nil), do: Escala.por_omision()

  def opciones_servicios(nil, %{"umbral" => u}),
    do: %{Escala.por_omision() | metodo: "manual", clases: 4, cortes: [u / 2, u * 1.0, u * 2.0]}

  # Los minutos de todos los servicios pesan megas: al plano va solo el que se pinta.
  defp solo_servicio(plano, clave) do
    update_in(plano["features"], fn fs ->
      Enum.map(fs, &update_in(&1["properties"]["m"], fn m -> Map.take(m || %{}, [clave]) end))
    end)
  end

  def servicios_de_url(socket, %{"servicio" => clave} = params) when is_binary(clave) do
    if Enum.any?(Cotejo.servicios("pie"), &(elem(&1, 0) == clave)) do
      socket
      |> then(
        &if(is_binary(params["sesc"]),
          do: assign(&1, servicios_opciones: Escala.de_url(params["sesc"])),
          else: &1
        )
      )
      |> poner_servicios(Map.take(params, ~w(servicio modo umbral)))
    else
      socket
    end
  end

  def servicios_de_url(socket, _params), do: socket
end
