defmodule MapoWeb.LogisticaLive.Hoja do
  @moduledoc """
  La hoja de paradas de /logistica: la flota por grupos, cada parada con su
  ventana y sus vehículos permitidos, y las rutas calculadas con su costo
  de combustible y casetas.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.LogisticaLive.Flota
  import MapoWeb.LogisticaLive.Formato
  import MapoWeb.LogisticaLive.Paradas

  # Una tinta por vehículo: los anillos del logo, empezando por movilidad.
  @tintas ~w(--f-movilidad --f-urbanismo --f-demografia --f-comercio --f-seguridad)

  def hoja_paradas(assigns) do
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
          phx-click={if @calculando, do: "cancelar", else: "calcular"}
          disabled={num_paradas(@paradas) < 1 or (!@calculando && @calculo && @vigente)}
        >
          {cond do
            @calculando -> "Calculando... Cancelar"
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

  def totales(assigns) do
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

  defp capacidad_total(flota), do: flota |> Enum.map(&(&1.n * &1.cap)) |> Enum.sum()

  defp opciones_form(o),
    do: %{"jornada_h" => o.jornada_h, "servicio" => o.servicio, "sin_cuotas" => o.sin_cuotas}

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

  defp condiciones(p) do
    [
      p.ventana && "de #{hora(p.ventana.ini)} a #{hora(p.ventana.fin)}",
      p.tipos &&
        "solo #{p.tipos |> Enum.map(&String.downcase(nombre_tipo(&1))) |> Enum.join(" o ")}"
    ]
    |> Enum.reject(&(&1 in [nil, false]))
    |> Enum.join(" · ")
  end

  def tinta(k), do: "--v: var(#{Enum.at(@tintas, rem(k, length(@tintas)))})"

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
end
