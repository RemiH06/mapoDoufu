defmodule MapoWeb.MapaLive.Mesa do
  @moduledoc """
  La pila de acetatos de /mapa: qué capas hay, en qué orden van y cuáles están
  puestas. Los acetatos la consultan y le avisan al hook cuando cambia.
  También el aviso común cuando la consulta de un acetato por zona falla.
  """

  import Phoenix.LiveView, only: [push_event: 3, put_flash: 3]

  # Cada capa es un acetato sobre el plano (docs/arquitectura/decisiones.md,
  # "Concepto visual"). El orden de la lista es el orden de la pila: la
  # primera queda encima; se cambia arrastrando las pestañas o con los botones
  # de la cinta. Desde la 29d la mesa es neutra (blanco o negro según el
  # tema): el color es solo de los datos, cada acetato con su tinta.
  #
  # "Tus marcas" no está en esta lista: no es un acetato impreso sino lo que
  # el equipo anota a mano, así que va siempre encima y no se reordena. Sus
  # marcas son las de una sesión del equipo (`?sesion=ID`),
  # las mismas que se ven en /sesiones/:id y en vivo con ella.
  #
  # "propios" junta hasta tres capas del equipo en un solo acetato, cada una
  # con una tinta que ningún otro acetato de esta pantalla ocupa: esos colores
  # son prestados y no dicen nada de los datos.
  @capas %{
    "propios" => %{nombre: "Tus datos", fuente: "Tu equipo", enfoque: "consumo"},
    # Metas guiadas (29m, docs/producto/metas.md): criterios por separado sobre
    # los mismos lugares que Servicios; su tinta no la usa ningún otro acetato.
    "meta" => %{nombre: "Meta", fuente: "Varias fuentes", enfoque: "seguridad"},
    "coropleta" => %{
      nombre: "Censo por AGEB",
      fuente: "INEGI · Censo 2020",
      enfoque: "demografia"
    },
    # Un grado por AGEB, de una institución a la vez: nunca se juntan.
    "grados" => %{
      nombre: "Rezago y marginación",
      fuente: "CONEVAL · CONAPO",
      enfoque: "demografia"
    },
    # Un indicador a la vez, por manzana o AGEB (docs/producto/caminabilidad.md).
    "calle" => %{nombre: "Calle a pie", fuente: "INEGI · OSM · DENUE", enfoque: "movilidad"},
    "vivienda" => %{
      nombre: "Vivienda",
      fuente: "SHF · SNIIV · INEGI",
      enfoque: "urbanismo"
    },
    # Las de /buscador, para seguir aquí con los demás acetatos (MapaLive.Zonas).
    "zonas" => %{nombre: "Zonas candidatas", fuente: "INEGI · OSM", enfoque: "comercio"},
    "voronoi" => %{nombre: "Área por negocio", fuente: "INEGI · DENUE", enfoque: "comercio"},
    "isocrona" => %{nombre: "Alcance en auto", fuente: "OSRM", enfoque: "movilidad"},
    "transporte" => %{nombre: "Transporte público", fuente: "GTFS · OSM", enfoque: "movilidad"},
    "riesgos" => %{
      nombre: "Riesgos",
      fuente: "Conagua · SEMARNAT · NASA · SMN",
      enfoque: "laboral"
    },
    "servicios" => %{
      nombre: "Servicios",
      fuente: "CLUES · DENUE · GTFS · OSM",
      enfoque: "movilidad"
    },
    "coloreado" => %{
      nombre: "Municipios",
      fuente: "INEGI · Marco Geoestadístico",
      enfoque: "urbanismo"
    }
  }

  def capas, do: @capas

  # Con la cinta de "Tus marcas" abierta y una sesión elegida, el clic en el
  # plano pone marca (le gana a la isócrona).
  def modo_marcas(socket) do
    activo = socket.assigns.elegida == "marcas" and socket.assigns.sesion != nil
    push_event(socket, "modo_marcas", %{activo: activo})
  end

  # Le dice al hook el orden de la pila.
  def actualizar_mesa(socket),
    do: push_event(socket, "orden_capas", %{orden: socket.assigns.orden})

  def activa?(assigns, "propios"), do: assigns.abiertas != []
  def activa?(assigns, "coropleta"), do: assigns.coropleta_activa?
  def activa?(assigns, "voronoi"), do: assigns.voronoi_activa?
  def activa?(assigns, "zonas"), do: assigns.candidatas != nil
  def activa?(assigns, "coloreado"), do: assigns.coloreado_activa?
  def activa?(assigns, "vivienda"), do: assigns.vivienda_activa?
  def activa?(assigns, "isocrona"), do: assigns.isocronas != [] or assigns.isocrona_poniendo?
  def activa?(assigns, "transporte"), do: assigns.transporte_activa?
  def activa?(assigns, "riesgos"), do: assigns.riesgos_meta != nil
  def activa?(assigns, "servicios"), do: assigns.servicios_meta != nil
  def activa?(assigns, "grados"), do: assigns.grados_fuente != nil
  def activa?(assigns, "calle"), do: assigns.calle_indicador != nil or assigns.calle_3d
  def activa?(assigns, "meta"), do: assigns.meta_resultado != nil

  def activas(assigns), do: Enum.filter(assigns.orden, &activa?(assigns, &1))

  @doc "Cuántos acetatos hay puestos, en palabras."
  def acetatos(assigns) do
    case length(activas(assigns)) do
      0 -> "sin acetatos"
      1 -> "1 acetato"
      n -> "#{n} acetatos"
    end
  end

  # Lo que dice el acetato `que` cuando mapo_core no pudo con la zona.
  def error_de_zona(socket, que, {:error, {:status, 422, %{"detail" => d}}}) when is_binary(d),
    do: put_flash(socket, :error, que <> ": " <> d <> ".")

  def error_de_zona(socket, _que, {:error, {:status, 404, _}}),
    do: put_flash(socket, :error, "Esa zona no toca nada cargado en Mapo.")

  def error_de_zona(socket, _que, _error),
    do: put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
end
