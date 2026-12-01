defmodule MapoWeb.LogisticaLive.Index do
  use MapoWeb, :live_view

  import MapoWeb.LogisticaLive.Flota
  import MapoWeb.LogisticaLive.Formato
  import MapoWeb.LogisticaLive.Hoja
  import MapoWeb.LogisticaLive.Paradas
  import MapoWeb.LogisticaLive.Zona

  alias Mapo.{Limite, MapoCore}
  alias MapoWeb.Cita
  alias MapoWeb.LogisticaLive.Flota
  alias MapoWeb.LogisticaLive.Zona
  alias MapoWeb.ZonaSelector

  # El plano ocupa la mesa y encima queda una sola hoja de ruta
  # (design/mesa_planeacion/logistica.html), con dos modos (sesión 29i,
  # docs/producto/logistica.md):
  #
  # - Paradas: las marcas del equipo, puestas con un clic. Una o varias son
  #   depósito; la flota va por grupos (tipo, cuántos, capacidad, rendimiento y
  #   de qué depósito salen) y cada parada puede tener ventana de horario y decir
  #   qué tipos de vehículo pueden llegar. Si algo cambia después de calcular,
  #   las rutas se quedan pero dejan de estar vigentes: nunca se muestra una ruta
  #   vieja como si correspondiera.
  # - Zona de reparto: una zona, un depósito y cuántas entregas al día; mapo_core
  #   sortea las entregas tres veces y dice cuántos vehículos hacen falta y lo que
  #   cuesta, como rango entre sorteos.
  #
  # El estado vive aquí; el hook solo dibuja y avisa.

  @letras ~w(A B C D E F G H I J)
  @max_paradas 50
  @max_vehiculos length(@letras)
  @max_depositos 5

  @claves_tipo Flota.claves_tipo()
  @jornadas [{"Sin límite", ""}] ++ for(h <- 4..12, do: {"#{h} horas", "#{h}"})

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="logistica" full_width?={true}>
      <:membrete><span class="mano">Rutas de reparto</span></:membrete>

      <div
        id="logistica-map"
        phx-hook="LogisticaMap"
        phx-update="ignore"
        class="plano-gl flex-1 min-h-0 w-full"
        role="region"
        aria-label={
          if @modo == "zona",
            do: "Plano para poner el depósito de la zona",
            else: "Plano para poner paradas"
        }
      >
      </div>

      <section
        id="hoja"
        class={["hoja logistica pegado", @plegada && "plegada"]}
        data-piel="movilidad"
        aria-labelledby="t-hoja"
      >
        <div class="hoja-cab">
          <h1 id="t-hoja">{if @modo == "zona", do: "Zona de reparto", else: "Hoja de ruta"}</h1>

          <button
            :if={if @modo == "zona", do: @zres, else: @calculo}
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
          <span :if={@modo == "paradas"} class="tipo">{num_paradas(@paradas)} paradas</span>
        </div>

        <div class="modos" role="group" aria-label="Qué calcular">
          <button
            :for={{modo, texto} <- [{"paradas", "Paradas"}, {"zona", "Zona de reparto"}]}
            type="button"
            id={"modo-#{modo}"}
            class="chico"
            phx-click="modo"
            phx-value-modo={modo}
            aria-pressed={to_string(@modo == modo)}
          >
            {texto}
          </button>
        </div>

        <%= if @modo == "paradas" do %>
          <.hoja_paradas {assigns} />
        <% else %>
          <.hoja_zona {assigns} />
        <% end %>
      </section>

      <MapoWeb.Descarga.dialogo
        plano="logistica-map"
        titulo_datos="Capas"
        ayuda_datos="Las paradas o entregas y las rutas calculadas, tal como se ven en el plano."
        vacio="Calcula las rutas primero."
      />
    </Layouts.app>
    """
  end

  # ------------------------------------------------------------------ paradas

  # ------------------------------------------------------------------ zona

  # ------------------------------------------------------------------ mount

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Logística",
       modo: "paradas",
       paradas: [],
       siguiente: 1,
       flota: [grupo(1, "van")],
       siguiente_grupo: 2,
       opciones: %{jornada_h: nil, servicio: 5, sin_cuotas: false},
       calculo: nil,
       vigente: true,
       error: nil,
       calculando: false,
       plegada: false,
       flota_abierta: true,
       jornadas: @jornadas,
       max_vehiculos: @max_vehiculos,
       zona: nil,
       zdep: nil,
       zform: zona_form(zona_params_iniciales()),
       zres: nil,
       zcalculando: false,
       zerror: nil
     )
     |> ZonaSelector.con_zona_inicial()}
  end

  @impl true
  def handle_info({:zona_elegida, zona}, socket) do
    {:noreply, socket |> assign(zona: zona, zres: nil, zerror: nil) |> pintar_zona()}
  end

  # ------------------------------------------------------------------ eventos

  @impl true
  def handle_event("modo", %{"modo" => modo}, socket) when modo in ["paradas", "zona"] do
    socket = assign(socket, modo: modo)
    {:noreply, if(modo == "zona", do: pintar_zona(socket), else: pintar_paradas(socket))}
  end

  def handle_event("poner", %{"lat" => lat, "lon" => lon}, %{assigns: %{modo: "zona"}} = socket)
      when is_number(lat) and is_number(lon) do
    {:noreply, socket |> assign(zdep: %{lat: lat, lon: lon}, zres: nil) |> pintar_zona()}
  end

  def handle_event("poner", %{"lat" => lat, "lon" => lon}, socket)
      when is_number(lat) and is_number(lon) do
    if length(socket.assigns.paradas) >= @max_paradas do
      {:noreply, put_flash(socket, :error, "Caben hasta #{@max_paradas} paradas por cálculo.")}
    else
      %{paradas: paradas, siguiente: n} = socket.assigns
      dep = if depositos(paradas) == [], do: 1
      parada = %{id: n, lat: lat, lon: lon, demanda: 1, dep: dep, ventana: nil, tipos: nil}

      {:noreply,
       socket
       |> assign(siguiente: n + 1)
       |> cambiar(paradas ++ [parada])}
    end
  end

  def handle_event("mover", %{"id" => id, "lat" => lat, "lon" => lon}, socket)
      when is_number(lat) and is_number(lon) do
    {:noreply, actualizar(socket, entero(id), &%{&1 | lat: lat, lon: lon})}
  end

  # Coordenadas que no son números (no salen del hook) se ignoran.
  def handle_event(evento, _params, socket) when evento in ["poner", "mover"],
    do: {:noreply, socket}

  def handle_event("demanda", %{"campo" => id, "d" => d}, socket) do
    {:noreply, actualizar(socket, entero(id), &%{&1 | demanda: max(&1.demanda + entero(d), 0)})}
  end

  def handle_event("quitar", %{"id" => id}, socket) do
    id = entero(id)
    paradas = Enum.reject(socket.assigns.paradas, &(&1.id == id))
    # Sin depósito, la primera que queda lo es: nunca hay paradas sin depósito.
    paradas =
      case {depositos(paradas), paradas} do
        {[], [primera | resto]} -> [%{primera | dep: 1} | resto]
        _ -> paradas
      end

    {:noreply, socket |> reasignar_flota(paradas) |> cambiar(paradas)}
  end

  # Otro depósito: la parada pasa a serlo, con el número siguiente.
  def handle_event("volver_deposito", %{"id" => id}, socket) do
    id = entero(id)
    paradas = socket.assigns.paradas

    if length(depositos(paradas)) >= @max_depositos do
      {:noreply, put_flash(socket, :error, "Caben hasta #{@max_depositos} depósitos.")}
    else
      dep = (depositos(paradas) |> Enum.map(& &1.dep) |> Enum.max(fn -> 0 end)) + 1
      {:noreply, actualizar(socket, id, &%{&1 | dep: &1.dep || dep})}
    end
  end

  def handle_event("dejar_deposito", %{"id" => id}, socket) do
    id = entero(id)
    paradas = socket.assigns.paradas

    if length(depositos(paradas)) <= 1 do
      {:noreply, socket}
    else
      paradas = Enum.map(paradas, &if(&1.id == id, do: %{&1 | dep: nil}, else: &1))
      {:noreply, socket |> reasignar_flota(paradas) |> cambiar(paradas)}
    end
  end

  # Desde la ficha del plano: "09:00" y "13:00", o vacías para quitarla.
  def handle_event("ventana", %{"id" => id, "ini" => ini, "fin" => fin}, socket) do
    ventana =
      case {minutos_de(ini), minutos_de(fin)} do
        {a, b} when is_integer(a) and is_integer(b) and a < b -> %{ini: a, fin: b}
        _ -> nil
      end

    {:noreply, actualizar(socket, entero(id), &%{&1 | ventana: ventana})}
  end

  # Quién puede llegar a una parada: se marca o desmarca un tipo de la flota.
  def handle_event("tipo_parada", %{"id" => id, "tipo" => tipo}, socket)
      when tipo in @claves_tipo do
    en_flota = tipos_flota(socket.assigns.flota)

    {:noreply,
     actualizar(socket, entero(id), fn p ->
       actuales = p.tipos || en_flota

       nuevos =
         if tipo in actuales, do: List.delete(actuales, tipo), else: [tipo | actuales]

       %{p | tipos: if(Enum.sort(nuevos) == Enum.sort(en_flota), do: nil, else: nuevos)}
     end)}
  end

  def handle_event("grupo", %{"g" => %{"id" => id} = g}, socket) do
    id = entero(id)

    flota =
      Enum.map(socket.assigns.flota, fn actual ->
        cond do
          actual.id != id ->
            actual

          # Otro tipo trae su capacidad y rendimiento de partida.
          g["tipo"] in @claves_tipo and g["tipo"] != actual.tipo ->
            %{grupo(id, g["tipo"]) | n: actual.n, dep: actual.dep}

          true ->
            %{actual | rend: decimal(g["rend"], actual.rend), dep: entero_o(g["dep"], actual.dep)}
        end
      end)

    {:noreply, socket |> assign(flota: flota) |> cambiar(socket.assigns.paradas)}
  end

  def handle_event("grupo_paso", %{"campo" => campo, "d" => d}, socket) do
    d = entero(d)

    flota =
      case String.split(campo, ":") do
        ["n", id] ->
          libres = @max_vehiculos - total_vehiculos(socket.assigns.flota)

          cambiar_grupo(
            socket.assigns.flota,
            entero(id),
            &%{&1 | n: max(&1.n + min(d, libres), 1)}
          )

        ["cap", id] ->
          cambiar_grupo(socket.assigns.flota, entero(id), &%{&1 | cap: paso_capacidad(&1.cap, d)})

        _ ->
          socket.assigns.flota
      end

    {:noreply, socket |> assign(flota: flota) |> cambiar(socket.assigns.paradas)}
  end

  def handle_event("agregar_grupo", _params, socket) do
    %{flota: flota, siguiente_grupo: n, paradas: paradas} = socket.assigns

    if total_vehiculos(flota) >= @max_vehiculos do
      {:noreply, socket}
    else
      dep = paradas |> depositos() |> Enum.map(& &1.dep) |> List.first(1)
      grupo = %{grupo(n, "moto") | dep: dep}

      {:noreply,
       socket |> assign(flota: flota ++ [grupo], siguiente_grupo: n + 1) |> cambiar(paradas)}
    end
  end

  def handle_event("quitar_grupo", %{"id" => id}, socket) do
    id = entero(id)
    flota = Enum.reject(socket.assigns.flota, &(&1.id == id))
    flota = if flota == [], do: socket.assigns.flota, else: flota
    {:noreply, socket |> assign(flota: flota) |> cambiar(socket.assigns.paradas)}
  end

  def handle_event("opciones", %{"op" => op}, socket) do
    opciones = %{
      jornada_h: entero_o(op["jornada_h"], nil),
      servicio: op["servicio"] |> entero_o(5) |> max(0) |> min(120),
      sin_cuotas: op["sin_cuotas"] == "true"
    }

    {:noreply, socket |> assign(opciones: opciones) |> cambiar(socket.assigns.paradas)}
  end

  def handle_event("limpiar", _params, socket) do
    {:noreply,
     socket
     |> assign(calculo: nil, siguiente: 1)
     |> push_event("rutas", %{rutas: []})
     |> cambiar([])}
  end

  # El clic en el resumen ya abre o cierra el <details>; aquí se lleva la cuenta
  # para que el siguiente render no lo regrese.
  def handle_event("plegar_flota", _params, socket) do
    {:noreply, assign(socket, flota_abierta: !socket.assigns.flota_abierta)}
  end

  # Lo que "Descargar" (assets/js/lamina.js) no sabe del plano: el lugar, la red
  # con que se rutea y el método del cálculo.
  def handle_event("lamina", _params, socket) do
    a = socket.assigns
    osm = Cita.armar("osm", que: "red de calles para las rutas").corta

    {lugar, notas} =
      if a.modo == "zona" do
        nombre = a.zona && a.zona["nombre"]
        notas = if a.zres, do: [a.zres.metodo_texto, a.zres.precio], else: []
        {if(nombre, do: "Zona de reparto: #{nombre}", else: "Zona de reparto"), notas}
      else
        c = a.calculo

        notas = [
          c && c.metodo != "carretera_real" && "Rutas en línea recta: tómalas como aproximadas.",
          c && !a.vigente && "Las rutas ya no corresponden a las paradas: falta recalcular."
        ]

        {"Hoja de ruta", notas}
      end

    {:reply,
     %{
       lugar: lugar,
       fecha: Cita.fecha_larga(Cita.hoy()),
       fuentes: [osm],
       fuentes_por_capa: %{"rutas" => [osm]},
       notas: Enum.filter(notas, &is_binary/1)
     }, socket}
  end

  def handle_event("plegar", _params, socket) do
    {:noreply, assign(socket, plegada: !socket.assigns.plegada)}
  end

  # El botón se deshabilita mientras calcula, pero un doble clic llega antes
  # del re-render: sin esto, mapo_core resolvería el mismo VRP dos veces.
  def handle_event("calcular", _params, %{assigns: %{calculando: true}} = socket),
    do: {:noreply, socket}

  def handle_event("calcular", _params, socket) do
    %{paradas: paradas, flota: flota, opciones: opciones, current_scope: scope} = socket.assigns

    if num_paradas(paradas) < 1 do
      {:noreply,
       put_flash(socket, :error, "Agrega al menos 2 paradas (la primera es el depósito).")}
    else
      {foto, vehiculos, solicitud} = solicitud(paradas, flota, opciones)

      {:noreply,
       socket
       |> assign(calculando: true, error: nil)
       |> start_async(:vrp, fn ->
         vrp = Limite.pesada(scope, :vrp, fn -> MapoCore.vrp_calcular(solicitud) end)
         {{paradas, flota, opciones}, foto, vehiculos, vrp}
       end)}
    end
  end

  def handle_event(evento, params, socket) when evento in ~w(zcambio simular),
    do: Zona.evento(evento, params, socket)

  # ------------------------------------------------------------------ respuestas

  @impl true
  def handle_async(:vrp, {:ok, {estado, foto, vehiculos, {:ok, resultado}}}, socket) do
    rutas =
      for ruta <- resultado["rutas"], length(ruta["orden_paradas"]) > 2 do
        visitadas = Enum.map(ruta["orden_paradas"], &Enum.at(foto, &1))
        v = Enum.at(vehiculos, ruta["vehiculo_id"])

        %{
          letra: Enum.at(@letras, ruta["vehiculo_id"]),
          tipo: v.tipo,
          cap: v.capacidad,
          ids: Enum.map(visitadas, & &1.id),
          km: ruta["distancia_km"] / 1,
          minutos: ruta["minutos"],
          carga: ruta["carga"],
          combustible: ruta["combustible"],
          casetas: ruta["casetas"],
          km_cuota: ruta["km_cuota"],
          libre: ruta["libre"],
          geometria: ruta["geometria"],
          puntos: Enum.map(visitadas, &[&1.lat, &1.lon])
        }
      end

    calculo = %{
      metodo: resultado["metodo"],
      total: resultado["distancia_total_km"] / 1,
      totales: resultado["totales"],
      rutas: rutas,
      omitidas:
        Enum.map(resultado["omitidas"] || [], &{Enum.at(foto, &1["parada"]).id, &1["motivo"]})
    }

    # Si la persona siguió editando mientras se calculaba, el resultado ya
    # llega viejo.
    a = socket.assigns
    vigente = estado == {a.paradas, a.flota, a.opciones}

    {:noreply,
     socket
     |> assign(calculo: calculo, vigente: vigente, calculando: false, flota_abierta: false)
     |> pintar_paradas()}
  end

  def handle_async(:vrp, {:ok, {_estado, _foto, _veh, {:error, {:status, 422, cuerpo}}}}, socket) do
    # El detalle es texto, o `%{"mensaje" => ...}` si es el tope de Limite.pesada.
    mensaje = if is_map(cuerpo), do: with(%{"mensaje" => m} <- cuerpo["detail"], do: m)

    mensaje =
      if is_binary(mensaje), do: mensaje, else: "Ningún reparto cumple esas restricciones."

    {:noreply, assign(socket, calculando: false, error: mensaje)}
  end

  def handle_async(:vrp, _fallo, socket) do
    {:noreply,
     socket
     |> assign(calculando: false)
     |> put_flash(:error, "mapo_core no está disponible ahorita mismo, intenta de nuevo.")}
  end

  def handle_async(:zona, {:ok, {solicitud, {:ok, r}}}, socket) do
    primero = hd(r["sorteos"])

    zres = %{
      n: length(r["sorteos"]),
      entregas: solicitud.entregas,
      resumen: r["resumen"],
      falta_flota: Enum.any?(r["sorteos"], &(&1["sin_flota"] > 0)),
      precio: precio_texto(primero),
      metodo_texto: metodo_zona(r, solicitud),
      primero: primero
    }

    {:noreply, socket |> assign(zres: zres, zcalculando: false) |> pintar_zona()}
  end

  def handle_async(:zona, {:ok, {_solicitud, {:error, {:status, status, cuerpo}}}}, socket)
      when status in [404, 422] do
    mensaje = if is_map(cuerpo) and is_binary(cuerpo["detail"]), do: cuerpo["detail"]

    {:noreply,
     assign(socket,
       zcalculando: false,
       zerror: mayuscula(mensaje || "No se pudo simular con esos datos.")
     )}
  end

  def handle_async(:zona, _fallo, socket) do
    {:noreply,
     assign(socket,
       zcalculando: false,
       zerror: "mapo_core no está disponible ahorita mismo, intenta de nuevo."
     )}
  end

  # ------------------------------------------------------------------ paradas: estado

  defp grupo(id, clave) do
    t = tipo(clave)
    %{id: id, tipo: clave, n: 1, cap: t.cap, rend: t.rend, dep: 1}
  end

  defp cambiar_grupo(flota, id, fun),
    do: Enum.map(flota, &if(&1.id == id, do: fun.(&1), else: &1))

  # Capacidad en pasos que crecen con ella: de 1 en 1 hasta 10, de 5 hasta 100...
  defp paso_capacidad(cap, d) do
    salto =
      cond do
        cap + d * 1 <= 10 and cap <= 10 -> 1
        cap < 100 or (cap == 100 and d < 0) -> 5
        cap < 1000 or (cap == 1000 and d < 0) -> 50
        true -> 500
      end

    (cap + d * salto) |> max(1) |> min(10_000)
  end

  # Si un depósito deja de serlo, sus vehículos pasan al primero que quede.
  defp reasignar_flota(socket, paradas) do
    deps = paradas |> depositos() |> Enum.map(& &1.dep)
    primero = List.first(deps, 1)

    assign(socket,
      flota:
        Enum.map(socket.assigns.flota, &if(&1.dep in deps, do: &1, else: %{&1 | dep: primero}))
    )
  end

  defp actualizar(socket, id, fun) do
    paradas = Enum.map(socket.assigns.paradas, &if(&1.id == id, do: fun.(&1), else: &1))
    cambiar(socket, paradas)
  end

  defp cambiar(socket, paradas) do
    socket
    |> assign(paradas: paradas, vigente: false, error: nil)
    |> pintar_paradas()
  end

  defp tipos_flota(flota), do: flota |> Enum.map(& &1.tipo) |> Enum.uniq()

  # Lo que va a mapo_core: los depósitos sin vehículos no van (serían una entrega
  # más), y cada grupo se abre en sus vehículos, con su letra en orden.
  defp solicitud(paradas, flota, opciones) do
    con_vehiculos = MapSet.new(flota, & &1.dep)
    foto = Enum.reject(paradas, &(&1.dep && not MapSet.member?(con_vehiculos, &1.dep)))

    indice =
      for {p, i} <- Enum.with_index(foto), p.dep, into: %{}, do: {p.dep, i}

    vehiculos =
      for g <- flota, _ <- 1..g.n do
        t = tipo(g.tipo)

        %{
          capacidad: g.cap,
          deposito: indice[g.dep],
          tipo: g.tipo,
          clase: t.clase,
          combustible: t.comb,
          rendimiento_km_l: g.rend
        }
      end

    paradas_req =
      Enum.map(foto, fn p ->
        base = %{lat: p.lat, lon: p.lon, demanda: if(p.dep, do: 0, else: p.demanda)}

        if p.dep do
          base
        else
          base
          |> Map.put(:servicio_min, opciones.servicio)
          |> Map.put(:tipos, p.tipos)
          |> Map.merge(
            if p.ventana,
              do: %{ventana_inicio_min: p.ventana.ini, ventana_fin_min: p.ventana.fin},
              else: %{}
          )
        end
      end)

    solicitud = %{
      paradas: paradas_req,
      vehiculos: vehiculos,
      deposito: vehiculos |> hd() |> Map.fetch!(:deposito),
      jornada_min: opciones.jornada_h && opciones.jornada_h * 60,
      evitar_cuotas: opciones.sin_cuotas
    }

    {foto, vehiculos, solicitud}
  end

  # ------------------------------------------------------------------ paradas: plano

  # Le manda al hook las paradas ya clasificadas: depósito, vehículo o sin ruta,
  # y las rutas del cálculo vigente o no.
  defp pintar_paradas(socket) do
    %{paradas: paradas, calculo: calculo, vigente: vigente, flota: flota} = socket.assigns
    en_flota = Enum.map(tipos_flota(flota), &%{clave: &1, nombre: nombre_tipo(&1)})
    multiples = length(depositos(paradas)) > 1

    marcas =
      Enum.map(paradas, fn p ->
        %{
          id: p.id,
          lat: p.lat,
          lon: p.lon,
          demanda: p.demanda,
          deposito: p.dep != nil,
          etiqueta: etiqueta(p),
          nombre: nombre(p),
          ruta: ruta_de(p.id, calculo),
          omitida: omitida?(p.id, calculo),
          ventana: p.ventana && %{ini: hora(p.ventana.ini), fin: hora(p.ventana.fin)},
          tipos: p.tipos || Enum.map(en_flota, & &1.clave),
          flota: en_flota,
          quitar_deposito: p.dep != nil and multiples
        }
      end)

    # Con nombre, km y minutos para la leyenda y los datos de "Descargar".
    rutas =
      if calculo,
        do:
          Enum.map(calculo.rutas, fn r ->
            r
            |> Map.take([:geometria, :puntos, :km, :minutos])
            |> Map.put(:nombre, "#{r.letra}, #{nombre_tipo(r.tipo)}")
          end),
        else: []

    socket
    |> push_event("entregas", %{puntos: [], deposito: nil})
    |> push_event("paradas", %{paradas: marcas, vigente: vigente})
    |> push_event("rutas", %{rutas: rutas})
  end

  # ------------------------------------------------------------------ costos en texto

  defp minutos_de(texto) when is_binary(texto) do
    case Regex.run(~r/^(\d{1,2}):(\d{2})$/, texto) do
      [_, h, m] ->
        {h, m} = {String.to_integer(h), String.to_integer(m)}
        if h < 24 and m < 60, do: h * 60 + m

      _ ->
        nil
    end
  end

  defp minutos_de(_), do: nil

  # ------------------------------------------------------------------ zona: estado

  # ------------------------------------------------------------------ números

  defp entero(v) when is_integer(v), do: v

  defp entero(v) do
    case Integer.parse(to_string(v)) do
      {n, _} -> n
      :error -> 0
    end
  end
end
