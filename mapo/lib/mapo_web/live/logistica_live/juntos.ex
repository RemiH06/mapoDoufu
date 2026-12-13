defmodule MapoWeb.LogisticaLive.Juntos do
  @moduledoc """
  Varios planes de reparto encima del mismo plano, aunque sean de ciudades
  distintas (docs/producto/logistica.md). Cada plan se calcula solo, con su
  flota: aquí solo se dibujan juntos, cada uno con su tinta. Se abren de un
  mapa guardado (`/mapas/combinar`), que trae los planes copiados.
  """

  use MapoWeb, :live_view

  import MapoWeb.Cifras, only: [cifra: 2]
  import MapoWeb.LogisticaLive.Formato, only: [plural: 3]
  import MapoWeb.LogisticaLive.Hoja, only: [tinta: 1, totales: 1]
  import MapoWeb.LogisticaLive.Paradas

  alias Mapo.Limite
  alias Mapo.Mapas
  alias Mapo.MapoCore
  alias MapoWeb.Cita
  alias MapoWeb.LogisticaLive.Calculo
  alias MapoWeb.LogisticaLive.Url

  # Una tinta por plan.
  @max 5

  def max, do: @max

  @doc "Los parámetros del mapa guardado de varios planes: `[{nombre, params}]`."
  def a_params(planes) do
    for {{nombre, params}, i} <- Enum.with_index(planes, 1),
        {k, v} <- [{"nombre#{i}", nombre}, {"plan#{i}", URI.encode_query(params)}],
        into: %{},
        do: {k, v}
  end

  @doc "Los planes de un mapa guardado, del mismo modo."
  def de_params(params) do
    for i <- 1..@max, texto = params["plan#{i}"] do
      {params["nombre#{i}"] || "Plan #{i}", URI.decode_query(texto)}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="logistica" full_width?={true}>
      <:membrete><span class="mano">Planes juntos</span></:membrete>

      <div
        id="logistica-map"
        phx-hook="LogisticaMap"
        phx-update="ignore"
        class="plano-gl flex-1 min-h-0 w-full"
        role="region"
        aria-label="Plano con las rutas de todos los planes"
      >
      </div>

      <section
        id="hoja"
        class={["hoja logistica pegado", @plegada && "plegada"]}
        data-piel="movilidad"
        aria-labelledby="t-hoja"
      >
        <div class="hoja-cab">
          <h1 id="t-hoja">{@nombre}</h1>
          <button
            :if={Enum.any?(@planes, & &1.calculo)}
            type="button"
            id="abrir-lamina"
            class="chico"
            data-abrir-lamina
          >
            Descargar
          </button>
          <button
            type="button"
            class="chico plegar"
            phx-click="plegar"
            aria-expanded={to_string(!@plegada)}
          >
            {if @plegada, do: "Ver hoja", else: "Plegar"}
          </button>
          <span class="tipo">{length(@planes)} planes</span>
        </div>

        <p class="pista">
          Cada plan se calcula por su cuenta, con su propia flota. Para cambiar uno, ábrelo en <.link
            navigate={~p"/mapas"}
            class="enlace"
          >Guardados</.link>.
        </p>

        <ol class="lista" aria-label="Planes">
          <li
            :for={{p, k} <- Enum.with_index(@planes)}
            class="grupo"
            style={tinta(k)}
            id={"plan-#{k}"}
          >
            <div class="grupo-cab">
              <span class="tinta"></span> <b>{p.nombre}</b>
              <span class="num">{if p.calculo, do: "#{cifra(p.calculo.total, 1)} km"}</span>
              <span class="num detalle">
                {plural(num_paradas(p.paradas), "parada", "paradas")} · {plural(
                  total_vehiculos(p.flota),
                  "vehículo",
                  "vehículos"
                )}{if p.calculo, do: " · #{plural(length(p.calculo.rutas), "ruta", "rutas")}"}
              </span>
              <span :if={k == @en_curso} class="costos" role="status">Calculando...</span>
              <span :if={p.error} class="costos">{p.error}</span>
              <span :if={p.calculo && p.calculo.omitidas != []} class="costos">
                No entraron {length(p.calculo.omitidas)}
              </span>
              <span :if={p.calculo && p.calculo.metodo != "carretera_real"} class="costos">
                Línea recta aproximada
              </span>
            </div>
            <.totales :if={p.calculo} totales={p.calculo.totales} />
          </li>
        </ol>

        <div class="pie">
          <div class="botones">
            <button :if={@en_curso} type="button" class="boton" phx-click="cancelar">
              Cancelar el cálculo
            </button>
            <button
              :if={is_nil(@en_curso) and Enum.any?(@planes, &is_nil(&1.calculo))}
              type="button"
              class="boton primario"
              phx-click="calcular"
            >
              Calcular los que faltan
            </button>
          </div>
        </div>
      </section>

      <MapoWeb.Descarga.dialogo
        plano="logistica-map"
        titulo_datos="Capas"
        ayuda_datos="Las paradas y las rutas de todos los planes, tal como se ven en el plano."
        vacio="Calcula las rutas primero."
      />
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    case Mapas.obtener(socket.assigns.current_scope, params["mapa"]) do
      %{vista: "logistica/juntos"} = mapa ->
        planes =
          for {nombre, params} <- de_params(mapa.params), plan = Url.leer(params) do
            Map.merge(plan, %{nombre: nombre, calculo: nil, error: nil})
          end

        socket =
          assign(socket,
            page_title: mapa.nombre,
            nombre: mapa.nombre,
            planes: planes,
            en_curso: nil,
            plegada: false
          )

        {:ok, if(connected?(socket), do: socket |> pintar() |> seguir(0), else: socket)}

      _ ->
        {:ok,
         socket
         |> put_flash(:error, "Ese mapa guardado ya no existe o no es de tus equipos.")
         |> push_navigate(to: ~p"/mapas")}
    end
  end

  @impl true
  def handle_event("plegar", _params, socket),
    do: {:noreply, assign(socket, plegada: !socket.assigns.plegada)}

  def handle_event("cancelar", _params, socket),
    do: {:noreply, socket |> cancel_async(:plan) |> assign(en_curso: nil)}

  def handle_event("calcular", _params, %{assigns: %{en_curso: nil}} = socket),
    do: {:noreply, seguir(socket, 0)}

  def handle_event("lamina", _params, socket) do
    osm = Cita.armar("osm", que: "red de calles para las rutas").corta

    {:reply,
     %{
       lugar: socket.assigns.nombre,
       fecha: Cita.fecha_larga(Cita.hoy()),
       fuentes: [osm],
       fuentes_por_capa: %{"rutas" => [osm]},
       notas: ["Cada plan se calcula por su cuenta: las flotas no se comparten."]
     }, socket}
  end

  # El plano avisa de clics y arrastres que aquí no cambian nada.
  def handle_event(_evento, _params, socket), do: {:noreply, socket}

  # Uno tras otro: el cálculo ocupa al servidor, y así se ve avanzar.
  defp seguir(socket, desde) do
    siguiente =
      socket.assigns.planes
      |> Enum.with_index()
      |> Enum.find(fn {p, k} -> k >= desde and is_nil(p.calculo) end)

    case siguiente do
      nil ->
        assign(socket, en_curso: nil)

      {plan, k} ->
        scope = socket.assigns.current_scope
        {foto, vehiculos, solicitud} = Calculo.solicitud(plan.paradas, plan.flota, plan.opciones)

        socket
        |> assign(en_curso: k)
        |> start_async(:plan, fn ->
          {k, foto, vehiculos,
           Limite.pesada(scope, :vrp, fn -> MapoCore.vrp_calcular(solicitud) end)}
        end)
    end
  end

  @impl true
  def handle_async(:plan, {:ok, {k, foto, vehiculos, {:ok, resultado}}}, socket) do
    {:noreply,
     socket
     |> poner(k, %{calculo: Calculo.leer(resultado, foto, vehiculos), error: nil})
     |> pintar()
     |> seguir(k + 1)}
  end

  def handle_async(:plan, {:ok, {k, _foto, _vehiculos, {:error, motivo}}}, socket),
    do: {:noreply, socket |> poner(k, %{error: en_palabras(motivo)}) |> seguir(k + 1)}

  # Cancelado por la persona, o la tarea se cayó.
  def handle_async(:plan, {:exit, _motivo}, socket),
    do: {:noreply, assign(socket, en_curso: nil)}

  defp en_palabras({:status, 422, %{"detail" => %{"mensaje" => mensaje}}}), do: mensaje
  defp en_palabras({:status, 422, _}), do: "Ningún reparto cumple esas restricciones."
  defp en_palabras(_), do: "mapo_core no está disponible ahorita mismo."

  defp poner(socket, k, cambios),
    do: assign(socket, planes: List.update_at(socket.assigns.planes, k, &Map.merge(&1, cambios)))

  # Las marcas y las rutas de todos: la tinta es la del plan, no la del vehículo,
  # y las marcas no se mueven.
  defp pintar(socket) do
    planes = Enum.with_index(socket.assigns.planes)

    marcas =
      for {p, k} <- planes, m <- Calculo.marcas(p.paradas, p.flota, p.calculo) do
        rutas = if m.ruta, do: Enum.at(p.calculo.rutas, m.ruta).letra

        Map.merge(m, %{
          id: k * 1000 + m.id,
          nombre: "#{m.nombre}, #{p.nombre}",
          ruta: m.ruta && k,
          ruta_nombre: rutas && "#{p.nombre}, #{rutas}",
          fija: true
        })
      end

    rutas =
      for {p, k} <- planes, r <- Calculo.rutas(p.calculo) do
        Map.merge(r, %{nombre: "#{p.nombre}: #{r.nombre}", k: k})
      end

    socket
    |> push_event("paradas", %{paradas: marcas, vigente: true})
    |> push_event("rutas", %{rutas: rutas})
  end
end
