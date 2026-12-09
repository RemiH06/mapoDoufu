defmodule MapoWeb.MapaLive.Edificios3d do
  @moduledoc """
  Los edificios en 3D del acetato "Calle a pie" (`assets/js/edificios_3d.js`,
  `luz_3d.js` y `hora_3d.js`; docs/producto/caminabilidad.md, "Sombra y viento en
  3D"): el botón, la leyenda de alturas, el mes y la hora (una barra que recorre el
  día), la sombra que proyectan con esa luz, la temperatura y el viento de ERA5 de
  la zona a esa hora. Si hay una sombra puesta en el acetato y la hora es una de las
  seis del indicador, cambiar la hora la cambia también.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.MapaLive.Calle

  @meses ~w(Enero Febrero Marzo Abril Mayo Junio Julio Agosto Septiembre Octubre Noviembre Diciembre)
  @cortos ~w(ene feb mar abr may jun jul ago sep oct nov dic)
  # Las clases de edificios_3d.js, con el error de la validación (docs/producto/caminabilidad.md).
  @alturas [
    {"Menos de 6 m", "#d8daeb", ", error de 0.9 m"},
    {"6 a 12 m", "#b2abd2", ", error de 1.4 m"},
    {"12 a 30 m", "#8073ac", ", error de 4.2 m (se quedan cortos)"},
    {"30 m o más", "#542788", ", error de 7.9 m"},
    {"Sin altura medida (planos)", "#bdbdbd", ""}
  ]
  # La hora de la luz, la sombra y el viento en 3D (assets/js/sol.js): el día 21 de cada mes,
  # de las 5 a las 21 h en pasos de 15 minutos, como "dic_09" o "jul_1530". La sombra por
  # manzana solo existe en seis de ellas: las marcas de la barra.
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
  attr :indicador, :string, default: nil

  def cinta_3d(assigns) do
    {mes, minuto} = partir(assigns.sol)

    assigns =
      assign(assigns,
        alturas: @alturas,
        meses: Enum.zip(@meses, @cortos),
        mes: mes,
        minuto: minuto,
        nombre_mes: String.downcase(nombre_mes(mes)),
        reloj: reloj(minuto),
        primero: @primero,
        ultimo: @ultimo,
        marcas: if(mes in ~w(jun dic), do: [9 * 60, 12 * 60, 15 * 60], else: []),
        ahora: assigns.clima && assigns.clima["horas"][clave_clima(mes, minuto)],
        sombra_fija: sombra_fija(assigns.indicador, assigns.sol),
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
      Desde el zoom 14, en las trece metrópolis. Huellas de Overture con la altura de Google
      Open Buildings (2023); el error es el mediano contra OSM en Guadalajara.
    </p>
    <.form
      :if={@edificios}
      for={%{"mes" => @mes, "minuto" => @minuto}}
      id="calle_sol_form"
      phx-change="sol_3d"
      phx-hook="Hora3d"
      class="cinta-campos hora-3d"
    >
      <.input name="mes" value={@mes} type="select" label="Mes" options={@meses} class="cinta-control" />
      <div class="hora-3d-barra">
        <label for="calle_sol_minuto">
          Hora, el 21 de {@nombre_mes}: <output for="calle_sol_minuto" data-reloj>{@reloj}</output>
        </label>
        <input
          type="range"
          id="calle_sol_minuto"
          name="minuto"
          min={@primero}
          max={@ultimo}
          step="15"
          value={@minuto}
          list={@marcas != [] && "calle_sol_marcas"}
          phx-debounce="250"
          aria-valuetext={@reloj}
        />
        <datalist :if={@marcas != []} id="calle_sol_marcas">
          <option :for={m <- @marcas} value={m} label={reloj(m)}></option>
        </datalist>
      </div>
      <button type="button" class="boton hora-3d-recorrer" data-recorrer aria-pressed="false">
        Recorrer el día
      </button>
    </.form>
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
    <ul :if={@edificios} class="cinta-clases" aria-label="Sombra en 3D">
      <li>
        <span
          class="muestra-grado"
          style="--c: rgb(29 27 46 / 0.42); --c-osc: rgb(74 90 156 / 0.6)"
          aria-hidden="true"
        ></span>
        Sombra de los edificios, desde el zoom 15
      </li>
    </ul>
    <p :if={@edificios} class="cinta-texto">
      Ilustrativa: el sol de esa hora tapado por los edificios de altura medida (hasta los 6,000
      más altos y a 1.5 km del centro), sin árboles y en suelo plano; con el sol bajo el
      horizonte no hay. La cifra que cuenta es el indicador de sombra, que existe el 21 de junio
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
      sale más bajo que el viento de cada día. Las partículas van {@acelerado} veces más rápido
      y rodean los edificios sin física: el viento de cada calle no se conoce. La cifra que cuenta
      es el viento por AGEB del Global Wind Atlas.
    </p>
    """
  end

  defp nivel("municipio"), do: "municipio"
  defp nivel(_), do: "estado"

  # La misma frase que arma climaAhora de edificios_3d.js.
  defp clima_ahora(%{"t" => t} = ahora) do
    viento = if ahora["ms"], do: "; viento a 10 m #{ahora["rumbo"]}, #{cifra(ahora["ms"])} m/s"
    "#{cifra(t)} °C a 2 m#{viento}."
  end

  defp clima_ahora(_ahora), do: nil

  defp cifra(x), do: :erlang.float_to_binary(x * 1.0, decimals: 1)

  defp nombre_mes(mes), do: Enum.at(@meses, Enum.find_index(@cortos, &(&1 == mes)))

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

  # El clima de ERA5 va por hora entera: la más cercana.
  defp clave_clima(mes, minuto), do: "#{mes}_#{dos(div(minuto + 30, 60))}"

  @doc "La hora normalizada si es válida (mes corto, de 5 a 21 h en pasos de 15 minutos); si no, nil."
  def sol_valido(sol) when is_binary(sol) do
    with [_, mes, h, m] <- Regex.run(~r/^([a-z]{3})_(\d{2})(\d{2}|)$/, sol, capture: :all),
         true <- mes in @cortos,
         minuto = String.to_integer(h) * 60 + if(m == "", do: 0, else: String.to_integer(m)),
         true <- minuto in @primero..@ultimo//15 do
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
      "#{String.downcase(nombre_mes(mes))}, #{div(minuto, 60)} h"
    end
  end

  defp sombra_fija(_clave, _sol), do: nil

  def evento("edificios_3d", _params, socket),
    do: {:noreply, edificios(socket, !socket.assigns.calle_3d)}

  def evento("sol_3d", params, socket) do
    case sol_de(params) do
      nil ->
        {:noreply, socket}

      hora when hora == socket.assigns.calle_sol ->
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
    if nueva == clave, do: socket, else: Calle.poner_calle(socket, nueva)
  end

  defp sombra_a_la_hora(socket, _hora), do: socket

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
    |> then(&if(activa, do: &1, else: assign(&1, calle_viento: false, calle_clima: nil)))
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

  @doc "La hora del sol para el enlace: la de omisión no se escribe."
  def sol_url(%{calle_3d: true, calle_sol: hora}) when hora != @sol_omision, do: hora
  def sol_url(_assigns), do: nil

  def edificios_de_url(socket, %{"edificios" => "1"} = params) do
    sol = sol_valido(params["sol"]) || @sol_omision

    socket
    |> assign(calle_3d: true, calle_sol: sol, calle_viento: params["viento"] == "1")
    |> push_event("edificios_3d", %{activa: true, hora: sol})
    |> poner_clima()
    |> then(&if(&1.assigns.calle_viento, do: push_event(&1, "viento_3d", %{activo: true}), else: &1))
  end

  def edificios_de_url(socket, _params), do: socket
end
