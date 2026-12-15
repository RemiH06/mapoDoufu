defmodule MapoWeb.MapaLive.Noche3d do
  @moduledoc """
  La noche en los edificios en 3D (docs/producto/caminabilidad.md, "Noche con el alumbrado"):
  sin sol ni sombra, el plano oscuro y cada frente de calle del Marco Geoestadístico 2020
  encendido si el censo 2020 vio alumbrado en su calle, de cualquier lado
  (`alumbrado.pmtiles`, de `scripts/caminabilidad/calles.py --paso lineas`;
  `assets/js/edificios_3d.js` lo pinta). El clima es el de las 22 h de la temporada.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Url

  # La hora del clima de la noche (edificios_3d.js usa la misma).
  @hora 22
  # Los frentes de calle de noche, como los pinta edificios_3d.js.
  @clases [
    {"Calle con alumbrado, de cualquier lado", "#ffd27a"},
    {"Calle sin alumbrado", "#6b7194"},
    {"Sin dato del censo (punteada)", "#3d4260"}
  ]

  @doc "La hora del clima de noche, como \"dic_22\"."
  def clave_clima(mes), do: "#{mes}_#{@hora}"

  def leyenda(assigns) do
    assigns = assign(assigns, clases: @clases, hora: @hora)

    ~H"""
    <ul class="cinta-clases" aria-label="Alumbrado de la calle">
      <li :for={{nombre, color} <- @clases}>
        <span class="muestra-grado" style={"--c: #{color}; --c-osc: #{color}"} aria-hidden="true"></span>
        {nombre}
      </li>
    </ul>
    <p class="cinta-texto">
      Desde el zoom 14, en las metrópolis ya medidas (<.link navigate={
        ~p"/datos?#{[fuente: "sombra"]}"
      }>cuáles</.link>). Cada frente de manzana del Marco Geoestadístico
      2020 se enciende si el censo de 2020 (Entorno Urbano) vio alumbrado público en su calle,
      de este lado o del de enfrente; no dice cuántos postes hay ni si funcionan. Temperatura y
      viento de las {@hora} h.
    </p>
    """
  end

  def evento("noche_3d", _params, socket) do
    activa = !socket.assigns.calle_noche

    {:noreply,
     socket
     |> assign(calle_noche: activa)
     |> push_event("noche_3d", %{activa: activa})
     |> sincronizar_url()}
  end
end
