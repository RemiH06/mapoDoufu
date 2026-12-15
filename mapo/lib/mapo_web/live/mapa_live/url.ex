defmodule MapoWeb.MapaLive.Url do
  @moduledoc """
  El enlace permanente de /mapa (docs/producto/citar.md): qué parámetros
  salen de lo que está puesto, en qué orden, y cómo se escribe la URL sin
  agregar historial. Lo que se lee de la URL para reconstruir la vista lo
  hace cada acetato.
  """

  use MapoWeb, :verified_routes

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_patch: 2]

  alias MapoWeb.Escala
  alias MapoWeb.MapaLive.Edificios3d
  alias MapoWeb.LecturaCenso
  alias MapoWeb.MapaLive.Mesa
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.TablaMeta
  alias MapoWeb.MapaLive.TablaRiesgos
  alias MapoWeb.MapaLive.TablaServicios
  alias MapoWeb.MapaLive.Zonas
  alias MapoWeb.Metas

  @capas Mesa.capas()

  @claves_url ~w(zona censo como b censo2 como2 modo2 esc viv anio seg vesc ficha negocios municipios transporte riesgos cerca alrededor tabla peligro fijas ocultos servicio modo umbral stabla grado calle edificios sol viento noche alcance ver meta meta_val meta_giro meta_punto meta_fuera cruce meta_orden meta_ocultas candidatas c_publicos c_indicador c_minimo c_lejos c_cerca c_orden c_ocultas sesion mapa)a

  def params_url(a) do
    vivienda = a.vivienda_activa? && a.vivienda_meta
    l = a.coropleta_activa? && a.coropleta_lectura
    tabla = TablaRiesgos.a_url(a.riesgos_tabla)
    stabla = TablaServicios.a_url(a.servicios_tabla)

    [
      zona: a.zona && a.zona["clave"],
      censo: l && l["indicador"],
      como: l && no_omision(l["como"], LecturaCenso.lecturas(l["indicador"])),
      b: l && l["b"],
      censo2: l && l["indicador2"],
      como2:
        l && l["indicador2"] &&
          no_omision(l["como2"], LecturaCenso.lecturas(l["indicador2"], false)),
      modo2: l && LecturaCenso.dos_tasas?(l) && l["modo2"] == "altura" && "altura",
      esc: l && Escala.a_url(a.coropleta_opciones),
      viv: vivienda && vivienda["indicador"]["clave"],
      anio: vivienda && vivienda["anio"],
      seg: vivienda && vivienda["segmento"],
      vesc: vivienda && Escala.a_url(a.vivienda_opciones),
      ficha: vivienda && a.vivienda_ficha && a.vivienda_ficha["cvegeo"],
      negocios: a.voronoi_activa? && (a.voronoi_form[:clase_actividad].value || ""),
      municipios: a.coloreado_activa? && "1",
      transporte: a.transporte_activa? && "1",
      riesgos: a.riesgos_meta && Enum.join(a.riesgos_form.params["peligros"], ","),
      cerca: a.riesgos_meta && a.riesgos_form.params["cerca_m"],
      alrededor: a.riesgos_meta && MapoWeb.Eventos.en_url(a.riesgos_form.params["alrededor_km"]),
      tabla: tabla[:tabla],
      peligro: tabla[:peligro],
      fijas: tabla[:fijas] || stabla[:fijas],
      ocultos: Municipios.a_url(a),
      servicio: a.servicios_meta && a.servicios_meta["servicio"],
      modo: a.servicios_meta && a.servicios_meta["modo"],
      umbral: a.servicios_meta && a.servicios_meta["umbral"],
      # La de omisión del censo no se escribe en la URL, pero aquí no es la de omisión.
      sesc:
        a.servicios_meta && a.servicios_opciones &&
          (Escala.a_url(a.servicios_opciones) || "tinta:cuantiles:5"),
      stabla: stabla[:stabla],
      grado: a.grados_fuente,
      calle: a.calle_indicador,
      edificios: a.calle_3d && "1",
      sol: Edificios3d.sol_url(a),
      viento: a.calle_3d && a.calle_viento && "1",
      noche: a.calle_3d && a.calle_noche && "1",
      alcance: alcance_url(a),
      ver: if(a.elegida in Map.keys(@capas) and a.elegida != "propios", do: a.elegida)
    ]
    |> Kernel.++(if a.meta_resultado, do: Metas.a_url(a.meta, a.meta_fuera), else: [])
    |> Kernel.++(TablaMeta.a_url(a))
    |> Kernel.++(Zonas.a_url(a))
    |> Enum.reject(fn {_k, v} -> v in [nil, false] end)
    |> Enum.map(fn {k, v} -> {k, to_string(v)} end)
  end

  # La lectura de omisión (la primera de su lista) no va en el enlace.
  defp no_omision(como, [{_, como} | _]), do: nil
  defp no_omision(como, _lecturas), do: como

  # Lo que trae la URL, en el orden de `params_url`: si lo reconstruido no es
  # igual (un valor fuera de catálogo), la URL se corrige.
  def leidos(params) do
    for k <- @claves_url, v = params[Atom.to_string(k)], is_binary(v), do: {k, v}
  end

  # Cada alcance como `lat,lon,minutos`, separados por `;`.
  defp alcance_url(%{isocronas: []}), do: nil

  defp alcance_url(%{isocronas: isocronas}) do
    Enum.map_join(isocronas, ";", fn %{lat: lat, lon: lon, minutos: min} ->
      "#{Float.round(lat / 1, 5)},#{Float.round(lon / 1, 5)},#{minutos_texto(min)}"
    end)
  end

  def ruta_mapa([]), do: ~p"/mapa"
  # `~p` ordenaría las claves; así el enlace sale en el orden de la vista.
  def ruta_mapa(params), do: ~p"/mapa" <> "?" <> MapoWeb.ZonaSelector.query(params)

  def sincronizar_url(socket) do
    a = socket.assigns

    params =
      params_url(a) ++
        for({k, %{id: id}} <- [sesion: a.sesion, mapa: a.mapa_abierto], do: {k, to_string(id)})

    if params == a.url_params do
      socket
    else
      # Lo que se citaba ya no es lo que se ve.
      socket
      |> assign(url_params: params, citando: nil)
      |> push_patch(to: ruta_mapa(params), replace: true)
    end
  end

  def minutos_texto(min) when min == trunc(min), do: Integer.to_string(trunc(min))
  def minutos_texto(min), do: Float.to_string(min)

  # Un campo vacío de un formulario o de la URL es lo mismo que no mandarlo.
  def vacio_para_nil(nil), do: nil
  def vacio_para_nil(""), do: nil
  def vacio_para_nil(valor), do: valor
end
