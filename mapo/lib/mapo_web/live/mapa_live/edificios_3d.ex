defmodule MapoWeb.MapaLive.Edificios3d do
  @moduledoc """
  Los edificios en 3D del acetato "Calle a pie" (`assets/js/edificios_3d.js`,
  `luz_3d.js` y `hora_3d.js`; docs/producto/caminabilidad.md, "Sombra y viento en
  3D"): el botón, la leyenda de alturas, la temporada (verano o invierno) y la hora
  (una barra de la salida a la puesta del sol), la sombra que proyectan con esa luz,
  la temperatura y el viento de ERA5 de la zona a esa hora. Si hay una sombra puesta en el acetato y la hora es una de las
  seis del indicador, cambiar la hora la cambia también. La noche, en `Noche3d`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.MapaLive.Calle
  alias MapoWeb.MapaLive.Noche3d

  # Las dos temporadas: el 21 de junio (verano) y el 21 de diciembre (invierno), los días de la
  # sombra por manzana.
  @temporadas [{"jun", "Verano", "junio"}, {"dic", "Invierno", "diciembre"}]
  @cortos ~w(jun dic)
  # Las clases de edificios_3d.js, con el error de la validación (docs/producto/caminabilidad.md).
  @alturas [
    {"Menos de 6 m", "#d8daeb", ", error de 0.9 m"},
    {"6 a 12 m", "#b2abd2", ", error de 1.4 m"},
    {"12 a 30 m", "#8073ac", ", error de 4.2 m (se quedan cortos)"},
    {"30 m o más", "#542788", ", error de 7.9 m"},
    {"Sin altura medida (planos)", "#bdbdbd", ""}
  ]
  # La hora de la luz, la sombra y el viento en 3D (assets/js/sol.js), como "dic_09" o
  # "jun_1535": en pasos de 5 minutos. La barra va de la salida a la puesta del sol en el
  # centro del plano (hora_3d.js la ajusta); aquí solo se acota de las 5 a las 21 h. La sombra
  # por manzana solo existe a las 9, 12 y 15 h: las marcas de la barra.
  @primero 5 * 60
  @ultimo 21 * 60
  @indicador for m <- ~w(jun dic), h <- ~w(09 12 15), do: "#{m}_#{h}"
  @sol_omision "dic_09"
  # Lo que luz_3d.js acelera las partículas.
  @acelerado 60

  attr :edificios, :boolean, required: true
  attr :sol, :string, required: true
  attr :clima, :map, default: nil
  attr :viento, :boolean, default: false
  attr :noche, :boolean, default: false
  attr :indicador, :string, default: nil

  def cinta_3d(assigns) do
    hora_sombra = hora_de(assigns.indicador)
    # Sin 3D, la barra es la de la sombra puesta: su temporada y su hora.
    {mes, minuto} =
      partir(if(assigns.edificios, do: assigns.sol, else: hora_sombra || assigns.sol))

    assigns =
      assign(assigns,
        alturas: @alturas,
        mes: mes,
        minuto: minuto,
        nombre_mes: nombre_mes(mes),
        ahora: assigns.clima && assigns.clima["horas"][clave_clima(mes, minuto, assigns.noche)],
        sombra_fija: sombra_fija(assigns.indicador, assigns.sol),
        sombra?: hora_sombra != nil,
        acelerado: @acelerado
      )

    ~H"""
    <.button type="button" phx-click="edificios_3d" class="boton" aria-pressed={"#{@edificios}"}>
      {if @edificios, do: "Quitar edificios en 3D", else: "Edificios en 3D"}
    </.button>
    <ul :if={@edificios} class="cinta-clases" aria-label="Altura de los edificios">
      <li :for={{nombre, color, error} <- @alturas}>
        <span class="muestra-grado" style={"--c: #{color}; --c-osc: #{color}"} aria-hidden="true"></span>
        {nombre}{error}
      </li>
    </ul>
    <p :if={@edificios} class="cinta-texto">
      Desde el zoom 14, en las metrópolis ya medidas (<.link navigate={
        ~p"/datos?#{[fuente: "sombra"]}"
      }>cuáles</.link>). Huellas de Overture con la altura de Google
      Open Buildings (2023); el error es el mediano contra OSM en Guadalajara.
    </p>
    <.hora_3d
      :if={@edificios or @sombra?}
      mes={@mes}
      minuto={@minuto}
      solo_marcas={!@edificios}
      noche={@edificios and @noche}
    />
    <Noche3d.leyenda :if={@edificios and @noche} />
    <p :if={@edificios} class="cinta-texto">
      <%!-- edificios_3d.js lo reescribe al arrastrar la barra o recorrer el día. --%>
      <strong id="calle_clima_ahora">{clima_ahora(@ahora)}</strong>
      <span :if={@clima}>
        Promedio de {@clima["anios"]} años de ERA5 de {@nombre_mes} a esa hora, por {nivel(
          @clima["nivel"]
        )} (celdas de unos 28 km).
      </span>
      <span :if={!@clima}>Sin clima de ERA5 en esa zona.</span>
    </p>
    <ul :if={@edificios and !@noche} class="cinta-clases" aria-label="Sombra en 3D">
      <li>
        <span
          class="muestra-grado"
          style="--c: rgb(29 27 46 / 0.42); --c-osc: rgb(74 90 156 / 0.6)"
          aria-hidden="true"
        ></span>
        Sombra de los edificios y los árboles, desde el zoom 15
      </li>
      <li>
        <span class="muestra-grado" style="--c: #4f8a3c; --c-osc: #4f8a3c" aria-hidden="true"></span>
        Copa de árboles de CHMv2, en columnas de su altura (pasos de 3 m). Donde esa fuente no
        vio, no salen árboles aunque los haya: en Campeche, tres de cada cuatro manzanas
      </li>
    </ul>
    <p :if={@edificios and !@noche} class="cinta-texto">
      Ilustrativa: el sol de esa hora tapado por los edificios de altura medida y las copas
      de los árboles (hasta 6,000 edificios y 8,000 manchas de copa, las más altas, a 1.5 km del
      centro), en suelo plano y sin los cerros; con el sol a menos de 6°
      sobre el horizonte, la del suelo se desvanece (toda la calle queda en sombra). La cifra que cuenta es el indicador de sombra, que existe el 21 de junio
      y de diciembre a las 9, 12 y 15 h (las marcas de la barra); si está puesto, va a la misma
      hora.
      <strong :if={@sombra_fija}>
        A esta hora no hay indicador: el acetato sigue en {@sombra_fija}.
      </strong>
    </p>
    <.button
      :if={@edificios}
      type="button"
      phx-click="viento_3d"
      class="boton"
      aria-pressed={"#{@viento}"}
    >
      {if @viento, do: "Quitar viento", else: "Viento"}
    </.button>
    <p :if={@viento} class="cinta-texto">
      <strong :if={!(@ahora && @ahora["ms"])}>Sin viento de ERA5 a esa hora.</strong>
      El viento promedia sus dos componentes: si cambia de rumbo de un día a otro se cancelan, y
      sale más bajo que el viento de cada día. Todas las partículas llevan el rumbo de la zona; van {@acelerado} veces más rápido (de lejos, más) y de cerca rodean los edificios sin física. El
      viento de cada calle no se conoce: la cifra que cuenta es la de cada AGEB, del Global Wind Atlas.
    </p>
    """
  end

  attr :mes, :string, required: true
  attr :minuto, :integer, required: true
  attr :solo_marcas, :boolean, default: false, doc: "sin 3D: solo las 9, 12 y 15 h de la sombra"
  attr :noche, :boolean, default: false

  # La temporada y la barra del día. La barra la maneja hora_3d.js (phx-update="ignore": su
  # mínimo y su máximo salen del sol en el centro del plano); el servidor le pasa la hora en
  # data-minuto.
  defp hora_3d(assigns) do
    assigns =
      assign(assigns,
        temporadas: @temporadas,
        reloj: reloj(assigns.minuto),
        primero: @primero,
        ultimo: @ultimo,
        marcas: [9 * 60, 12 * 60, 15 * 60]
      )

    ~H"""
    <.form
      for={%{"mes" => @mes, "minuto" => @minuto}}
      id="calle_sol_form"
      phx-change="sol_3d"
      phx-hook="Hora3d"
      data-mes={@mes}
      data-minuto={@minuto}
      data-marcas={@solo_marcas}
      data-noche={@noche}
      class="cinta-campos hora-3d"
    >
      <fieldset class="hora-3d-temporada">
        <legend class="etiqueta">Temporada</legend>
        <label :for={{valor, nombre, mes} <- @temporadas} class="hora-3d-opcion">
          <input type="radio" name="mes" value={valor} checked={@mes == valor} />
          <.temporada valor={valor} /> {nombre} <small>21 de {mes}</small>
        </label>
      </fieldset>
      <div id="calle_sol_barra" class="hora-3d-barra" phx-update="ignore">
        <label for="calle_sol_minuto">
          Hora: <output for="calle_sol_minuto" data-reloj>{@reloj}</output>
        </label>
        <input
          type="range"
          id="calle_sol_minuto"
          name="minuto"
          min={@primero}
          max={@ultimo}
          step="5"
          value={@minuto}
          list="calle_sol_marcas"
          phx-debounce="250"
          aria-valuetext={@reloj}
        />
        <datalist id="calle_sol_marcas">
          <option :for={m <- @marcas} value={m} label={reloj(m)}></option>
        </datalist>
        <p class="hora-3d-dia" data-dia></p>
      </div>
      <button
        :if={!@solo_marcas and !@noche}
        type="button"
        class="boton hora-3d-recorrer"
        data-recorrer
        aria-pressed="false"
      >
        Recorrer el día
      </button>
      <button
        :if={!@solo_marcas}
        type="button"
        class="boton hora-3d-recorrer"
        phx-click="noche_3d"
        aria-pressed={"#{@noche}"}
      >
        {if @noche, do: "Volver al día", else: "Noche"}
      </button>
    </.form>
    """
  end

  attr :valor, :string, required: true

  # Un sol para el verano y un copo de nieve para el invierno, del color del texto.
  defp temporada(%{valor: "jun"} = assigns) do
    ~H"""
    <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" class="hora-3d-icono">
      <circle cx="12" cy="12" r="4.5" fill="currentColor" />
      <path
        d="M12 1.5v3M12 19.5v3M1.5 12h3M19.5 12h3M4.6 4.6l2.1 2.1M17.3 17.3l2.1 2.1M4.6 19.4l2.1-2.1M17.3 6.7l2.1-2.1"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
      />
    </svg>
    """
  end

  defp temporada(assigns) do
    ~H"""
    <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" class="hora-3d-icono">
      <path
        d="M12 2v20M3.3 7l17.4 10M3.3 17L20.7 7M9 3.5l3 2.5 3-2.5M9 20.5l3-2.5 3 2.5M3.2 10.6l3.7-.6-1.3-3.6M20.8 13.4l-3.7.6 1.3 3.6M3.2 13.4l3.7.6-1.3 3.6M20.8 10.6l-3.7-.6 1.3-3.6"
        fill="none"
        stroke="currentColor"
        stroke-width="1.8"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
    </svg>
    """
  end

  defp nivel("municipio"), do: "municipio"
  defp nivel(_), do: "estado"

  # La misma frase que arma climaAhora de edificios_3d.js.
  defp clima_ahora(%{"t" => t} = ahora) do
    viento = if ahora["ms"], do: "; viento a 10 m #{ahora["rumbo"]}, #{cifra(ahora["ms"])} m/s"
    nubes = if ahora["nubes"], do: "; nubes en el #{ahora["nubes"]} % del cielo"
    "#{cifra(t)} °C a 2 m#{viento}#{nubes}."
  end

  defp clima_ahora(_ahora), do: nil

  defp cifra(x), do: :erlang.float_to_binary(x * 1.0, decimals: 1)

  defp nombre_mes(mes), do: @temporadas |> List.keyfind(mes, 0) |> elem(2)

  defp reloj(minuto), do: "#{div(minuto, 60)}:#{dos(rem(minuto, 60))} h"

  defp dos(n), do: String.pad_leading("#{n}", 2, "0")

  # "jul_1530" → {"jul", 930}, de una hora ya validada.
  defp partir(sol) do
    [mes, hm] = String.split(sol, "_")
    {h, m} = String.split_at(hm, 2)
    {mes, String.to_integer(h) * 60 + if(m == "", do: 0, else: String.to_integer(m))}
  end

  defp juntar(mes, minuto) do
    m = rem(minuto, 60)
    "#{mes}_#{dos(div(minuto, 60))}#{if m != 0, do: dos(m)}"
  end

  # El clima de ERA5 va por hora entera: la más cercana; de noche, la de Noche3d.
  defp clave_clima(mes, _minuto, true), do: Noche3d.clave_clima(mes)
  defp clave_clima(mes, minuto, _noche), do: "#{mes}_#{dos(div(minuto + 30, 60))}"

  @doc "La hora normalizada si es válida (junio o diciembre, de 5 a 21 h en pasos de 5 minutos); si no, nil."
  def sol_valido(sol) when is_binary(sol) do
    with [_, mes, h, m] <- Regex.run(~r/^([a-z]{3})_(\d{2})(\d{2}|)$/, sol, capture: :all),
         true <- mes in @cortos,
         minuto = String.to_integer(h) * 60 + if(m == "", do: 0, else: String.to_integer(m)),
         true <- minuto in @primero..@ultimo//5 do
      juntar(mes, minuto)
    else
      _ -> nil
    end
  end

  def sol_valido(_sol), do: nil

  defp sol_de(%{"sol" => sol}), do: sol_valido(sol)

  defp sol_de(%{"mes" => mes, "minuto" => minuto}) when mes in @cortos and is_binary(minuto) do
    case Integer.parse(minuto) do
      {m, ""} -> sol_valido(juntar(mes, m))
      _ -> nil
    end
  end

  defp sol_de(_params), do: nil

  # La sombra puesta que no está a esta hora: el nombre de su hora, para decirlo.
  defp sombra_fija("sombra_" <> _ = clave, sol) do
    hora = clave |> String.split("_") |> Enum.take(-2) |> Enum.join("_")

    if hora != sol and hora in @indicador do
      {mes, minuto} = partir(hora)
      "#{nombre_mes(mes)}, #{div(minuto, 60)} h"
    end
  end

  defp sombra_fija(_clave, _sol), do: nil

  def evento("edificios_3d", _params, socket),
    do: {:noreply, edificios(socket, !socket.assigns.calle_3d)}

  def evento("sol_3d", params, socket) do
    case sol_de(params) do
      nil ->
        {:noreply, socket}

      hora when hora == socket.assigns.calle_sol and socket.assigns.calle_3d ->
        {:noreply, socket}

      hora ->
        {:noreply,
         socket
         |> assign(calle_sol: hora)
         |> push_event("sol_3d", %{hora: hora})
         |> sombra_a_la_hora(hora)
         |> sincronizar_url()}
    end
  end

  def evento("viento_3d", _params, socket) do
    socket =
      cond do
        socket.assigns.calle_viento -> viento(socket, false)
        con_viento?(socket.assigns.calle_clima) -> viento(socket, true)
        true -> put_flash(socket, :error, "Mapo no tiene viento de ERA5 en esa zona.")
      end

    {:noreply, sincronizar_url(socket)}
  end

  defp viento(socket, activo),
    do: socket |> assign(calle_viento: activo) |> push_event("viento_3d", %{activo: activo})

  defp con_viento?(clima), do: clima != nil and Enum.any?(Map.values(clima["horas"]), & &1["ms"])

  # La sombra puesta en el acetato sigue la hora, con su "de qué", si es una de las seis.
  defp sombra_a_la_hora(%{assigns: %{calle_indicador: "sombra_" <> _ = clave}} = socket, hora)
       when hora in @indicador do
    nueva = clave |> String.split("_") |> Enum.drop(-2) |> Kernel.++([hora]) |> Enum.join("_")
    if nueva == clave, do: socket, else: Calle.poner_calle(socket, nueva, encuadrar: false)
  end

  # Entre marcas, cambiar de temporada cambia el mes de la sombra y deja su hora.
  defp sombra_a_la_hora(%{assigns: %{calle_indicador: "sombra_" <> _ = clave}} = socket, hora) do
    {mes, _} = partir(hora)
    actual = hora_de(clave)

    case actual && String.split(actual, "_") do
      [^mes, _] -> socket
      [_, h] -> sombra_a_la_hora(socket, "#{mes}_#{h}")
      _ -> socket
    end
  end

  defp sombra_a_la_hora(socket, _hora), do: socket

  # La hora de una sombra puesta ("sombra_total_jun_12" → "jun_12"); otra cosa, nil.
  defp hora_de("sombra_" <> _ = clave) do
    hora = clave |> String.split("_") |> Enum.take(-2) |> Enum.join("_")
    if hora in @indicador, do: hora
  end

  defp hora_de(_clave), do: nil

  @doc """
  La hora con que se pone una sombra desde el formulario: con el 3D, la de la barra si es una
  de las seis, o las 9 h de su temporada; sin 3D, la que trae el formulario.
  """
  def hora_para_sombra(%{calle_3d: true, calle_sol: sol}, _hora) when sol in @indicador, do: sol

  def hora_para_sombra(%{calle_3d: true, calle_sol: sol}, _hora),
    do: (sol |> partir() |> elem(0)) <> "_09"

  def hora_para_sombra(_assigns, hora), do: hora

  @doc """
  Pide el viento y la temperatura de ERA5 de la zona a cada hora de cada mes y los manda al
  plano. Sin dato, el viento se apaga y la leyenda lo dice.
  """
  def poner_clima(socket) do
    clima =
      with %{"clave" => clave} <- socket.assigns.zona,
           {:ok, clima} <- MapoCore.perfil_ambiente(clave, "clima_hora") do
        clima
      else
        _ -> nil
      end

    socket
    |> assign(calle_clima: clima)
    |> push_event("clima_3d", %{horas: clima && clima["horas"]})
    |> then(&if(&1.assigns.calle_viento and !con_viento?(clima), do: viento(&1, false), else: &1))
  end

  # Al prender, si hay una sombra puesta, la luz arranca en su hora. Al apagar, el viento se va.
  def edificios(socket, activa) do
    sol =
      if activa,
        do: hora_puesta(socket.assigns.calle_indicador, socket),
        else: socket.assigns.calle_sol

    socket
    |> assign(calle_3d: activa, calle_sol: sol)
    |> then(
      &if(activa,
        do: &1,
        else: assign(&1, calle_viento: false, calle_noche: false, calle_clima: nil)
      )
    )
    |> push_event("edificios_3d", %{activa: activa, encuadrar: true, hora: sol})
    |> then(&if(activa, do: poner_clima(&1), else: &1))
    |> actualizar_mesa()
    |> sincronizar_url()
  end

  defp hora_puesta("sombra_" <> _ = clave, socket) do
    hora = clave |> String.split("_") |> Enum.take(-2) |> Enum.join("_")
    if hora in @indicador, do: hora, else: socket.assigns.calle_sol
  end

  defp hora_puesta(_clave, socket), do: socket.assigns.calle_sol

  @doc "Lo del 3D al montar /mapa: apagado, a las 9 h de invierno."
  def inicial(socket),
    do:
      assign(socket,
        calle_3d: false,
        calle_sol: @sol_omision,
        calle_viento: false,
        calle_noche: false,
        calle_clima: nil
      )

  @doc "La hora del sol para el enlace: la de omisión no se escribe."
  def sol_url(%{calle_3d: true, calle_sol: hora}) when hora != @sol_omision, do: hora
  def sol_url(_assigns), do: nil

  def edificios_de_url(socket, %{"edificios" => "1"} = params) do
    sol = sol_valido(params["sol"]) || @sol_omision

    socket
    |> assign(
      calle_3d: true,
      calle_sol: sol,
      calle_viento: params["viento"] == "1",
      calle_noche: params["noche"] == "1"
    )
    |> push_event("edificios_3d", %{activa: true, hora: sol, noche: params["noche"] == "1"})
    |> poner_clima()
    |> then(
      &if(&1.assigns.calle_viento, do: push_event(&1, "viento_3d", %{activo: true}), else: &1)
    )
  end

  def edificios_de_url(socket, _params), do: socket
end
