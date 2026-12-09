defmodule MapoWeb.MapaLive.Edificios3d do
  @moduledoc """
  Los edificios en 3D del acetato "Calle a pie" (`assets/js/edificios_3d.js`,
  docs/producto/caminabilidad.md): el botón, la leyenda de alturas, la hora del
  sol (una de las seis de la sombra por manzana) y la sombra ilustrativa que se
  calcula en el navegador. No dependen de la zona.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  @meses %{"jun" => "Junio", "dic" => "Diciembre"}
  # Las clases de edificios_3d.js, con el error de la validación (docs/producto/caminabilidad.md).
  @alturas [
    {"Menos de 6 m", "#d8daeb", ", error de 0.9 m"},
    {"6 a 12 m", "#b2abd2", ", error de 1.4 m"},
    {"12 a 30 m", "#8073ac", ", error de 4.2 m (se quedan cortos)"},
    {"30 m o más", "#542788", ", error de 7.9 m"},
    {"Sin altura medida (planos)", "#bdbdbd", ""}
  ]
  # Las horas de la luz y la sombra en 3D (assets/js/sol.js): las seis de la sombra por manzana.
  @horas_sol for m <- ~w(jun dic),
                 h <- ~w(09 12 15),
                 do: {"#{@meses[m]}, #{String.trim_leading(h, "0")} h", "#{m}_#{h}"}
  @sol_omision "dic_09"

  attr :edificios, :boolean, required: true
  attr :sol, :string, required: true

  def cinta_3d(assigns) do
    assigns = assign(assigns, alturas: @alturas, horas_sol: @horas_sol)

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
        label="Sol del"
        options={@horas_sol}
        class="cinta-control"
      />
    </.form>
    <ul :if={@edificios} class="cinta-clases" aria-label="Sombra en 3D">
      <li>
        <span
          class="muestra-grado"
          style="--c: rgb(29 27 46 / 0.4); --c-osc: rgb(74 90 156 / 0.55)"
          aria-hidden="true"
        ></span>
        Sombra ilustrativa, desde el zoom 15
      </li>
    </ul>
    <p :if={@edificios} class="cinta-texto">
      Calculada en el navegador con los edificios de altura medida (hasta los 6,000 más altos
      a la vez): sin árboles y en suelo plano. La cifra que cuenta es el indicador de sombra.
    </p>
    """
  end

  def evento("edificios_3d", _params, socket),
    do: {:noreply, edificios(socket, !socket.assigns.calle_3d)}

  def evento("sol_3d", %{"sol" => hora}, socket) do
    if hora_sol?(hora) do
      {:noreply,
       socket
       |> assign(calle_sol: hora)
       |> push_event("sol_3d", %{hora: hora})
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  # Al prender, si hay una sombra puesta, la luz arranca en su hora.
  def edificios(socket, activa) do
    sol =
      if activa,
        do: hora_puesta(socket.assigns.calle_indicador, socket),
        else: socket.assigns.calle_sol

    socket
    |> assign(calle_3d: activa, calle_sol: sol)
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
  end

  def edificios_de_url(socket, _params), do: socket
end
