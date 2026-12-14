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
  | Ordenar lugares | El peligro, el grado o el giro por el que se ordenó |
  """

  alias Mapo.MapoCore
  alias MapoWeb.BuscadorLive.Candidatas
  alias MapoWeb.BuscadorLive.Url
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.ZonaSelector

  def ruta(%{resultado: %{"intencion" => intencion}} = a) do
    zona = zona(a)

    criterios = if intencion == "donde_poner", do: Candidatas.criterios_url(a), else: []

    case capas(intencion, a.resuelta, zona, criterios, a.catalogo) do
      [] -> nil
      capas -> "/mapa?" <> ZonaSelector.query([zona: zona] ++ capas)
    end
  end

  def ruta(_assigns), do: nil

  # Contar dentro de una colonia sigue en esa colonia.
  defp zona(%{resuelta: %{"colonia" => c}}) when is_binary(c), do: "col:" <> c
  defp zona(a), do: a.zona && a.zona["clave"]

  # Los datos de un listado que /mapa dibuja con su propio acetato.
  @de_dato Map.merge(
             %{
               "agua_rojo" => [riesgos: "agua_superficial", ver: "riesgos"],
               "marginacion" => [grado: "marginacion", ver: "grados"],
               "rezago" => [grado: "rezago", ver: "grados"]
             },
             Map.new(
               ~w(descargas retc fuego masa subsidencia declaratorias),
               &{&1, [riesgos: &1, ver: "riesgos"]}
             )
           )

  @criterios ~w(indicador minimo lejos cerca orden ocultas)

  @doc """
  Lo mismo desde los parámetros de un mapa guardado en el buscador, para
  combinarlo: los de `/mapa`, o `nil` si esa pregunta no tiene acetatos.
  """
  def params(guardados, catalogo) do
    criterios = for k <- @criterios, v = guardados[k], do: {k, v}
    p = Url.leer(guardados, catalogo)

    case capas(p["intencion"], p, guardados["zona"], criterios, catalogo) do
      [] ->
        nil

      capas ->
        for {k, v} <- [{"zona", guardados["zona"]} | capas],
            v,
            into: %{},
            do: {to_string(k), to_string(v)}
    end
  end

  defp capas("donde_poner", p, _zona, criterios, _catalogo) do
    criterios = for {k, v} <- criterios, v != "mapa", do: {"c_#{k}", v}

    [censo: "pobtot", candidatas: que(p)] ++
      if(p["solo_publicos"], do: [c_publicos: "1"], else: []) ++
      criterios ++ [ver: "zonas"]
  end

  defp capas("cuantos", p, _zona, _criterios, catalogo),
    do: [negocios: giro(p, catalogo), ver: "voronoi"]

  defp capas("cuantos_cerca", %{"lat" => lat, "lon" => lon} = p, zona, _criterios, catalogo) do
    negocios = if zona, do: [negocios: giro(p, catalogo)], else: []
    negocios ++ [alcance: "#{lat},#{lon},#{p["minutos"]}", ver: "isocrona"]
  end

  defp capas("donde_contratar", %{"edad" => edad}, _zona, _criterios, _catalogo) do
    if List.keymember?(MapoCore.indicadores_censo(), edad, 0),
      do: [censo: edad, ver: "coropleta"],
      else: []
  end

  # Un estado entero no cabe en Riesgos ni en los grados por AGEB de /mapa.
  defp capas("listado", _p, "ent:" <> _, _criterios, _catalogo), do: []

  defp capas("listado", %{"dato" => "giro"} = p, _zona, _criterios, catalogo),
    do: [negocios: giro(p, catalogo), ver: "voronoi"]

  defp capas("listado", %{"dato" => dato}, _zona, _criterios, _catalogo),
    do: Map.get(@de_dato, dato, [])

  defp capas(_intencion, _p, _zona, _criterios, _catalogo), do: []

  defp que(%{"rubro" => r}) when is_binary(r), do: "rubro:" <> r
  defp que(%{"sector" => s}) when is_binary(s), do: "sector:#{s}"
  # Un giro que ya no está en el catálogo.
  defp que(_p), do: nil

  # El área por negocio se pide por nombre: mapo_core lo reconoce.
  defp giro(p, catalogo), do: Rubros.nombre(catalogo, que(p))
end
