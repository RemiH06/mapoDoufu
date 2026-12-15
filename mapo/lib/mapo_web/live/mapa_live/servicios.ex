defmodule MapoWeb.MapaLive.Servicios do
  @moduledoc """
  El acetato "Servicios" de /mapa (docs/producto/accesibilidad.md): cuántos
  minutos a pie o en auto hay a un servicio desde cada lugar de la zona, con
  su escala y el umbral. Trae todos los servicios de la zona: su tabla
  (`MapaLive.TablaServicios`, antes /accesibilidad) los lee de aquí. Los eventos
  le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Escalas
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Accesibilidad
  alias MapoWeb.Cotejo
  alias MapoWeb.Escala
  alias MapoWeb.Leyenda
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.TablaServicios

  attr :form, :any, required: true
  attr :meta, :map, default: nil
  attr :escala, :map, default: nil
  attr :opciones, :map, required: true
  attr :tabla, :map, default: nil, doc: "la de `MapaLive.TablaServicios`, si está abierta"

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
        options={Accesibilidad.modos()}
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
      Minutos de cada AGEB y localidad al más cercano, por calle o, en transporte público, con las rutas y horarios de los GTFS (solo donde hay uno). Hasta 5,000 km².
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
    </ul>

    <TablaServicios.tabla tabla={@tabla} meta={@meta} />
    """
  end

  def servicio_puesto(meta),
    do: Enum.find(meta["servicios"], &(&1["clave"] == meta["servicio"]))

  defp frase_modo(modo), do: Accesibilidad.frase_modo(modo)

  # Al pasar a auto se van los servicios que solo van a pie.
  def evento("cambiar_servicios", %{"servicios_capa" => params}, socket),
    do: {:noreply, assign(socket, servicios_form: form_servicios(params))}

  # Con la tabla abierta, otro servicio con el mismo modo y umbral no consulta.
  def evento("mostrar_servicios", %{"servicios_capa" => params}, socket) do
    meta = socket.assigns.servicios_meta
    form = form_servicios(params).params

    socket =
      if meta && form["modo"] == meta["modo"] && form["umbral"] == "#{meta["umbral"]}",
        do: cambiar_servicio(socket, form["servicio"]),
        else: poner_servicios(socket, params)

    {:noreply, sincronizar_url(socket)}
  end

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
     |> assign(
       servicios_meta: nil,
       servicios_valores: nil,
       servicios_escala: nil,
       servicios_minutos: nil
     )
     |> push_event("capa_servicios", %{activa: false})
     |> Municipios.pintar()
     |> sincronizar_url()}
  end

  defp form_servicios(params) do
    modo = Accesibilidad.modo(params["modo"])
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
            # Con la tabla abierta, el plano toma los minutos de todos de los mapas
            # chicos (los manda `TablaServicios.recibir`) y aquí se quedan solo las
            # cifras, para cambiar de servicio sin volver a consultar.
            tabla? = socket.assigns.servicios_tabla != nil
            valores = minutos_de(r["plano"], clave)
            meta_nueva = %{"umbral" => umbral}

            escala =
              Escala.construir(
                valores,
                opciones_servicios(socket.assigns.servicios_opciones, meta_nueva)
              )

            socket
            |> assign(servicios_valores: valores, servicios_escala: escala)
            |> assign(servicios_minutos: if(tabla?, do: minutos(r, servicios)))
            |> assign(
              servicios_meta:
                r
                |> Map.take(["servicios", "modo", "zona", "agebs", "lugares"])
                |> Map.merge(%{"servicio" => clave, "umbral" => umbral})
            )
            |> TablaServicios.recibir(r)
            |> push_event("capa_servicios", %{
              activa: true,
              zona: r["zona"]["geojson"],
              plano: if(!tabla?, do: solo_servicio(r["plano"], clave)),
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
              "Ese servicio no se calcula #{frase_modo(modo)} en #{zona["nombre"]}#{motivo(s)}."
            )
          end

        error ->
          error_de_zona(socket, "Servicios", error)
      end
    end
  end

  defp motivo(%{"sin_cobertura" => true}),
    do: ": ningún GTFS con horarios reales tiene paradas ahí"

  defp motivo(_s), do: ""

  @doc """
  Pone otro servicio en el acetato. Con los minutos de todos ya en el plano (la
  tabla abierta), solo se rehace la escala y el plano repinta; si no, consulta.
  """
  def cambiar_servicio(socket, clave) do
    a = socket.assigns
    valores = a.servicios_minutos && a.servicios_minutos[clave]

    if a.servicios_meta && valores do
      meta = Map.put(a.servicios_meta, "servicio", clave)
      escala = Escala.construir(valores, opciones_servicios(a.servicios_opciones, meta))

      socket
      |> assign(
        servicios_meta: meta,
        servicios_valores: valores,
        servicios_escala: escala,
        servicios_form: form_servicios(Map.put(a.servicios_form.params, "servicio", clave))
      )
      |> push_event("escala_servicios", %{
        escala: Escala.para_plano(escala),
        servicio: clave,
        titulo: servicio_puesto(meta)["titulo"]
      })
      |> actualizar_mesa()
    else
      poner_servicios(socket, Map.put(a.servicios_form.params, "servicio", clave))
    end
  end

  # Solo los calculados: los demás no se pueden poner.
  defp minutos(r, servicios) do
    for s <- servicios,
        s["calculado"],
        into: %{},
        do: {s["clave"], minutos_de(r["plano"], s["clave"])}
  end

  defp minutos_de(plano, clave),
    do: Enum.map(plano["features"], &(&1["properties"]["m"] || %{})[clave])

  # La escala de los minutos: la que eligió la persona o, por omisión, la
  # lectura de /accesibilidad (la mitad, el umbral y el doble, en la tinta).
  def opciones_servicios(%{} = opciones, _meta), do: opciones
  def opciones_servicios(nil, nil), do: Escala.por_omision()

  def opciones_servicios(nil, %{"umbral" => u}),
    do: %{Escala.por_omision() | metodo: "manual", clases: 4, cortes: [u / 2, u * 1.0, u * 2.0]}

  # Los minutos de todos los servicios pesan megas: sin la tabla abierta, al
  # plano va solo el que se pinta.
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
