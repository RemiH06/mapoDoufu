defmodule MapoWeb.Mapas.Cruce do
  @moduledoc """
  Cruzar dos mapas (docs/producto/mapas-guardados.md): los criterios con sí o no
  que hay en cada uno, para que mapo_core los evalúe juntos por lugar
  (`/metas/evaluar`). En `/mapa` es el acetato "Meta" con `meta=cruce`: cada
  criterio por separado, con "sin dato" aparte y sin puntaje.

  Un criterio es lo que entiende mapo_core más `origen` (1, 2, o 12 si los dos
  mapas piden lo mismo). En el enlace van en `cruce`, separados por `;` y con sus
  campos por `~`: `1~gente~pobtot~min~4000;1~giro~rubro:floreria~~min~5`.
  """

  alias MapoWeb.Accesibilidad
  alias MapoWeb.Cifras
  alias MapoWeb.Cotejo
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.Metas

  # El tope de mapo_core (metas_validar.py).
  @max 12

  @ops %{">=" => "min", "<=" => "max", ">" => "mas", "<" => "menos"}
  @palabras Map.new(@ops, fn {op, palabra} -> {palabra, op} end)

  # De riesgos, solo los peligros que se cuentan por punto cercano.
  @peligros ~w(agua_superficial agua_subterranea descargas retc fuego)

  @proporciones %{
    "p_0a5" => "gente de 0 a 5 años",
    "p_6a11" => "gente de 6 a 11 años",
    "p_12a17" => "gente de 12 a 17 años",
    "p_18a24" => "gente de 18 a 24 años",
    "p_60ymas" => "gente de 60 años o más",
    "pcon_disc" => "gente con alguna discapacidad",
    "psinder" => "gente sin afiliación a servicios de salud",
    "pdesocup" => "población activa desocupada",
    "pocupada" => "gente de 12 años o más que trabaja",
    "sin_auto" => "viviendas sin automóvil",
    "sin_internet" => "viviendas sin internet",
    "sin_agua" => "viviendas sin agua entubada",
    "sin_drenaje" => "viviendas sin drenaje"
  }

  # El criterio "calle" (metas_calle.py): cómo se lee y su unidad.
  @calle %{
    "alumbrado_calle" => {"% de la calle con alumbrado", " %"},
    "banqueta_metros" => {"% del frente con banqueta", " %"},
    "dosel" => {"% de la calle bajo copa de árbol", " %"},
    "temperatura" => {"Temperatura del suelo, de día", " °C"}
  }

  def max, do: @max

  # --- De los parámetros de un mapa de /mapa a sus criterios ---

  @doc "Los criterios con sí o no que trae un mapa, en el orden en que se leen."
  def criterios(params) do
    candidatas(params) ++ meta(params) ++ servicio(params) ++ riesgos(params) ++ alcances(params)
  end

  defp candidatas(%{"candidatas" => que} = p) do
    {op, minutos} =
      if p["c_cerca"], do: {"<=", p["c_cerca"]}, else: {">=", p["c_lejos"]}

    [
      %{
        tipo: "gente",
        indicador: p["c_indicador"] || "pobtot",
        op: ">=",
        valor: numero(p["c_minimo"])
      },
      giro(que, p["c_publicos"] == "1", op, numero(minutos))
    ]
  end

  defp candidatas(_params), do: []

  defp giro(que, publicos?, op, valor) do
    base = %{tipo: "giro", que: que, solo_publicos: publicos?, op: op, valor: valor}

    case String.split(que, ":", parts: 2) do
      ["rubro", clave] -> Map.put(base, :rubro, clave)
      ["sector", clave] -> Map.put(base, :sector, clave)
      _ -> base
    end
  end

  # Los apagados no entran: en ese mapa no estaban pidiendo nada.
  defp meta(params) do
    case Metas.de_url(params) do
      {:ok, estado, fuera} ->
        for c <- Metas.criterios(estado), c.id not in fuera, do: Map.drop(c, [:id, :punto])

      :error ->
        []
    end
  end

  defp servicio(%{"servicio" => s, "modo" => m} = p),
    do: [%{tipo: "servicio", servicio: s, modo: m, op: "<=", valor: numero(p["umbral"]) || 15}]

  defp servicio(_params), do: []

  defp riesgos(%{"riesgos" => lista} = p) do
    case Enum.filter(String.split(lista, ","), &(&1 in @peligros)) do
      [] -> []
      peligros -> [riesgo(peligros, ">=", numero(p["cerca"]) || 1000)]
    end
  end

  defp riesgos(_params), do: []

  defp riesgo(peligros, op, cerca_m),
    do: %{tipo: "riesgo", peligros: peligros, op: op, cerca_m: cerca_m}

  defp alcances(%{"alcance" => texto}) do
    for punto <- String.split(texto, ";"),
        [lat, lon, min] <- [punto |> String.split(",") |> Enum.map(&numero/1)],
        lat && lon && min,
        do: alcance("auto", lat, lon, "<=", min)
  end

  defp alcances(_params), do: []

  defp alcance(modo, lat, lon, op, valor),
    do: %{tipo: "alcance", modo: modo, lat: lat / 1, lon: lon / 1, op: op, valor: valor}

  @doc "Los de los dos mapas, con su origen; lo que piden los dos va una vez."
  def juntar(a, b) do
    for(c <- Enum.uniq(a), do: Map.put(c, :origen, if(c in b, do: 12, else: 1))) ++
      for c <- Enum.uniq(b), c not in a, do: Map.put(c, :origen, 2)
  end

  @doc """
  Si el mapa de origen pinta los dos lados (minutos a un servicio, peligros), de
  qué lado se cruza lo decide quien cruza: `"cerca"` o `"lejos"`.
  """
  def con_lados?(%{tipo: tipo}), do: tipo in ~w(servicio riesgo)

  def lado(%{tipo: "riesgo", op: op}), do: if(op in ~w(>= >), do: "cerca", else: "lejos")
  def lado(%{op: op}), do: if(op in ~w(<= <), do: "cerca", else: "lejos")

  def poner_lado(c, lado) when lado in ~w(cerca lejos) do
    cond do
      lado(c) == lado -> c
      c.tipo == "riesgo" -> %{c | op: if(lado == "cerca", do: ">=", else: "<")}
      true -> %{c | op: if(lado == "cerca", do: "<=", else: ">")}
    end
  end

  def poner_lado(c, _lado), do: c

  # --- El enlace ---

  def a_texto(criterios), do: Enum.map_join(criterios, ";", &uno_a_texto/1)

  defp uno_a_texto(c) do
    campos =
      case c.tipo do
        "gente" -> [c.indicador, @ops[c.op], c.valor]
        "giro" -> [c.que, if(c.solo_publicos, do: 1), @ops[c.op], c.valor]
        "censo" -> [c.proporcion, @ops[c.op], c.valor]
        "densidad" -> [@ops[c.op], c.valor]
        "calle" -> [c.indicador, @ops[c.op], c.valor]
        "servicio" -> [c.servicio, c.modo, @ops[c.op], c.valor]
        "riesgo" -> [Enum.join(c.peligros, ","), @ops[c.op], c.cerca_m]
        "alcance" -> [c.modo, c.lat, c.lon, @ops[c.op], c.valor]
        "competencia" -> [limpio(c.giro), c.radio_m, @ops[c.op], c.valor]
      end

    Enum.map_join([c.origen, c.tipo | campos], "~", &to_string/1)
  end

  # El giro de una meta es texto libre: sin los separadores.
  defp limpio(texto), do: String.replace(texto, ~r/[~;]/, " ")

  @doc """
  Los criterios de un enlace, o `:error` si alguno no se entiende: evaluar solo los
  demás sería contestar otra cosa. Los catálogos y rangos los revisa mapo_core.
  """
  def de_texto(texto) when is_binary(texto) and byte_size(texto) <= 4_000 do
    criterios = texto |> String.split(";", trim: true) |> Enum.map(&uno_de_texto/1)

    if criterios != [] and length(criterios) <= @max and Enum.all?(criterios),
      do: {:ok, criterios},
      else: :error
  end

  def de_texto(_texto), do: :error

  defp uno_de_texto(texto) do
    with [origen, tipo | campos] <- String.split(texto, "~"),
         {:ok, origen} <- Map.fetch(%{"1" => 1, "2" => 2, "12" => 12}, origen),
         %{op: op} = c when is_binary(op) <- campos(tipo, campos),
         true <- completo?(c) do
      Map.merge(c, %{origen: origen, tipo: tipo})
    else
      _ -> nil
    end
  end

  defp campos("gente", [i, op, v]), do: %{indicador: i, op: @palabras[op], valor: numero(v)}

  defp campos("giro", [que, pub, op, v]),
    do: giro(que, pub == "1", @palabras[op], numero(v))

  defp campos("censo", [p, op, v]), do: %{proporcion: p, op: @palabras[op], valor: numero(v)}
  defp campos("densidad", [op, v]), do: %{op: @palabras[op], valor: numero(v)}

  defp campos("calle", [i, op, v]), do: %{indicador: i, op: @palabras[op], valor: numero(v)}

  defp campos("servicio", [s, m, op, v]),
    do: %{servicio: s, modo: m, op: @palabras[op], valor: numero(v)}

  defp campos("riesgo", [p, op, m]),
    do: riesgo(String.split(p, ","), @palabras[op], numero(m))

  defp campos("alcance", [m, lat, lon, op, v]) do
    with lat when is_number(lat) <- numero(lat),
         lon when is_number(lon) <- numero(lon),
         do: alcance(m, lat, lon, @palabras[op], numero(v))
  end

  defp campos("competencia", [g, r, op, v]),
    do: %{giro: g, radio_m: numero(r), op: @palabras[op], valor: numero(v)}

  defp campos(_tipo, _campos), do: nil

  # Vacío es "lo de la zona" solo en los que salen del censo o de las candidatas.
  defp completo?(%{que: _} = c), do: is_map_key(c, :rubro) or is_map_key(c, :sector)
  defp completo?(%{cerca_m: m}), do: m != nil
  defp completo?(%{indicador: _}), do: true
  defp completo?(%{proporcion: _}), do: true
  defp completo?(%{radio_m: r, valor: v}), do: r != nil and v != nil
  defp completo?(%{servicio: _, valor: v}), do: v != nil
  defp completo?(%{lat: _, valor: v}), do: v != nil
  defp completo?(_densidad), do: true

  defp numero(nil), do: nil

  defp numero(texto) do
    case Float.parse(texto) do
      {n, ""} when n == trunc(n) -> trunc(n)
      {n, ""} -> n
      _ -> nil
    end
  end

  @doc "Como los pide mapo_core, cada uno con su `id` (`c_a`, `c_b`...)."
  def para_core(criterios) do
    for {c, i} <- Enum.with_index(criterios),
        do: c |> Map.drop([:origen, :que]) |> Map.put(:id, id(i))
  end

  defp id(i), do: "c_" <> <<?a + i>>

  @doc "De qué mapa viene cada criterio, por su `id`. `origenes`, los del mapa guardado."
  def de_quien(criterios, origenes) do
    nombres =
      case origenes do
        [%{"nombre" => a}, %{"nombre" => b}] -> %{1 => a, 2 => b, 12 => "#{a} y #{b}"}
        _ -> %{1 => "el primer mapa", 2 => "el segundo mapa", 12 => "los dos mapas"}
      end

    for {c, i} <- Enum.with_index(criterios), into: %{}, do: {id(i), nombres[c.origen]}
  end

  # --- En palabras, antes de evaluar ---

  def texto(c, catalogo) do
    case c.tipo do
      "gente" ->
        "#{indicador(c.indicador, catalogo)}: #{rel(c, "la mediana")}"

      "giro" ->
        nombre = Rubros.nombre(catalogo, c.que) || c.que
        publico = if c.solo_publicos, do: ", solo sector público"
        "«#{nombre}»#{publico} más cercano en auto: #{rel(c, "la mediana")}"

      "censo" ->
        "% de #{@proporciones[c.proporcion] || c.proporcion}: #{rel(c, "lo de la zona")}"

      "densidad" ->
        "Personas por km²: #{rel(c, "lo de la zona")}"

      "calle" ->
        {nombre, unidad} = Map.get(@calle, c.indicador, {c.indicador, ""})
        valor = if c.valor, do: cantidad(c, unidad), else: rel(c, "lo de la zona")
        "#{nombre}: #{valor}"

      "servicio" ->
        "#{titulo_servicio(c.servicio)}: #{rel(c, "")} #{Accesibilidad.frase_modo(c.modo)}"

      "riesgo" ->
        donde = if lado(c) == "cerca", do: "o menos", else: "o más"
        que = Enum.map_join(c.peligros, ", ", &titulo_peligro/1)
        "A #{Cifras.cifra(c.cerca_m)} m #{donde} de: #{que}"

      "alcance" ->
        unidad = if c.modo == "auto", do: "min en auto", else: "km en línea recta"
        "#{cantidad(c)} #{unidad} de #{Cifras.cifra(c.lat, 4)}, #{Cifras.cifra(c.lon, 4)}"

      "competencia" when c.valor == 0 and c.op == "<=" ->
        "Ningún establecimiento de «#{c.giro}» a #{Cifras.cifra(c.radio_m)} m"

      "competencia" ->
        "Negocios de «#{c.giro}» a #{Cifras.cifra(c.radio_m)} m: #{cantidad(c)}"
    end
  end

  defp rel(%{valor: nil, op: op}, omision),
    do: "#{omision} #{if op in ~w(>= >), do: "o más", else: "o menos"}"

  defp rel(%{tipo: t} = c, _omision) when t in ~w(giro servicio), do: cantidad(c, " min")
  defp rel(%{tipo: "censo"} = c, _omision), do: cantidad(c, " %")
  defp rel(c, _omision), do: cantidad(c)

  defp cantidad(%{op: op, valor: v}, unidad \\ "") do
    n = Cifras.cifra(v) <> unidad

    case op do
      ">=" -> "#{n} o más"
      "<=" -> "#{n} o menos"
      ">" -> "más de #{n}"
      "<" -> "menos de #{n}"
    end
  end

  defp indicador(clave, %{"indicadores_zonas" => lista}),
    do: Enum.find_value(lista, clave, &(&1["indicador"] == clave && &1["nombre"]))

  defp indicador(clave, _catalogo), do: clave

  def titulo_peligro(clave), do: Map.get(Map.new(Cotejo.dibujables()), clave, clave)

  def titulo_servicio(clave) do
    Enum.find_value(Cotejo.servicios("pie"), clave, fn {c, _corto, titulo} ->
      c == clave && titulo
    end)
  end
end
