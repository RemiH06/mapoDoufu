defmodule MapoWeb.LogisticaLive.Index do
  use MapoWeb, :live_view

  import MapoWeb.Cifras

  alias Mapo.MapoCore
  alias MapoWeb.Cita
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

  # Una tinta por vehículo: los anillos del logo, empezando por movilidad.
  @tintas ~w(--f-movilidad --f-urbanismo --f-demografia --f-comercio --f-seguridad)
  @letras ~w(A B C D E F G H I J)
  @max_paradas 50
  @max_vehiculos length(@letras)
  @max_depositos 5

  # Tipos de vehículo: clase de caseta de CAPUFE, combustible de la CRE y valores
  # de partida de capacidad y rendimiento (km por litro), que cada quien cambia.
  # La camioneta de reparto es de rodada sencilla: paga como automóvil.
  @tipos [
    %{clave: "moto", nombre: "Moto", clase: "motocicleta", comb: "regular", cap: 10, rend: 30.0},
    %{clave: "auto", nombre: "Auto", clase: "automovil", comb: "regular", cap: 30, rend: 13.0},
    %{
      clave: "van",
      nombre: "Camioneta",
      clase: "automovil",
      comb: "regular",
      cap: 100,
      rend: 8.0
    },
    %{
      clave: "camion2",
      nombre: "Camión de 2 ejes",
      clase: "camion_2_ejes",
      comb: "diesel",
      cap: 400,
      rend: 5.0
    },
    %{
      clave: "camion3",
      nombre: "Camión de 3 ejes",
      clase: "camion_3_ejes",
      comb: "diesel",
      cap: 800,
      rend: 3.5
    }
  ]
  @claves_tipo Enum.map(@tipos, & &1.clave)
  @jornadas [{"Sin límite", ""}] ++ for(h <- 4..12, do: {"#{h} horas", "#{h}"})
  @combustibles %{"regular" => "gasolina regular", "premium" => "premium", "diesel" => "diésel"}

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

  defp hoja_paradas(assigns) do
    ~H"""
    <p class="pista">
      <span class="largo">
        Clic en el plano para poner una parada; arrástrala para moverla o tócala para su horario y quién puede llegar.
      </span>
      <span class="corto">Toca el plano para poner una parada.</span>
    </p>

    <details class="flota" open={@flota_abierta}>
      <summary phx-click="plegar_flota">
        Flota: {total_vehiculos(@flota)} {if total_vehiculos(@flota) == 1,
          do: "vehículo",
          else: "vehículos"}{if @opciones.jornada_h, do: " · jornada de #{@opciones.jornada_h} h"}
      </summary>

      <div :for={g <- @flota} class="grupo-flota" data-grupo={g.id}>
        <.form
          for={to_form(%{"tipo" => g.tipo, "rend" => g.rend, "dep" => g.dep}, as: "g")}
          id={"grupo-#{g.id}"}
          phx-change="grupo"
        >
          <input type="hidden" name="g[id]" value={g.id} />
          <.input
            type="select"
            name="g[tipo]"
            id={"grupo-#{g.id}-tipo"}
            label="Tipo"
            value={g.tipo}
            options={opciones_tipo()}
          />
          <.input
            type="number"
            name="g[rend]"
            id={"grupo-#{g.id}-rend"}
            label="km por litro"
            value={g.rend}
            min="0.5"
            max="100"
            step="0.5"
          />
          <.input
            :if={length(depositos(@paradas)) > 1}
            type="select"
            name="g[dep]"
            id={"grupo-#{g.id}-dep"}
            label="Sale de"
            value={g.dep}
            options={Enum.map(depositos(@paradas), &{"D#{&1.dep}", &1.dep})}
          />
        </.form>

        <p class="frase">
          <.paso valor={g.n} evento="grupo_paso" campo={"n:#{g.id}"} etiqueta="cuántos" minimo={1} />
          de
          <.paso
            valor={g.cap}
            evento="grupo_paso"
            campo={"cap:#{g.id}"}
            etiqueta="capacidad de cada uno"
            minimo={1}
          /> de capacidad
          <button
            :if={length(@flota) > 1}
            type="button"
            class="quitar"
            phx-click="quitar_grupo"
            phx-value-id={g.id}
            aria-label={"Quitar #{nombre_tipo(g.tipo)}"}
          >
            ×
          </button>
        </p>
      </div>

      <button
        :if={total_vehiculos(@flota) < @max_vehiculos}
        type="button"
        class="chico"
        phx-click="agregar_grupo"
      >
        Agregar otro tipo de vehículo
      </button>

      <.form
        for={to_form(opciones_form(@opciones), as: "op")}
        id="opciones"
        class="opciones"
        phx-change="opciones"
      >
        <.input
          type="select"
          name="op[jornada_h]"
          id="op-jornada"
          label="Jornada"
          value={@opciones.jornada_h || ""}
          options={@jornadas}
        />
        <.input
          type="number"
          name="op[servicio]"
          id="op-servicio"
          label="Minutos en cada parada"
          value={@opciones.servicio}
          min="0"
          max="120"
        />
        <.input
          type="checkbox"
          name="op[sin_cuotas]"
          id="op-sin-cuotas"
          label="Evitar autopistas de cuota"
          checked={@opciones.sin_cuotas}
        />
      </.form>
    </details>

    <p class={["balance", demanda_total(@paradas) > capacidad_total(@flota) && "no-cabe"]}>
      Demanda <span class="num">{demanda_total(@paradas)}</span>
      de <span class="num">{capacidad_total(@flota)}</span>
      de capacidad{if demanda_total(@paradas) > capacidad_total(@flota),
        do: ": no cabe, agrega vehículos o capacidad"}
    </p>

    <ol id="paradas" class="lista" aria-label="Paradas">
      <li :if={@paradas == []} class="vacia">
        Sin paradas. La primera que pongas será el depósito.
      </li>
      <.fila :for={p <- depositos(@paradas)} parada={p} />
      <%= if @calculo do %>
        <li
          :for={{ruta, k} <- Enum.with_index(@calculo.rutas)}
          class="grupo"
          style={tinta(k)}
          data-ruta={ruta.letra}
        >
          <% ps = paradas_de(ruta, @paradas) %>
          <div class="grupo-cab">
            <span class="tinta"></span> <b>Vehículo {ruta.letra} · {nombre_tipo(ruta.tipo)}</b>
            <span class="num">{cifra(ruta.km, 1)} km</span>
            <span class="num detalle">
              {duracion(ruta.minutos)} · carga {ruta.carga} de {ruta.cap} · {length(ps)} paradas
            </span>
            <span :if={costos(ruta) != []} class="costos">{Enum.join(costos(ruta), " · ")}</span>
            <span :if={ruta.libre} class="libre">{libre(ruta)}</span>
          </div>

          <ol>
            <.fila :for={p <- ps} parada={p} ruta={k} />
          </ol>
        </li>

        <li :if={@calculo.omitidas != []} class="grupo sin-ruta omitidas">
          <div class="grupo-cab">
            <span class="tinta"></span><b>No entraron</b><span></span>
            <span>Cada una con su motivo.</span>
          </div>

          <ol>
            <.fila
              :for={{p, motivo} <- omitidas(@calculo, @paradas)}
              parada={p}
              motivo={motivo}
            />
          </ol>
        </li>

        <li :if={sin_ruta(@paradas, @calculo) != []} class="grupo sin-ruta">
          <div class="grupo-cab">
            <span class="tinta"></span><b>Sin ruta todavía</b><span></span>
            <span>Se reparten al recalcular.</span>
          </div>

          <ol>
            <.fila :for={p <- sin_ruta(@paradas, @calculo)} parada={p} />
          </ol>
        </li>
      <% else %>
        <.fila :for={p <- entregas(@paradas)} parada={p} />
      <% end %>
    </ol>

    <div class="pie">
      <p :if={@error} class="aviso">{@error}</p>

      <div :if={@calculo && !@error} class="resumen">
        <span class={["sello", @calculo.metodo != "carretera_real" && "aprox"]}>
          {if @calculo.metodo == "carretera_real",
            do: "Carretera real · OSRM",
            else: "Línea recta aproximada"}
        </span>
        <span><span class="total">{cifra(@calculo.total, 1)}</span> km</span>
      </div>
      <.totales :if={@calculo && !@error} totales={@calculo.totales} />
      <p :if={@calculo && !@vigente && !@error} class="aviso">
        Cambiaste paradas o flota: las rutas ya no corresponden. Recalcula.
      </p>

      <div class="botones">
        <button
          type="button"
          class="boton primario"
          phx-click="calcular"
          disabled={num_paradas(@paradas) < 1 or @calculando or (@calculo && @vigente)}
        >
          {cond do
            @calculando -> "Calculando..."
            @calculo -> "Recalcular rutas"
            true -> "Calcular rutas"
          end}
        </button>

        <button type="button" class="boton" phx-click="limpiar" disabled={@paradas == []}>
          Limpiar
        </button>
      </div>
    </div>
    """
  end

  attr :parada, :map, required: true
  attr :ruta, :integer, default: nil
  attr :motivo, :string, default: nil

  defp fila(assigns) do
    ~H"""
    <li class="fila" data-fila={@parada.id}>
      <span
        class={[
          "pin",
          @parada.dep && "deposito",
          !@parada.dep && is_nil(@ruta) && "pendiente"
        ]}
        style={!@parada.dep && @ruta && tinta(@ruta)}
      >
        {etiqueta(@parada)}
      </span>

      <span class="nombre">
        {nombre(@parada)} <small :if={@motivo} class="motivo">{@motivo}</small>
        <small :if={!@motivo && condiciones(@parada) != ""} class="condiciones">
          {condiciones(@parada)}
        </small>
        <small>{cifra(@parada.lat, 4)}, {cifra(@parada.lon, 4)}</small>
      </span>
      <span :if={@parada.dep}></span>
      <.paso
        :if={!@parada.dep}
        valor={@parada.demanda}
        evento="demanda"
        campo={@parada.id}
        etiqueta={"demanda de #{nombre(@parada)}"}
        minimo={0}
      />
      <button
        type="button"
        class="quitar"
        phx-click="quitar"
        phx-value-id={@parada.id}
        aria-label={"Quitar #{nombre(@parada)}"}
      >
        ×
      </button>
    </li>
    """
  end

  attr :totales, :map, required: true

  defp totales(assigns) do
    ~H"""
    <dl class="costos-total">
      <div :if={@totales["combustible"]["costo"] > 0}>
        <dt>Combustible</dt>

        <dd>
          {rango_pesos(@totales["combustible"]["costo_min"], @totales["combustible"]["costo_max"])}
          <small :if={@totales["combustible"]["rutas_sin_costo"] > 0}>
            sin contar {@totales["combustible"]["rutas_sin_costo"]} sin rendimiento o sin precio del litro
          </small>
        </dd>
      </div>

      <div :if={@totales["casetas"]}>
        <dt>Casetas</dt>

        <dd>
          {casetas_texto(@totales["casetas"])}
        </dd>
      </div>

      <div :if={@totales["km_cuota"]}>
        <dt>En cuota</dt>

        <dd>{cifra(@totales["km_cuota"], 1)} km</dd>
      </div>
    </dl>
    """
  end

  attr :valor, :integer, required: true
  attr :evento, :string, required: true
  attr :campo, :any, required: true
  attr :etiqueta, :string, required: true
  attr :minimo, :integer, required: true

  # Contador de − y +: demanda de una parada, vehículos o capacidad.
  defp paso(assigns) do
    ~H"""
    <span class="paso">
      <button
        type="button"
        phx-click={@evento}
        phx-value-campo={@campo}
        phx-value-d="-1"
        aria-label={"Menos: #{@etiqueta}"}
        disabled={@valor <= @minimo}
      >
        −
      </button>
      <output class="num" aria-label={@etiqueta}>{@valor}</output>
      <button
        type="button"
        phx-click={@evento}
        phx-value-campo={@campo}
        phx-value-d="1"
        aria-label={"Más: #{@etiqueta}"}
      >
        +
      </button>
    </span>
    """
  end

  # ------------------------------------------------------------------ zona

  defp hoja_zona(assigns) do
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
    %{paradas: paradas, flota: flota, opciones: opciones} = socket.assigns

    if num_paradas(paradas) < 1 do
      {:noreply,
       put_flash(socket, :error, "Agrega al menos 2 paradas (la primera es el depósito).")}
    else
      {foto, vehiculos, solicitud} = solicitud(paradas, flota, opciones)

      {:noreply,
       socket
       |> assign(calculando: true, error: nil)
       |> start_async(:vrp, fn ->
         {{paradas, flota, opciones}, foto, vehiculos, MapoCore.vrp_calcular(solicitud)}
       end)}
    end
  end

  # Zona de reparto: el formulario se guarda tal cual y se valida al simular.
  def handle_event("zcambio", %{"zona" => params}, socket) do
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

  def handle_event("simular", _params, %{assigns: %{zcalculando: true}} = socket),
    do: {:noreply, socket}

  def handle_event("simular", %{"zona" => params}, socket) do
    socket = assign(socket, zform: zona_form(params))

    case zona_solicitud(params, socket.assigns) do
      {:ok, solicitud} ->
        {:noreply,
         socket
         |> assign(zcalculando: true, zerror: nil)
         |> start_async(:zona, fn -> {solicitud, MapoCore.vrp_zona(solicitud)} end)}

      {:error, mensaje} ->
        {:noreply, assign(socket, zerror: mensaje)}
    end
  end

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
    mensaje = if is_map(cuerpo), do: cuerpo["detail"]

    {:noreply,
     assign(socket,
       calculando: false,
       error:
         if(is_binary(mensaje),
           do: mensaje,
           else: "No se encontró un reparto con esas restricciones."
         )
     )}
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

  defp tipo(clave), do: Enum.find(@tipos, &(&1.clave == clave))
  defp nombre_tipo(clave), do: tipo(clave).nombre
  defp opciones_tipo, do: Enum.map(@tipos, &{&1.nombre, &1.clave})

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

  defp depositos(paradas), do: paradas |> Enum.filter(& &1.dep) |> Enum.sort_by(& &1.dep)
  defp entregas(paradas), do: Enum.reject(paradas, & &1.dep)
  defp num_paradas(paradas), do: length(entregas(paradas))
  defp total_vehiculos(flota), do: flota |> Enum.map(& &1.n) |> Enum.sum()
  defp capacidad_total(flota), do: flota |> Enum.map(&(&1.n * &1.cap)) |> Enum.sum()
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

  defp opciones_form(o),
    do: %{"jornada_h" => o.jornada_h, "servicio" => o.servicio, "sin_cuotas" => o.sin_cuotas}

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

  defp ruta_de(_id, nil), do: nil

  defp ruta_de(id, calculo) do
    Enum.find_index(calculo.rutas, fn r -> id in Enum.slice(r.ids, 1..-2//1) end)
  end

  defp omitida?(_id, nil), do: false
  defp omitida?(id, calculo), do: Enum.any?(calculo.omitidas, fn {o, _} -> o == id end)

  defp paradas_de(ruta, paradas) do
    ruta.ids
    |> Enum.slice(1..-2//1)
    |> Enum.map(fn id -> Enum.find(paradas, &(&1.id == id)) end)
    |> Enum.reject(&is_nil/1)
  end

  defp omitidas(calculo, paradas) do
    for {id, motivo} <- calculo.omitidas,
        p = Enum.find(paradas, &(&1.id == id)),
        do: {p, motivo}
  end

  defp sin_ruta(paradas, calculo) do
    paradas
    |> entregas()
    |> Enum.filter(&(is_nil(ruta_de(&1.id, calculo)) and not omitida?(&1.id, calculo)))
  end

  # La demanda del depósito no cuenta: ahí se carga, no se entrega.
  defp demanda_total(paradas), do: paradas |> entregas() |> Enum.map(& &1.demanda) |> Enum.sum()

  defp etiqueta(%{dep: nil, id: id}), do: id
  defp etiqueta(%{dep: dep}), do: "D#{dep}"
  defp nombre(%{dep: nil, id: id}), do: "Parada #{id}"
  defp nombre(%{dep: dep}), do: "Depósito #{dep}"

  defp condiciones(p) do
    [
      p.ventana && "de #{hora(p.ventana.ini)} a #{hora(p.ventana.fin)}",
      p.tipos &&
        "solo #{p.tipos |> Enum.map(&String.downcase(nombre_tipo(&1))) |> Enum.join(" o ")}"
    ]
    |> Enum.reject(&(&1 in [nil, false]))
    |> Enum.join(" · ")
  end

  defp tinta(k), do: "--v: var(#{Enum.at(@tintas, rem(k, length(@tintas)))})"

  # ------------------------------------------------------------------ costos en texto

  defp costos(ruta) do
    [
      ruta.combustible && ruta.combustible["costo"] &&
        "#{combustible_nombre(ruta.combustible["producto"])} #{pesos(ruta.combustible["costo"])}",
      ruta.casetas && ruta.casetas["casetas"] != [] && casetas_ruta(ruta.casetas),
      ruta.km_cuota && ruta.km_cuota > 0 && "#{cifra(ruta.km_cuota, 1)} km de cuota"
    ]
    |> Enum.reject(&(&1 in [nil, false]))
  end

  # "casetas $89 a $120 · ..." o, si ninguna tiene tarifa, "6 casetas sin tarifa abierta".
  defp casetas_ruta(c) do
    texto = casetas_texto(c)
    if String.starts_with?(texto, "$"), do: "casetas " <> texto, else: texto
  end

  defp combustible_nombre(producto), do: @combustibles[producto] |> mayuscula()

  defp libre(%{libre: l, km: km}) do
    dkm = l["km"] - km
    dmin = l["minutos_manejo"] - l["minutos_manejo_cuota"]

    "Sin cuotas: #{cifra(l["km"], 1)} km (#{signo(dkm)}#{cifra(abs(dkm), 1)}), " <>
      "#{signo(dmin)}#{duracion(abs(dmin))} de manejo"
  end

  defp signo(d) when d < 0, do: "−"
  defp signo(_), do: "+"

  # "$89" si se sabe todo; "$89 a $120" con casetas de rango o dudosas; y cuántas
  # no tienen tarifa abierta.
  defp casetas_texto(c) do
    cruzadas = c["cruzadas"] || Enum.count(c["casetas"] || [], & &1["cruza"])
    # Sin ninguna tarifa conocida, "$0" diría que no se paga nada.
    sin_precio = c["max"] == 0 and c["sin_tarifa"] > 0

    [
      !sin_precio && rango_pesos(c["min"], c["max"]),
      c["sin_tarifa"] > 0 && sin_precio &&
        "#{plural(c["sin_tarifa"], "caseta", "casetas")} sin tarifa abierta",
      c["sin_tarifa"] > 0 && !sin_precio &&
        "#{plural(c["sin_tarifa"], "caseta", "casetas")} de #{cruzadas} sin tarifa abierta",
      c["cerca"] > 0 && "#{c["cerca"]} cerca de la ruta, quizá de una rampa"
    ]
    |> Enum.reject(&(&1 in [nil, false]))
    |> Enum.join(" · ")
  end

  defp rango_pesos(a, b) when a == b, do: pesos(a)
  defp rango_pesos(a, b), do: "#{pesos(a)} a #{pesos(b)}"

  defp pesos(nil), do: "sin dato"
  defp pesos(v), do: "$" <> cifra(round(v))

  defp duracion(min) when is_number(min) do
    m = round(min)

    if m < 60,
      do: "#{m} min",
      else: "#{div(m, 60)} h #{String.pad_leading("#{rem(m, 60)}", 2, "0")} min"
  end

  defp duracion(_), do: "sin dato"

  defp hora(min),
    do:
      "#{String.pad_leading("#{div(min, 60)}", 2, "0")}:#{String.pad_leading("#{rem(min, 60)}", 2, "0")}"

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

  defp zona_params_iniciales do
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

  defp zona_form(params), do: to_form(params, as: "zona")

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
  defp pintar_zona(socket) do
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

  defp precio_texto(%{"rutas" => [r | _]}) do
    case r["combustible"] do
      %{"precio" => p, "lugar" => lugar, "fecha" => fecha} when is_number(p) ->
        "#{combustible_nombre(r["combustible"]["producto"])} a #{pesos_centavos(p)} el litro, mediana de #{lugar} (CRE, #{fecha})"

      _ ->
        nil
    end
  end

  defp precio_texto(_), do: nil

  defp pesos_centavos(v), do: "$" <> cifra(v, 2)

  defp metodo_zona(r, solicitud) do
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

  defp plural(1, uno, _), do: "1 #{uno}"
  defp plural(n, _, varios), do: "#{n} #{varios}"

  defp mayuscula(nil), do: nil

  defp mayuscula(texto) do
    {primera, resto} = String.split_at(texto, 1)
    String.upcase(primera) <> resto
  end

  # ------------------------------------------------------------------ números

  defp entero(v) when is_integer(v), do: v

  defp entero(v) do
    case Integer.parse(to_string(v)) do
      {n, _} -> n
      :error -> 0
    end
  end

  defp entero_o(v, _defecto) when is_integer(v), do: v

  defp entero_o(v, defecto) do
    case Integer.parse(to_string(v || "")) do
      {n, ""} -> n
      _ -> defecto
    end
  end

  defp decimal(v, defecto) do
    case Float.parse(to_string(v || "")) do
      {f, _} when f >= 0.5 and f <= 100 -> Float.round(f, 1)
      _ -> defecto
    end
  end
end
