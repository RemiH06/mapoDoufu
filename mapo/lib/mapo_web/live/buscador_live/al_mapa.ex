defmodule MapoWeb.BuscadorLive.AlMapa do
  @moduledoc """
  "Seguir en el mapa" (docs/producto/buscador.md): la respuesta de /buscador como
  enlace de /mapa, con los acetatos que dicen lo mismo, para sumarle los demás.

  | Pregunta | En /mapa |
  |---|---|
  | Dónde poner | Zonas candidatas, con sus criterios y lo oculto, sobre la población |
  | Cuántos hay | Área por negocio del giro |
  | Cuántos cerca | Alcance en auto, y el área por negocio si hay zona |
  | Dónde contratar | Censo por AGEB, el grupo de edad |
  """

  alias Mapo.MapoCore
  alias MapoWeb.BuscadorLive.Candidatas
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.ZonaSelector

  def ruta(%{resultado: %{"intencion" => intencion}} = a) do
    case capas(intencion, a) do
      [] -> nil
      capas -> "/mapa?" <> ZonaSelector.query([zona: a.zona && a.zona["clave"]] ++ capas)
    end
  end

  def ruta(_assigns), do: nil

  defp capas("donde_poner", a) do
    criterios = for {k, v} <- Candidatas.criterios_url(a), v != "mapa", do: {"c_#{k}", v}

    [censo: "pobtot", candidatas: que(a.resuelta)] ++
      if(a.resuelta["solo_publicos"], do: [c_publicos: "1"], else: []) ++
      criterios ++ [ver: "zonas"]
  end

  defp capas("cuantos", a), do: [negocios: giro(a), ver: "voronoi"]

  defp capas("cuantos_cerca", %{resuelta: p} = a) do
    negocios = if a.zona, do: [negocios: giro(a)], else: []
    negocios ++ [alcance: "#{p["lat"]},#{p["lon"]},#{p["minutos"]}", ver: "isocrona"]
  end

  defp capas("donde_contratar", %{resuelta: %{"edad" => edad}}) do
    if List.keymember?(MapoCore.indicadores_censo(), edad, 0),
      do: [censo: edad, ver: "coropleta"],
      else: []
  end

  defp capas(_intencion, _a), do: []

  defp que(%{"rubro" => r}) when is_binary(r), do: "rubro:" <> r
  defp que(%{"sector" => s}), do: "sector:#{s}"

  # El área por negocio se pide por nombre: mapo_core lo reconoce.
  defp giro(a), do: Rubros.nombre(a.catalogo, que(a.resuelta))
end
