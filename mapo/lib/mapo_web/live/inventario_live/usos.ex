defmodule MapoWeb.InventarioLive.Usos do
  @moduledoc """
  Dónde se usa cada fuente del catálogo de `/datos`: las vistas que la leen, con
  enlace que ya abre el lugar de la ficha (docs/producto/datos.md).

  Sale de qué módulos de mapo_core leen la tabla de cada fuente. Una fuente sin
  vista (la metrópoli o el código postal solo sirven para elegir zona) no lleva
  enlaces; una clave nueva del catálogo que no esté aquí, tampoco: al agregar una
  fuente a `mapo_core/inventario.py`, agregarla también aquí.
  """

  use Phoenix.VerifiedRoutes, endpoint: MapoWeb.Endpoint, router: MapoWeb.Router

  # {texto del enlace, vista, acetato de /mapa}
  @vistas %{
    perfil: {"Perfil", :perfil, nil},
    riesgos: {"Riesgos", :riesgos, nil},
    accesibilidad: {"Accesibilidad", :accesibilidad, nil},
    logistica: {"Logística", :logistica, nil},
    buscador: {"Buscador", :buscador, nil},
    censo: {"Mapa: censo por AGEB", :mapa, "coropleta"},
    grados: {"Mapa: rezago y marginación", :mapa, "grados"},
    calle: {"Mapa: calle a pie", :mapa, "calle"},
    vivienda: {"Mapa: vivienda", :mapa, "vivienda"},
    negocios: {"Mapa: área por negocio", :mapa, "voronoi"},
    zonas: {"Mapa: zonas candidatas", :mapa, "zonas"},
    transporte: {"Mapa: transporte público", :mapa, "transporte"},
    servicios: {"Mapa: servicios", :mapa, "servicios"},
    municipios: {"Mapa: municipios", :mapa, "coloreado"}
  }

  @usos %{
    "censo_ageb" => [:perfil, :censo, :zonas, :accesibilidad, :buscador],
    "censo_municipio" => [:perfil, :municipios, :buscador],
    "manzanas" => [:calle],
    "localidades" => [:perfil, :riesgos, :accesibilidad],
    "marginacion" => [:perfil, :grados],
    "rezago" => [:perfil, :grados],
    "metropolis" => [],
    "colonias" => [:perfil],
    "codigos_postales" => [],
    "denue" => [:perfil, :negocios, :zonas, :servicios, :calle, :buscador],
    "ce2024" => [:perfil],
    "imss" => [:perfil],
    "enoe" => [:buscador],
    "enigh" => [:perfil],
    "combustible" => [:logistica],
    "eic2025" => [:vivienda],
    "sniiv" => [:vivienda],
    "shf_municipio" => [:vivienda],
    "shf_estado" => [:vivienda],
    "envi" => [:vivienda],
    "precio" => [:vivienda, :perfil],
    "predial" => [:perfil],
    "efipem" => [:perfil],
    "cngmd" => [:perfil],
    "cngmd_gobierno" => [],
    "sesnsp" => [:perfil],
    "clues" => [:accesibilidad, :servicios],
    "defunciones" => [:riesgos],
    "morbilidad" => [:perfil],
    "sep" => [:accesibilidad],
    "accesibilidad" => [:accesibilidad, :servicios, :perfil],
    "gtfs" => [:transporte, :accesibilidad],
    "rutas" => [:transporte],
    "casetas" => [:logistica],
    "entorno" => [:calle],
    "caminabilidad" => [:calle, :perfil],
    "ambiente_manzana" => [:calle],
    "sombra" => [:calle],
    "sombra_total" => [:calle],
    "frentes" => [:calle],
    "viento" => [:calle],
    "era5" => [:perfil],
    "climas" => [:perfil],
    "extremos" => [:perfil],
    "sinaica" => [:perfil],
    "emisiones" => [:riesgos],
    "cloracion" => [:perfil],
    "repda" => [:riesgos],
    "renameca" => [:riesgos],
    "piezometria" => [:riesgos],
    "acuiferos" => [:riesgos],
    "siap" => [:riesgos],
    "uso_suelo" => [:riesgos],
    "anp" => [:riesgos],
    "tematico" => [:perfil],
    "declaratorias" => [:riesgos],
    "sequia" => [:riesgos],
    "geologicos" => [:riesgos],
    "ciclones" => [:riesgos],
    "incendios" => [:riesgos]
  }

  @doc "Las claves que tienen decidido su uso (vacío también cuenta)."
  def claves, do: Map.keys(@usos)

  @doc "Las fuentes que lee una vista (los acetatos de /mapa avisan con ellas)."
  def fuentes_de(uso), do: for({clave, usos} <- @usos, uso in usos, do: clave)

  @doc """
  Los enlaces de una fuente para el lugar de la ficha: `[{texto, ruta}]`. El
  lugar va como zona (`ent:14`, `mun:14039`); en el país, sin zona.
  """
  def enlaces(clave, cve_ent, cve_mun) do
    zona = zona(cve_ent, cve_mun)

    for uso <- Map.get(@usos, clave, []) do
      {texto, vista, capa} = @vistas[uso]
      {texto, ruta(vista, capa, zona)}
    end
  end

  defp zona(nil, _), do: nil
  defp zona(ent, nil), do: "ent:#{ent}"
  defp zona(ent, mun), do: "mun:#{ent}#{mun}"

  defp ruta(:mapa, capa, zona), do: ~p"/mapa?#{params(ver: capa, zona: zona)}"
  defp ruta(:perfil, _, zona), do: ~p"/perfil?#{params(zona: zona)}"
  defp ruta(:riesgos, _, zona), do: ~p"/riesgos?#{params(zona: zona)}"
  defp ruta(:accesibilidad, _, zona), do: ~p"/accesibilidad?#{params(zona: zona)}"
  # Logística arma su propia zona de reparto y el buscador pide una pregunta.
  defp ruta(:logistica, _, _zona), do: ~p"/logistica"
  defp ruta(:buscador, _, _zona), do: ~p"/buscador"

  defp params(lista), do: Enum.reject(lista, fn {_, v} -> is_nil(v) end)
end
