defmodule MapoWeb.BuscadorLive.Plantilla do
  @moduledoc """
  La plantilla con huecos de `/buscador` (docs/producto/buscador.md): cómo se
  edita a mano y qué huecos le faltan a cada intención según el catálogo de
  mapo_core.
  """

  # Los cambios de la plantilla a mano. "agregar" suma un municipio;
  # "municipio" es el único del perfil. Lo que no viene en `params` no se
  # toca. El rubro llega aparte, del menú ("elegir_que").
  def editar(plantilla, params, municipios) do
    plantilla
    |> poner_intencion(params["intencion"])
    |> poner_municipios(params, municipios)
    |> poner_entero("minutos", params["minutos"])
    |> poner_valor("edad", params["edad"])
    |> poner_publicos(params["solo_publicos"])
  end

  defp poner_intencion(plantilla, nil), do: plantilla
  defp poner_intencion(plantilla, ""), do: %{plantilla | "intencion" => nil}
  defp poner_intencion(plantilla, intencion), do: %{plantilla | "intencion" => intencion}

  # "rubro:clave" o "sector:clave".
  def poner_que(plantilla, "rubro:" <> r), do: %{plantilla | "rubro" => r, "sector" => nil}
  def poner_que(plantilla, "sector:" <> s), do: %{plantilla | "rubro" => nil, "sector" => s}
  def poner_que(plantilla, _), do: %{plantilla | "rubro" => nil, "sector" => nil}

  defp poner_municipios(plantilla, params, municipios) do
    validos = MapSet.new(municipios, &elem(&1, 1))

    lista =
      cond do
        Map.has_key?(params, "municipio") -> List.wrap(vacio_para_nil(params["municipio"]))
        Map.has_key?(params, "municipios") -> params["municipios"]
        Map.has_key?(params, "agregar") -> []
        true -> plantilla["municipios"]
      end

    lista = lista ++ List.wrap(vacio_para_nil(params["agregar"]))
    %{plantilla | "municipios" => lista |> Enum.filter(&(&1 in validos)) |> Enum.uniq()}
  end

  defp poner_entero(plantilla, _campo, nil), do: plantilla

  defp poner_entero(plantilla, campo, texto) do
    case Integer.parse(texto) do
      {n, ""} when n > 0 -> %{plantilla | campo => n}
      _ -> %{plantilla | campo => nil}
    end
  end

  defp poner_valor(plantilla, _campo, nil), do: plantilla
  defp poner_valor(plantilla, campo, valor), do: %{plantilla | campo => vacio_para_nil(valor)}

  defp poner_publicos(plantilla, nil), do: plantilla
  defp poner_publicos(plantilla, valor), do: %{plantilla | "solo_publicos" => valor == "true"}

  # Los huecos de la intención elegida que siguen vacíos. Cuáles lleva cada
  # intención lo dice el catálogo de mapo_core, que también lo valida al
  # resolver.
  def huecos_vacios(%{"intencion" => nil}, _catalogo), do: ["intencion"]

  def huecos_vacios(plantilla, catalogo) do
    huecos =
      Enum.find_value(catalogo["intenciones"], [], fn i ->
        i["intencion"] == plantilla["intencion"] && i["huecos"]
      end)

    Enum.reject(huecos, &lleno?(&1, plantilla))
  end

  defp lleno?("rubro", p), do: (p["rubro"] || p["sector"]) != nil
  defp lleno?("municipios", p), do: p["municipios"] != []
  defp lleno?("municipio", p), do: length(p["municipios"]) == 1
  defp lleno?("punto", p), do: p["lat"] != nil
  defp lleno?(campo, p), do: p[campo] != nil

  def nombre_hueco("intencion"), do: "la pregunta"
  def nombre_hueco("rubro"), do: "el rubro"
  def nombre_hueco("municipios"), do: "al menos un municipio"
  def nombre_hueco("municipio"), do: "un municipio"
  def nombre_hueco("punto"), do: "el punto de partida"
  def nombre_hueco("minutos"), do: "los minutos"
  def nombre_hueco("edad"), do: "la edad"

  defp vacio_para_nil(""), do: nil
  defp vacio_para_nil(valor), do: valor
end
