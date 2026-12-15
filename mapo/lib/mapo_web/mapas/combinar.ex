defmodule MapoWeb.Mapas.Combinar do
  @moduledoc """
  Juntar los acetatos de dos mapas guardados en uno nuevo
  (docs/producto/mapas-guardados.md). Los dos se leen como parámetros de `/mapa`
  (los del buscador se pasan antes, `BuscadorLive.AlMapa.params/2`).

  Cada acetato existe una sola vez y hay una sola zona, así que donde los dos
  traen cosas distintas hay un choque: se regresa para que lo decida quien
  combina. Nunca se elige uno en silencio.
  """

  alias Mapo.Mapas.Mapa
  alias Mapo.MapoCore
  alias MapoWeb.BuscadorLive.AlMapa
  alias MapoWeb.Mapas.Cruce
  alias MapoWeb.MapaLive.Isocronas
  alias MapoWeb.MapaLive.Mesa
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.Metas
  alias MapoWeb.TablaLigadaPartes

  # La primera clave de cada acetato es la que dice que está puesto.
  @acetatos [
    {"meta", ~w(meta meta_val meta_giro meta_punto meta_fuera cruce meta_orden meta_ocultas)},
    {"isocrona", ~w(alcance)},
    {"riesgos", ~w(riesgos cerca alrededor tabla peligro)},
    {"transporte", ~w(transporte)},
    {"zonas", ~w(candidatas c_publicos c_indicador c_minimo c_lejos c_cerca c_orden c_ocultas)},
    {"voronoi", ~w(negocios)},
    {"servicios", ~w(servicio modo umbral sesc stabla)},
    {"vivienda", ~w(viv anio seg vesc ficha)},
    {"calle", ~w(calle edificios sol viento noche)},
    {"grados", ~w(grado)},
    {"coropleta", ~w(censo como b censo2 como2 modo2 esc)},
    {"coloreado", ~w(municipios)}
  ]

  # Estos se contestan con sí o no en cada lugar; los demás solo se pintan.
  @cruzan ~w(meta isocrona riesgos zonas servicios)

  @doc "Los parámetros de `/mapa` de un mapa guardado, o `nil` si no tiene."
  def en_mapa(%Mapa{vista: "buscador", params: p}, catalogo), do: AlMapa.params(p, catalogo)
  def en_mapa(%Mapa{params: p}, _catalogo), do: p

  def acetatos, do: Enum.map(@acetatos, &elem(&1, 0))

  @doc "El acetato de un parámetro, o `nil` si no es de ninguno."
  def acetato_de(clave) do
    Enum.find_value(@acetatos, fn {id, claves} -> if clave in claves, do: id end)
  end

  def nombre("zona"), do: "Zona"
  def nombre(acetato), do: Mesa.capas()[acetato].nombre

  @doc "Los acetatos puestos en unos parámetros, de arriba abajo en la mesa."
  def puestos(params), do: for({id, [clave | _]} <- @acetatos, params[clave], do: id)

  @doc "Los que no cruzan, porque solo se pintan."
  def sin_cruce(params), do: puestos(params) -- @cruzan

  @doc """
  En qué chocan: `[%{que:, opciones: [{valor, texto}]}]`. `valor` es `a`, `b` o
  `juntos`, donde se pueden juntar.
  """
  def choques(a, b, catalogo) do
    for id <- puestos(a), id in puestos(b), parte(a, id) != parte(b, id) do
      juntos =
        if id == "isocrona" and length(alcances(a, b)) <= Isocronas.max_isocronas(),
          do: [{"juntos", "Los dos"}],
          else: []

      %{
        que: id,
        opciones: [{"a", resumen(id, a, catalogo)}, {"b", resumen(id, b, catalogo)}] ++ juntos
      }
    end
  end

  @doc """
  El mapa junto. `elegido`, lo que se decidió en cada choque (`%{"zonas" => "a"}`);
  `zona`, la clave de la zona que queda. Con un choque sin decidir, `{:error, que}`.
  """
  def agregar(a, b, zona, elegido) do
    Enum.reduce_while(@acetatos, {:ok, base(a, b, zona)}, fn {id, _}, {:ok, junto} ->
      case parte_junta(a, b, id, elegido[id]) do
        :sin_decidir -> {:halt, {:error, id}}
        parte -> {:cont, {:ok, Map.merge(junto, parte)}}
      end
    end)
  end

  defp parte_junta(a, b, id, elegido) do
    {de_a, de_b} = {parte(a, id), parte(b, id)}

    cond do
      de_a == %{} or de_a == de_b -> de_b
      de_b == %{} or elegido == "a" -> de_a
      elegido == "b" -> de_b
      elegido == "juntos" and id == "isocrona" -> %{"alcance" => Enum.join(alcances(a, b), ";")}
      true -> :sin_decidir
    end
  end

  # La cinta abierta es la del primero, si su acetato sigue ahí.
  defp base(a, b, zona) do
    ver = Enum.find([a["ver"], b["ver"]], &(&1 in puestos(a) or &1 in puestos(b)))
    for {k, v} <- [{"zona", zona}, {"ver", ver}], v, into: %{}, do: {k, v}
  end

  # Las zonas fijas y los municipios ocultos son de la tabla que esté abierta: Riesgos o Servicios.
  defp parte(params, id) do
    [puesto | _] = claves = claves(id)

    cond do
      !params[puesto] -> %{}
      id == "riesgos" and params["tabla"] -> Map.take(params, ["fijas", "ocultos" | claves])
      id == "servicios" and params["stabla"] -> Map.take(params, ["fijas", "ocultos" | claves])
      true -> Map.take(params, claves)
    end
  end

  defp claves(id), do: @acetatos |> List.keyfind!(id, 0) |> elem(1)

  defp alcances(a, b),
    do: Enum.flat_map([a, b], &String.split(&1["alcance"], ";", trim: true)) |> Enum.uniq()

  @doc "El mapa del cruce: solo la zona y los criterios."
  def cruzar(criterios, zona),
    do: %{
      "zona" => zona,
      "meta" => "cruce",
      "cruce" => Cruce.a_texto(criterios),
      "ver" => "meta"
    }

  @doc """
  La unión de dos zonas hechas de municipios enteros, o `nil`: juntar una colonia
  o un dibujo agrandaría la zona a sus municipios.
  """
  def unir_zonas(%{"tipo" => ta, "municipios" => ma}, %{"tipo" => tb, "municipios" => mb})
      when ta in ~w(municipios metropoli) and tb in ~w(municipios metropoli) do
    claves = Enum.uniq(Enum.map(ma ++ mb, & &1["cvegeo"]))
    if length(claves) <= 100, do: "mun:" <> Enum.join(claves, ",")
  end

  def unir_zonas(_a, _b), do: nil

  # --- Qué trae cada uno, en pocas palabras ---

  defp resumen("isocrona", p, _catalogo) do
    Enum.map_join(String.split(p["alcance"], ";"), "; ", fn punto ->
      case String.split(punto, ",") do
        [lat, lon, min] -> "#{min} min desde #{lat}, #{lon}"
        _ -> punto
      end
    end)
  end

  defp resumen("zonas", p, catalogo) do
    [
      Rubros.nombre(catalogo, p["candidatas"]) || p["candidatas"],
      p["c_minimo"] && "mínimo #{p["c_minimo"]}",
      p["c_lejos"] && "a #{p["c_lejos"]} min o más",
      p["c_cerca"] && "a #{p["c_cerca"]} min o menos",
      ocultas(p["c_ocultas"])
    ]
    |> junto()
  end

  defp resumen("meta", p, _catalogo) do
    case Metas.plantilla(p["meta"]) do
      nil ->
        p["meta"]

      m ->
        junto([
          m.titulo,
          p["meta_giro"],
          p["meta_val"],
          p["cruce"] && "con otros criterios",
          ocultas(p["meta_ocultas"], "o")
        ])
    end
  end

  defp resumen("riesgos", p, _catalogo) do
    p["riesgos"]
    |> String.split(",", trim: true)
    |> Enum.map(&Cruce.titulo_peligro/1)
    |> Kernel.++([p["cerca"] && "a #{p["cerca"]} m"])
    |> junto()
  end

  defp resumen("servicios", p, _catalogo),
    do:
      junto([
        Cruce.titulo_servicio(p["servicio"]),
        "#{p["umbral"]} min #{MapoWeb.Accesibilidad.frase_modo(p["modo"])}"
      ])

  defp resumen("coropleta", p, _catalogo),
    do: junto([indicador(p["censo"]), p["como"], indicador(p["censo2"]), p["esc"]])

  # Los demás, con sus valores como van en el enlace.
  defp resumen(id, p, _catalogo), do: junto(for(k <- claves(id), do: p[k]))

  defp indicador(nil), do: nil

  defp indicador(clave) do
    case List.keyfind(MapoCore.indicadores_censo(), clave, 0) do
      {_, nombre} -> nombre
      nil -> clave
    end
  end

  defp ocultas(texto, genero \\ "a")
  defp ocultas(nil, _genero), do: nil

  defp ocultas(texto, genero),
    do: texto |> String.split(",") |> length() |> TablaLigadaPartes.cuantas(genero)

  defp junto(partes), do: partes |> Enum.reject(&(&1 in [nil, "", "1"])) |> Enum.join(", ")
end
