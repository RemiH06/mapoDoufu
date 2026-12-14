defmodule MapoWeb.BuscadorLive.Plantilla do
  @moduledoc """
  La plantilla con huecos de `/buscador` (docs/producto/buscador.md): cómo se
  edita a mano y qué huecos le faltan a cada intención según el catálogo de
  mapo_core.
  """

  alias MapoWeb.Metas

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
    |> poner_valor("meta", params["meta"])
    |> poner_valor("dato", params["dato"])
    |> poner_valor("orden", params["orden"])
    |> poner_nivel(params["nivel"], params["niveles"])
    |> poner_filtros(params["filtros"], params["nuevo_filtro"])
  end

  # Al pasar a colonias se van el dato y las condiciones que solo existen por municipio.
  # `niveles` son los datos que sí tienen colonia, del catálogo.
  defp poner_nivel(plantilla, nil, _), do: plantilla

  defp poner_nivel(plantilla, "colonia", con_colonia) do
    con_colonia = String.split(con_colonia || "", ",")

    %{
      plantilla
      | "nivel" => "colonia",
        "dato" => if(plantilla["dato"] in con_colonia, do: plantilla["dato"]),
        "filtros" => Enum.filter(plantilla["filtros"], &(&1["dato"] in con_colonia))
    }
  end

  defp poner_nivel(plantilla, nivel, _), do: poner_valor(plantilla, "nivel", nivel)

  defp poner_filtros(plantilla, nil, nuevo), do: agregar_filtro(plantilla, nuevo)

  defp poner_filtros(plantilla, filas, nuevo) do
    filtros =
      for {_, f} <- Enum.sort_by(filas, fn {i, _} -> String.to_integer(i) end),
          do: %{"dato" => f["dato"], "op" => op(f["op"]), "valor" => numero(f["valor"])}

    agregar_filtro(%{plantilla | "filtros" => filtros}, nuevo)
  end

  defp agregar_filtro(plantilla, nuevo) when nuevo in [nil, ""], do: plantilla

  defp agregar_filtro(plantilla, dato),
    do:
      Map.update!(
        plantilla,
        "filtros",
        &(&1 ++ [%{"dato" => dato, "op" => ">=", "valor" => nil}])
      )

  def quitar_condicion(filtros, i) do
    case Integer.parse(to_string(i)) do
      {n, ""} when n >= 0 -> List.delete_at(filtros, n)
      _ -> filtros
    end
  end

  defp op("<="), do: "<="
  defp op(_), do: ">="

  # "50,000" o "50 000" es como se escribe.
  def numero(texto) do
    case Float.parse(String.replace(to_string(texto || ""), [",", " "], "")) do
      {n, ""} when n >= 0 and n <= 1.0e9 -> if n == trunc(n), do: trunc(n), else: n
      _ -> nil
    end
  end

  @doc "Si el hueco de \"solo del sector público\" aplica."
  def con_publicos?(%{"intencion" => i}) when i in ~w(donde_poner cuantos cuantos_cerca), do: true
  def con_publicos?(%{"intencion" => "listado", "dato" => "giro"}), do: true
  def con_publicos?(_), do: false

  @doc "Si el clic en el plano elige un punto de la pregunta."
  def pide_punto?(%{"intencion" => "cuantos_cerca"}), do: true

  def pide_punto?(%{"intencion" => "meta", "meta" => m}) when is_binary(m),
    do: match?(%{punto: {_, _}}, Metas.plantilla(m))

  def pide_punto?(_), do: false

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

    Enum.reject(huecos ++ de_mas(plantilla), &lleno?(&1, plantilla))
  end

  # Los que dependen de lo elegido, no solo de la intención.
  defp de_mas(%{"intencion" => "listado"} = p),
    do: if(p["dato"] == "giro", do: ["rubro", "condicion"], else: ["condicion"])

  defp de_mas(%{"intencion" => "meta", "meta" => m}) when is_binary(m) do
    p = Metas.plantilla(m)

    ["municipios"] ++
      if(p.giro, do: ["rubro"], else: []) ++
      if(match?({:requerido, _}, p.punto), do: ["punto"], else: [])
  end

  defp de_mas(_), do: []

  defp lleno?("rubro", p), do: (p["rubro"] || p["sector"]) != nil
  # Contar y el perfil también van con una colonia.
  defp lleno?("municipios", %{"intencion" => "cuantos", "colonia" => c}) when is_binary(c),
    do: true

  defp lleno?("municipios", p), do: p["municipios"] != []
  defp lleno?("municipio", p), do: length(p["municipios"]) == 1 or is_binary(p["colonia"])
  defp lleno?("varios", p), do: length(p["municipios"]) in 2..6
  defp lleno?("condicion", p), do: Enum.all?(p["filtros"], &is_number(&1["valor"]))
  defp lleno?("punto", p), do: p["lat"] != nil
  defp lleno?(campo, p), do: p[campo] != nil

  @doc "Lo que falta para resolver, en palabras."
  def faltantes(_plantilla, _catalogo, [_ | _]), do: "elegir la colonia"

  def faltantes(plantilla, catalogo, _colonias),
    do: Enum.map_join(huecos_vacios(plantilla, catalogo), ", ", &nombre_hueco/1)

  def nombre_hueco("intencion"), do: "la pregunta"
  def nombre_hueco("rubro"), do: "el rubro"
  def nombre_hueco("municipios"), do: "al menos un municipio"
  def nombre_hueco("municipio"), do: "un municipio"
  def nombre_hueco("punto"), do: "el punto de partida"
  def nombre_hueco("minutos"), do: "los minutos"
  def nombre_hueco("edad"), do: "la edad"
  def nombre_hueco("varios"), do: "de 2 a 6 municipios"
  def nombre_hueco("nivel"), do: "si son municipios o colonias"
  def nombre_hueco("dato"), do: "el dato"
  def nombre_hueco("condicion"), do: "el número de la condición"
  def nombre_hueco("meta"), do: "la meta"

  defp vacio_para_nil(""), do: nil
  defp vacio_para_nil(valor), do: valor
end
