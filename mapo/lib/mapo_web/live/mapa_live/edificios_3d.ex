defmodule MapoWeb.MapaLive.Edificios3d do
  @moduledoc """
  Los edificios en 3D del acetato "Calle a pie" (`assets/js/edificios_3d.js` y
  `luz_3d.js`, docs/producto/caminabilidad.md, "Sombra y viento en 3D"): el botón,
  la leyenda de alturas, la hora (una de las seis de la sombra por manzana), la
  sombra que proyectan con esa luz y el viento de ERA5 de la zona. Si hay una
  sombra puesta en el acetato, cambiar la hora la cambia también.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.MapaLive.Calle

  @meses %{"jun" => "Junio", "dic" => "Diciembre"}
  # Las clases de edificios_3d.js, con el error de la validación (docs/producto/caminabilidad.md).
  @alturas [
    {"Menos de 6 m", "#d8daeb", ", error de 0.9 m"},
    {"6 a 12 m", "#b2abd2", ", error de 1.4 m"},
    {"12 a 30 m", "#8073ac", ", error de 4.2 m (se quedan cortos)"},
    {"30 m o más", "#542788", ", error de 7.9 m"},
    {"Sin altura medida (planos)", "#bdbdbd", ""}
  ]
  # Las horas de la luz, la sombra y el viento en 3D (assets/js/sol.js): las seis de la sombra
  # por manzana.
  @horas_sol for m <- ~w(jun dic),
                 h <- ~w(09 12 15),
                 do: {"#{@meses[m]}, #{String.trim_leading(h, "0")} h", "#{m}_#{h}"}
  @sol_omision "dic_09"
  # Lo que luz_3d.js acelera las partículas.
  @acelerado 60

  attr :edificios, :boolean, required: true
  attr :sol, :string, required: true
  attr :viento, :map, default: nil

  def cinta_3d(assigns) do
    assigns =
      assign(assigns,
        alturas: @alturas,
        horas_sol: @horas_sol,
        ahora: assigns.viento && assigns.viento["horas"][assigns.sol],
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
      for={%{"sol" => @sol}}
      id="calle_sol_form"
      phx-change="sol_3d"
      class="cinta-campos"
    >
      <.input
        name="sol"
        value={@sol}
        type="select"
        label="Hora"
        options={@horas_sol}
        class="cinta-control"
      />
    </.form>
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
      más altos y a 1.5 km del centro), sin árboles y en suelo plano. La cifra que cuenta es el
      indicador de sombra; si está puesto, va a la misma hora.
    </p>
    <.button
      :if={@edificios}
      type="button"
      phx-click="viento_3d"
      class="boton"
      aria-pressed={"#{@viento != nil}"}
    >
      {if @viento, do: "Quitar viento", else: "Viento"}
    </.button>
    <p :if={@viento} class="cinta-texto">
      <strong :if={@ahora}>Viento a 10 m: {@ahora["rumbo"]}, {cifra_ms(@ahora["ms"])} m/s.</strong>
      <strong :if={!@ahora}>Sin viento de ERA5 a esa hora.</strong>
      Promedio de {@viento["anios"]} años de ERA5 por {nivel(@viento["nivel"])} (celdas de unos
      28 km) de las dos componentes del viento: si cambia de rumbo de un día a otro se cancelan,
      y sale más bajo que el viento de cada día. Las partículas van {@acelerado} veces más rápido
      y rodean los edificios sin física: el viento de cada calle no se conoce. La cifra que cuenta
      es el viento por AGEB del Global Wind Atlas.
    </p>
    """
  end

  defp nivel("municipio"), do: "municipio"
  defp nivel(_), do: "estado"

  defp cifra_ms(ms), do: :erlang.float_to_binary(ms * 1.0, decimals: 1)

  def evento("edificios_3d", _params, socket),
    do: {:noreply, edificios(socket, !socket.assigns.calle_3d)}

  def evento("sol_3d", %{"sol" => hora}, socket) do
    if hora_sol?(hora) do
      {:noreply,
       socket
       |> assign(calle_sol: hora)
       |> push_event("sol_3d", %{hora: hora})
       |> sombra_a_la_hora(hora)
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("viento_3d", _params, socket) do
    socket =
      if socket.assigns.calle_viento,
        do: quitar_viento(socket),
        else: poner_viento(socket)

    {:noreply, sincronizar_url(socket)}
  end

  # La sombra puesta en el acetato sigue la hora, con su "de qué".
  defp sombra_a_la_hora(%{assigns: %{calle_indicador: "sombra_" <> _ = clave}} = socket, hora) do
    nueva = clave |> String.split("_") |> Enum.drop(-2) |> Kernel.++([hora]) |> Enum.join("_")
    if nueva == clave, do: socket, else: Calle.poner_calle(socket, nueva)
  end

  defp sombra_a_la_hora(socket, _hora), do: socket

  @doc "Pide el viento de ERA5 de la zona en las seis horas y lo manda al plano."
  def poner_viento(socket) do
    case socket.assigns.zona && MapoCore.perfil_ambiente(socket.assigns.zona["clave"], "viento") do
      {:ok, viento} ->
        socket
        |> assign(calle_viento: viento)
        |> push_event("viento_3d", %{activo: true, horas: viento["horas"]})

      nil ->
        put_flash(socket, :error, "Elige una zona primero.")

      _sin_dato ->
        socket
        |> quitar_viento()
        |> put_flash(:error, "Mapo no tiene viento de ERA5 en esa zona.")
    end
  end

  defp quitar_viento(socket),
    do: socket |> assign(calle_viento: nil) |> push_event("viento_3d", %{activo: false})

  # Al prender, si hay una sombra puesta, la luz arranca en su hora. Al apagar, el viento se va.
  def edificios(socket, activa) do
    sol =
      if activa,
        do: hora_puesta(socket.assigns.calle_indicador, socket),
        else: socket.assigns.calle_sol

    socket
    |> assign(calle_3d: activa, calle_sol: sol)
    |> then(&if(activa, do: &1, else: assign(&1, calle_viento: nil)))
    |> push_event("edificios_3d", %{activa: activa, encuadrar: true, hora: sol})
    |> actualizar_mesa()
    |> sincronizar_url()
  end

  defp hora_puesta("sombra_" <> _ = clave, socket) do
    hora = clave |> String.split("_") |> Enum.take(-2) |> Enum.join("_")
    if hora_sol?(hora), do: hora, else: socket.assigns.calle_sol
  end

  defp hora_puesta(_clave, socket), do: socket.assigns.calle_sol

  defp hora_sol?(hora), do: List.keymember?(@horas_sol, hora, 1)

  @doc "La hora del sol para el enlace: la de omisión no se escribe."
  def sol_url(%{calle_3d: true, calle_sol: hora}) when hora != @sol_omision, do: hora
  def sol_url(_assigns), do: nil

  def edificios_de_url(socket, %{"edificios" => "1"} = params) do
    sol = if hora_sol?(params["sol"]), do: params["sol"], else: @sol_omision

    socket
    |> assign(calle_3d: true, calle_sol: sol)
    |> push_event("edificios_3d", %{activa: true, hora: sol})
    |> then(&if(params["viento"] == "1", do: poner_viento(&1), else: &1))
  end

  def edificios_de_url(socket, _params), do: socket
end
