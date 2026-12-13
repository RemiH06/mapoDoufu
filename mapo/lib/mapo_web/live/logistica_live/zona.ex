defmodule MapoWeb.LogisticaLive.Zona do
  @moduledoc """
  La zona de reparto de /logistica (docs/producto/logistica.md): una zona, un
  depósito y cuántas entregas al día; mapo_core sortea las entregas tres
  veces y dice cuántos vehículos hacen falta y lo que cuesta, como rango
  entre sorteos. Los eventos le llegan de `MapoWeb.LogisticaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.LogisticaLive.Flota
  import MapoWeb.LogisticaLive.Formato

  alias Mapo.Limite
  alias Mapo.MapoCore
  alias MapoWeb.ZonaSelector
  alias MapoWeb.LogisticaLive.Flota

  @claves_tipo Flota.claves_tipo()

  def hoja_zona(assigns) do
    ~H"""
    <div class="zona-reparto">
      <.live_component
        module={ZonaSelector}
        id="zona"
        zona={@zona}
        scope={@current_scope}
        etiqueta="Zona"
      />
      <p class={["pista", @zdep && "puesto"]}>
        <%= if @zdep do %>
          Depósito en {cifra(@zdep.lat, 4)}, {cifra(@zdep.lon, 4)}. Toca el plano para moverlo.
        <% else %>
          Toca el plano donde está el depósito.
        <% end %>
      </p>
      <%!-- Con resultado, va arriba: en la charola del celular, el formulario lo tapaba. --%>
      <.resultado_zona :if={@zres} r={@zres} />
      <.form for={@zform} id="reparto-form" phx-change="zcambio" phx-submit="simular">
        <div class="pareja">
          <.input
            field={@zform[:entregas]}
            type="number"
            label="Entregas al día"
            min="2"
            max="150"
          />
          <.input
            field={@zform[:fuente]}
            type="select"
            label="Repartidas según"
            options={[{"viviendas del censo", "viviendas"}, {"negocios de un rubro", "negocios"}]}
          />
        </div>

        <.input
          :if={@zform[:fuente].value == "negocios"}
          field={@zform[:rubro]}
          type="text"
          label="Rubro"
          placeholder="farmacia, tortillería, abarrotes..."
          maxlength="80"
        />
        <div class="pareja">
          <.input field={@zform[:tipo]} type="select" label="Vehículo" options={opciones_tipo()} />
          <.input field={@zform[:max_veh]} type="number" label="Hasta" min="1" max="40" />
        </div>

        <div class="pareja">
          <.input field={@zform[:cap]} type="number" label="Entregas por viaje" min="1" max="10000" />
          <.input
            field={@zform[:rend]}
            type="number"
            label="km por litro"
            min="0.5"
            max="100"
            step="0.5"
          />
        </div>

        <div class="pareja">
          <.input field={@zform[:jornada_h]} type="select" label="Jornada" options={@jornadas} />
          <.input
            field={@zform[:servicio]}
            type="number"
            label="Minutos por entrega"
            min="0"
            max="120"
          />
        </div>
        <.input field={@zform[:sin_cuotas]} type="checkbox" label="Evitar autopistas de cuota" />
        <p :if={@zerror} class="aviso">{@zerror}</p>

        <div class="botones">
          <button
            type="submit"
            class="boton primario"
            disabled={@zcalculando || is_nil(@zona) || is_nil(@zdep)}
          >
            {if @zcalculando, do: "Sorteando y repartiendo...", else: "Simular el reparto"}
          </button>
          <button :if={@zcalculando} type="button" class="boton" phx-click="cancelar">
            Cancelar
          </button>
        </div>
      </.form>
    </div>
    """
  end

  attr :r, :map, required: true

  defp resultado_zona(assigns) do
    ~H"""
    <section class="resultado-zona" aria-labelledby="t-resultado-zona">
      <h2 id="t-resultado-zona">
        {plural(@r.n, "sorteo", "sorteos")} de {@r.entregas} entregas
      </h2>

      <dl>
        <div>
          <dt>Vehículos</dt>

          <dd class="cifra-grande">{rango(@r.resumen["vehiculos"], &to_string/1)}</dd>
        </div>

        <div>
          <dt>Atendidas</dt>

          <dd>
            {rango(@r.resumen["atendidas"], &to_string/1)} de {@r.entregas}
            <small :if={max_de(@r.resumen["fuera_de_alcance"]) > 0}>
              {rango(@r.resumen["fuera_de_alcance"], &to_string/1)} fuera de alcance: ir, entregar y volver pasa de la jornada
            </small>

            <small :if={@r.falta_flota}>
              al resto le faltó flota: sube el número de vehículos o la jornada
            </small>
          </dd>
        </div>

        <div>
          <dt>Recorrido al día</dt>

          <dd>{rango(@r.resumen["km"], &"#{cifra(&1, 0)}")} km</dd>
        </div>

        <div>
          <dt>Jornada más larga</dt>

          <dd>{rango(@r.resumen["minutos_max"], &duracion/1)}</dd>
        </div>

        <div :if={@r.resumen["combustible"]}>
          <dt>Combustible al día</dt>

          <dd>
            {rango(@r.resumen["combustible"], &pesos/1)} <small :if={@r.precio}>{@r.precio}</small>
          </dd>
        </div>

        <div :if={@r.resumen["casetas_max"] && max_de(@r.resumen["casetas_max"]) > 0}>
          <dt>Casetas al día</dt>

          <dd>
            {rango_pesos(min_de(@r.resumen["casetas_min"]), max_de(@r.resumen["casetas_max"]))}
          </dd>
        </div>

        <div :if={@r.resumen["km_cuota"] && max_de(@r.resumen["km_cuota"]) > 0}>
          <dt>En cuota</dt>

          <dd>{rango(@r.resumen["km_cuota"], &"#{cifra(&1, 0)}")} km</dd>
        </div>
      </dl>

      <p class="metodo">
        {@r.metodo_texto}
      </p>
    </section>
    """
  end

  # Zona de reparto: el formulario se guarda tal cual y se valida al simular.
  def evento("zcambio", %{"zona" => params}, socket) do
    anterior = socket.assigns.zform.params
    # Otro tipo de vehículo trae sus valores de partida.
    params =
      if params["tipo"] != anterior["tipo"] and params["tipo"] in @claves_tipo do
        t = tipo(params["tipo"])
        Map.merge(params, %{"cap" => to_string(t.cap), "rend" => to_string(t.rend)})
      else
        params
      end

    {:noreply, assign(socket, zform: zona_form(params), zerror: nil)}
  end

  def evento("simular", _params, %{assigns: %{zcalculando: true}} = socket),
    do: {:noreply, socket}

  def evento("simular", %{"zona" => params}, socket) do
    socket = assign(socket, zform: zona_form(params))

    with {:ok, solicitud} <- zona_solicitud(params, socket.assigns),
         true <-
           Limite.pesada?(socket.assigns.current_scope, :vrp_zona) ||
             {:error, Limite.aviso_pesadas()} do
      {:noreply,
       socket
       |> assign(zcalculando: true, zerror: nil)
       |> start_async(:zona, fn -> {solicitud, MapoCore.vrp_zona(solicitud)} end)}
    else
      {:error, mensaje} -> {:noreply, assign(socket, zerror: mensaje)}
    end
  end

  def zona_params_iniciales do
    t = tipo("van")

    %{
      "entregas" => "50",
      "fuente" => "viviendas",
      "rubro" => "",
      "tipo" => "van",
      "cap" => to_string(t.cap),
      "rend" => to_string(t.rend),
      "max_veh" => "10",
      "jornada_h" => "8",
      "servicio" => "5",
      "sin_cuotas" => "false"
    }
  end

  def zona_form(params), do: to_form(params, as: "zona")

  defp zona_solicitud(params, assigns) do
    entregas = entero_o(params["entregas"], 0)
    cap = entero_o(params["cap"], 0)
    max_veh = entero_o(params["max_veh"], 0)
    t = tipo(params["tipo"]) || tipo("van")

    cond do
      is_nil(assigns.zona) ->
        {:error, "Elige una zona."}

      is_nil(assigns.zdep) ->
        {:error, "Toca el plano donde está el depósito."}

      entregas not in 2..150 ->
        {:error, "Las entregas al día van de 2 a 150."}

      cap not in 1..10_000 ->
        {:error, "Las entregas por viaje van de 1 a 10,000."}

      max_veh not in 1..40 ->
        {:error, "Caben de 1 a 40 vehículos."}

      params["fuente"] == "negocios" and String.trim(params["rubro"] || "") == "" ->
        {:error, "Escribe el rubro de los negocios."}

      true ->
        jornada = entero_o(params["jornada_h"], nil)

        {:ok,
         %{
           zona: assigns.zona["clave"],
           deposito_lat: assigns.zdep.lat,
           deposito_lon: assigns.zdep.lon,
           entregas: entregas,
           fuente: if(params["fuente"] == "negocios", do: "negocios", else: "viviendas"),
           rubro: if(params["fuente"] == "negocios", do: String.trim(params["rubro"])),
           vehiculo: %{
             capacidad: cap,
             tipo: t.clave,
             clase: t.clase,
             combustible: t.comb,
             rendimiento_km_l: decimal(params["rend"], t.rend)
           },
           max_vehiculos: max_veh,
           jornada_min: jornada && jornada * 60,
           servicio_min: params["servicio"] |> entero_o(5) |> max(0) |> min(120),
           evitar_cuotas: params["sin_cuotas"] == "true"
         }}
    end
  end

  # El sorteo 1 en el plano: el depósito, las entregas con la tinta de su
  # vehículo (las que no entraron, huecas) y las rutas.
  def pintar_zona(socket) do
    %{zdep: dep, zres: zres, zona: zona} = socket.assigns

    {puntos, rutas} =
      case zres do
        nil ->
          {[], []}

        %{primero: s} ->
          ks =
            for {r, k} <- Enum.with_index(s["rutas"] || []),
                i <- Enum.slice(r["orden_paradas"], 1..-2//1),
                into: %{},
                do: {i, k}

          puntos =
            s["puntos"]
            |> Enum.with_index(1)
            |> Enum.map(fn {[lon, lat], i} -> [lon, lat, Map.get(ks, i, -1)] end)

          rutas =
            for {r, k} <- Enum.with_index(s["rutas"] || []) do
              %{
                nombre: "Vehículo #{k + 1}",
                km: r["distancia_km"],
                minutos: r["minutos"],
                geometria: r["geometria"],
                puntos:
                  Enum.map(r["orden_paradas"], fn
                    0 -> [dep.lat, dep.lon]
                    i -> s["puntos"] |> Enum.at(i - 1) |> Enum.reverse()
                  end)
              }
            end

          {puntos, rutas}
      end

    socket
    |> push_event("paradas", %{paradas: [], vigente: true})
    |> push_event("rutas", %{rutas: rutas})
    |> push_event("entregas", %{
      puntos: puntos,
      deposito: dep && [dep.lon, dep.lat],
      zona: zona && zona["geojson"]
    })
  end

  def precio_texto(%{"rutas" => [r | _]}) do
    case r["combustible"] do
      %{"precio" => p, "lugar" => lugar, "fecha" => fecha} when is_number(p) ->
        "#{combustible_nombre(r["combustible"]["producto"])} a #{pesos_centavos(p)} el litro, mediana de #{lugar} (CRE, #{fecha})"

      _ ->
        nil
    end
  end

  def precio_texto(_), do: nil

  defp pesos_centavos(v), do: "$" <> cifra(v, 2)

  def metodo_zona(r, solicitud) do
    fuente =
      if solicitud.fuente == "negocios",
        do:
          "entre #{cifra(r["universo"])} negocios #{if r["filtro"], do: "de #{String.downcase(r["filtro"])}", else: "con “#{solicitud.rubro}”"} de DENUE",
        else: "en las AGEB, según sus #{cifra(r["universo"])} viviendas habitadas (Censo 2020)"

    recta =
      if Enum.any?(r["sorteos"], &(&1["metodo"] != "carretera_real")),
        do: " Sin OSRM, en línea recta: tómalo como aproximado.",
        else: ""

    "Cada sorteo pone #{solicitud.entregas} entregas al azar #{fuente} y las reparte con " <>
      "la menor cantidad de vehículos. El plano muestra el primero; los demás dan el rango." <>
      recta
  end

  defp rango(nil, _f), do: "sin dato"
  defp rango([a, a], f), do: f.(a)
  defp rango([a, b], f), do: "#{f.(a)} a #{f.(b)}"

  defp min_de(nil), do: 0
  defp min_de([a, _]), do: a

  defp max_de(nil), do: 0
  defp max_de([_, b]), do: b
end
