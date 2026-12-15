defmodule MapoWeb.Metas do
  @moduledoc """
  Metas guiadas del acetato "Meta" de /mapa (sesión 29m, docs/producto/metas.md).

  Una plantilla arma los criterios que evalúa mapo_core (`/metas/evaluar`) y dice
  qué acetatos de apoyo poner. Cada criterio va por separado, con sí, no o sin dato
  en cada lugar; la intersección la arma quien consulta prendiendo y apagando
  criterios. Nunca un puntaje: lo que falta se cuenta aparte.

  Cada criterio tiene un solo valor editable. En los del censo y la densidad, vacío
  es "lo de la zona entera" (lo calcula mapo_core y lo dice en el texto).
  Las plantillas están en `MapoWeb.Metas.Plantillas`.
  """

  alias MapoWeb.Mapas.Cruce

  @plantillas MapoWeb.Metas.Plantillas.todas()

  # Donde vacío es "lo de la zona entera".
  @de_zona ~w(censo densidad calle)

  # Los criterios de un cruce no son de una plantilla: vienen de dos mapas
  # guardados (MapoWeb.Mapas.Cruce). No se elige en la lista.
  @cruce %{
    clave: "cruce",
    titulo: "Cruce de dos mapas",
    pregunta: "Qué lugares cumplen lo de un mapa y lo del otro.",
    punto: nil,
    giro: nil,
    nota:
      "Solo entran los criterios que se contestan con sí o no en cada lugar; lo que solo se pinta no cruza. Para cambiar un valor, cámbialo en su mapa y vuelve a cruzar.",
    criterios: [],
    apoyo: []
  }

  @por_clave Map.new([@cruce | @plantillas], &{&1.clave, &1})

  def plantillas, do: @plantillas

  @doc "Las opciones de un `select`, agrupadas: `[{grupo, [{titulo, clave}]}]`."
  def opciones do
    for {grupo, metas} <- MapoWeb.Metas.Plantillas.grupos(),
        do: {grupo, Enum.map(metas, &{&1.titulo, &1.clave})}
  end

  @doc "Si un criterio se puede dejar vacío: \"lo de la zona\"."
  def de_zona?(c), do: c.tipo in @de_zona

  @doc "Si se puede elegir en la lista de metas."
  def elegible?(clave), do: is_map_key(@por_clave, clave) and clave != "cruce"

  def plantilla(clave), do: @por_clave[clave]

  @doc "Los valores de omisión de una plantilla, como los lleva el formulario."
  def valores_iniciales(p),
    do: Map.new(p.criterios, &{&1.id, texto_valor(&1.valor)})

  defp texto_valor(nil), do: ""
  defp texto_valor(v) when is_float(v) and v == trunc(v), do: Integer.to_string(trunc(v))
  defp texto_valor(v), do: to_string(v)

  @doc """
  Lo que se escribió en el formulario, revisado: `{:ok, estado}` con los valores
  como números (o `nil`, "lo de la zona"), el giro y el punto; o `{:error, motivo}`.
  """
  def normalizar(p, valores, giro, punto) do
    with {:ok, vs} <- valores_validos(p, valores || %{}),
         {:ok, giro} <- giro_valido(p, giro),
         :ok <- punto_valido(p, punto) do
      {:ok, %{plantilla: p.clave, valores: vs, giro: giro, punto: punto}}
    end
  end

  defp valores_validos(p, valores) do
    Enum.reduce_while(p.criterios, {:ok, %{}}, fn c, {:ok, acc} ->
      case valor(c, valores[c.id]) do
        {:ok, v} -> {:cont, {:ok, Map.put(acc, c.id, v)}}
        :error -> {:halt, {:error, "#{c.etiqueta}: #{rango(c)}."}}
      end
    end)
  end

  defp valor(c, texto) do
    texto = String.trim(to_string(texto || ""))

    cond do
      texto == "" and c.tipo in @de_zona ->
        {:ok, nil}

      c[:opciones] ->
        case Integer.parse(texto) do
          {n, ""} -> if n in c.opciones, do: {:ok, n}, else: :error
          _ -> :error
        end

      true ->
        case Float.parse(String.replace(texto, ",", "")) do
          {n, ""} -> if dentro?(c, n), do: {:ok, entero_si_se_puede(n)}, else: :error
          _ -> :error
        end
    end
  end

  defp dentro?(%{tipo: "censo"}, n), do: n >= 0 and n <= 100
  defp dentro?(%{tipo: "calle", indicador: "temperatura"}, n), do: n >= 0 and n <= 80
  defp dentro?(%{tipo: "calle"}, n), do: n >= 0 and n <= 100
  defp dentro?(%{tipo: "densidad"}, n), do: n >= 0 and n <= 200_000
  defp dentro?(%{tipo: "competencia"}, n), do: n >= 0 and n <= 10_000 and n == trunc(n)
  defp dentro?(_c, n), do: n >= 1 and n <= 120

  defp rango(%{tipo: "calle", indicador: "temperatura"}),
    do: "de 0 a 80, o vacío para lo de la zona"

  defp rango(%{tipo: t}) when t in ~w(censo calle), do: "de 0 a 100, o vacío para lo de la zona"
  defp rango(%{tipo: "densidad"}), do: "de 0 a 200,000, o vacío para lo de la zona"
  defp rango(%{tipo: "competencia"}), do: "un entero de 0 a 10,000"
  defp rango(%{opciones: o}), do: "uno de #{Enum.join(o, ", ")}"
  defp rango(_c), do: "de 1 a 120 minutos"

  defp entero_si_se_puede(n) when n == trunc(n), do: trunc(n)
  defp entero_si_se_puede(n), do: n

  defp giro_valido(%{giro: nil}, _giro), do: {:ok, nil}

  defp giro_valido(_p, giro) do
    giro = String.trim(to_string(giro || ""))

    if giro != "" and String.length(giro) <= 60,
      do: {:ok, giro},
      else: {:error, "Escribe el giro (hasta 60 caracteres), como en Área por negocio."}
  end

  defp punto_valido(%{punto: {:requerido, que}}, nil),
    do: {:error, "Elige en el plano dónde está #{que}."}

  defp punto_valido(_p, _punto), do: :ok

  @doc "Los criterios para mapo_core; los que piden un punto que no se puso no van."
  def criterios(%{plantilla: "cruce", cruce: cruce}), do: Cruce.para_core(cruce)

  def criterios(%{plantilla: clave, valores: vs, giro: giro, punto: punto}) do
    p = plantilla(clave)

    for c <- p.criterios, !(c[:requiere_punto] && is_nil(punto)) do
      base = %{id: c.id, tipo: c.tipo, op: c.op}

      case c.tipo do
        "censo" ->
          Map.merge(base, %{proporcion: c.proporcion, valor: vs[c.id]})

        "densidad" ->
          Map.put(base, :valor, vs[c.id])

        "calle" ->
          Map.merge(base, %{indicador: c.indicador, valor: vs[c.id]})

        "servicio" ->
          Map.merge(base, %{servicio: c.servicio, modo: c.modo, valor: vs[c.id]})

        "alcance" ->
          {lat, lon} = punto
          {_, que} = p.punto

          Map.merge(base, %{modo: c.modo, lat: lat, lon: lon, valor: vs[c.id], punto: de(que)})

        "riesgo" ->
          Map.merge(base, %{peligros: c.peligros, cerca_m: vs[c.id]})

        "competencia" ->
          Map.merge(base, %{giro: c[:giro] || giro, radio_m: c.radio_m, valor: vs[c.id]})
      end
    end
  end

  defp de("el " <> resto), do: "del " <> resto
  defp de(que), do: "de " <> que

  ## Intersección

  @doc """
  Con los criterios `activos`, cuántos lugares y cuánta gente cumplen todos, y
  cuántos podrían cumplirlos pero les falta algún dato. `lugares` es una lista de
  `{personas, %{id => true | false | nil}}`.
  """
  def interseccion(lugares, activos) do
    {todos, falta} =
      Enum.reduce(lugares, {{0, 0}, {0, 0}}, fn {personas, k}, {todos, falta} ->
        valores = Enum.map(activos, &k[&1])

        cond do
          activos == [] or Enum.any?(valores, &(&1 == false)) -> {todos, falta}
          Enum.all?(valores, &(&1 == true)) -> {sumar(todos, personas), falta}
          true -> {todos, sumar(falta, personas)}
        end
      end)

    %{todos: contar(todos), falta: contar(falta)}
  end

  defp sumar({n, p}, personas), do: {n + 1, p + (personas || 0)}
  defp contar({n, p}), do: %{lugares: n, personas: p}

  ## URL

  @doc "Los parámetros de la URL de una meta puesta, con los criterios apagados."
  def a_url(nil, _fuera), do: []

  def a_url(%{plantilla: "cruce", cruce: cruce}, fuera),
    do: [meta: "cruce", cruce: Cruce.a_texto(cruce), meta_fuera: fuera_url(fuera)]

  def a_url(estado, fuera) do
    p = plantilla(estado.plantilla)

    [
      meta: estado.plantilla,
      meta_val:
        Enum.map_join(p.criterios, ",", &"#{&1.id}:#{texto_valor(estado.valores[&1.id])}"),
      meta_giro: estado.giro,
      meta_punto: punto_url(estado.punto),
      meta_fuera: fuera_url(fuera)
    ]
  end

  defp fuera_url(fuera), do: fuera != [] && Enum.join(fuera, ",")

  defp punto_url(nil), do: nil
  defp punto_url({lat, lon}), do: "#{Float.round(lat / 1, 5)},#{Float.round(lon / 1, 5)}"

  @doc """
  La meta de una URL: `{:ok, estado, fuera}` o `:error`. Lo que no pasa por
  `normalizar` (fuera de rango, punto fuera de México) se ignora entero.
  """
  def de_url(%{"meta" => "cruce"} = params) do
    with {:ok, cruce} <- Cruce.de_texto(params["cruce"]) do
      estado = %{plantilla: "cruce", valores: %{}, giro: nil, punto: nil, cruce: cruce}
      {:ok, estado, fuera_de_url(params, Enum.map(Cruce.para_core(cruce), & &1.id))}
    end
  end

  def de_url(%{"meta" => clave} = params) when is_binary(clave) do
    with %{} = p <- plantilla(clave),
         {:ok, punto} <- punto_de_url(params["meta_punto"]),
         {:ok, estado} <-
           normalizar(p, valores_de_url(p, params["meta_val"]), params["meta_giro"], punto) do
      {:ok, estado, fuera_de_url(params, Enum.map(p.criterios, & &1.id))}
    else
      _ -> :error
    end
  end

  def de_url(_params), do: :error

  defp fuera_de_url(params, ids),
    do: (params["meta_fuera"] || "") |> String.split(",") |> Enum.filter(&(&1 in ids))

  defp valores_de_url(p, texto) do
    leidos =
      for par <- String.split(texto || "", ","),
          [id, v] <- [String.split(par, ":", parts: 2)],
          into: %{},
          do: {id, v}

    Map.merge(valores_iniciales(p), leidos)
  end

  defp punto_de_url(nil), do: {:ok, nil}

  defp punto_de_url(texto) when is_binary(texto) do
    with [lat, lon] <- String.split(texto, ","),
         {lat, ""} when lat >= 14 and lat <= 33.5 <- Float.parse(lat),
         {lon, ""} when lon >= -119 and lon <= -85 <- Float.parse(lon) do
      {:ok, {lat, lon}}
    else
      _ -> :error
    end
  end

  defp punto_de_url(_texto), do: :error
end
