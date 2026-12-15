defmodule MapoWeb.TablaLigada do
  @moduledoc """
  El estado de una tabla ligada al plano (docs/producto/tablas.md): qué
  renglones están elegidos y cuáles ocultos. Solo lleva claves; las filas son de
  quien la usa.

  - **Elegidas** es pasajero: sirve para verlas en el plano y para ocultarlas.
  - **Ocultas** es lo que la persona quitó de la vista. Nada se oculta solo y nada
    se borra: salen aparte, en "Oculto", y se regresan con "Mostrar".
  - **Traídas** son las elegidas en el plano que no cabían en la lista. Se quedan
    en la tabla aunque se suelten, para que el renglón no salte.
  """

  defstruct elegidas: MapSet.new(),
            ocultas: MapSet.new(),
            traidas: MapSet.new(),
            abierta?: false

  def nueva(ocultas \\ []), do: %__MODULE__{ocultas: MapSet.new(ocultas)}

  @doc "Elige o suelta un renglón. `listada?`: si ya estaba a la vista en la tabla."
  def alternar(tabla, clave, listada?) do
    cond do
      clave in tabla.ocultas ->
        tabla

      clave in tabla.elegidas ->
        %{tabla | elegidas: MapSet.delete(tabla.elegidas, clave)}

      true ->
        traidas = if listada?, do: tabla.traidas, else: MapSet.put(tabla.traidas, clave)
        %{tabla | elegidas: MapSet.put(tabla.elegidas, clave), traidas: traidas}
    end
  end

  @doc "Elige todas las de la lista; si ya lo estaban, las suelta."
  def alternar_todas(tabla, claves) do
    claves = MapSet.new(claves)

    if MapSet.subset?(claves, tabla.elegidas),
      do: %{tabla | elegidas: MapSet.difference(tabla.elegidas, claves)},
      else: %{tabla | elegidas: MapSet.union(tabla.elegidas, claves)}
  end

  def soltar(tabla), do: %{tabla | elegidas: MapSet.new()}

  def ocultar(tabla) do
    %{
      tabla
      | ocultas: MapSet.union(tabla.ocultas, tabla.elegidas),
        traidas: MapSet.difference(tabla.traidas, tabla.elegidas),
        elegidas: MapSet.new()
    }
  end

  def mostrar(tabla, :todas), do: %{tabla | ocultas: MapSet.new(), abierta?: false}

  def mostrar(tabla, clave) do
    ocultas = MapSet.delete(tabla.ocultas, clave)
    %{tabla | ocultas: ocultas, abierta?: tabla.abierta? and MapSet.size(ocultas) > 0}
  end

  def desplegar(tabla), do: %{tabla | abierta?: not tabla.abierta?}

  @doc """
  Con filas nuevas (otro criterio), se suelta lo que ya no está. Lo oculto se
  queda: puede volver a salir con otro criterio.
  """
  def depurar(tabla, claves) do
    elegidas = MapSet.intersection(tabla.elegidas, MapSet.new(claves))
    %{tabla | elegidas: elegidas, traidas: MapSet.intersection(tabla.traidas, elegidas)}
  end

  @doc "Suelta y olvida lo que no es de `claves`: con otra zona, sus lugares ya no existen."
  def limitar(tabla, claves) do
    claves = MapSet.new(claves)
    %{depurar(tabla, claves) | ocultas: MapSet.intersection(tabla.ocultas, claves)}
  end

  @doc """
  Aplica lo que se hizo en la tabla. `listadas` son las claves a la vista. Regresa
  la tabla y la clave recién elegida, si la hubo: el plano o el renglón van a ella.
  """
  def aplicar(tabla, accion, params, listadas)

  def aplicar(tabla, "elegir", %{"clave" => clave} = params, listadas) do
    # `solo`: el toque también abrió una ficha; elige, pero no suelta.
    if params["solo"] == true and clave in tabla.elegidas do
      {tabla, clave}
    else
      tabla = alternar(tabla, clave, clave in listadas)
      {tabla, if(clave in tabla.elegidas, do: clave)}
    end
  end

  def aplicar(tabla, "todas", _params, listadas), do: {alternar_todas(tabla, listadas), nil}
  def aplicar(tabla, "soltar", _params, _listadas), do: {soltar(tabla), nil}
  def aplicar(tabla, "ocultar", _params, _listadas), do: {ocultar(tabla), nil}
  def aplicar(tabla, "desplegar", _params, _listadas), do: {desplegar(tabla), nil}

  def aplicar(tabla, "mostrar", params, _listadas),
    do: {mostrar(tabla, params["clave"] || :todas), nil}

  @doc "Lo que el plano necesita saber de la tabla."
  def para_plano(tabla) do
    %{
      elegidas: Enum.sort(tabla.elegidas),
      ocultas: Enum.sort(tabla.ocultas),
      tenues: tabla.abierta?
    }
  end

  # --- El enlace ---

  # 13 caracteres por AGEB: con más, hay navegadores y correos que cortan el enlace.
  @max_en_enlace 30

  def max_en_enlace, do: @max_en_enlace
  def en_enlace?(ocultas), do: Enum.count(ocultas) <= @max_en_enlace

  @doc "Todo lo oculto, quepa o no en el enlace: así va en un mapa guardado."
  def juntas(ocultas), do: ocultas |> Enum.sort() |> Enum.join(",")

  @doc """
  Lo oculto para el enlace, o nil. Lo que no cabe va como `mapa` si el mapa abierto
  guarda (`guardadas`) justo eso.
  """
  def a_enlace(%{ocultas: ocultas}, guardadas) do
    cond do
      Enum.empty?(ocultas) -> nil
      en_enlace?(ocultas) -> juntas(ocultas)
      guardadas == juntas(ocultas) -> "mapa"
      true -> nil
    end
  end

  @doc "Las claves ocultas de un enlace que cumplen `forma`; lo raro se ignora."
  def de_enlace("mapa", guardadas, forma), do: claves(guardadas, forma)

  def de_enlace(texto, _guardadas, forma),
    do: Enum.take(claves(texto, forma), @max_en_enlace)

  defp claves(texto, forma) when is_binary(texto),
    do: texto |> String.split(",", trim: true) |> Enum.filter(&(&1 =~ forma)) |> Enum.uniq()

  defp claves(_texto, _forma), do: []

  @doc """
  Parte las filas, en su orden: las que se listan (las primeras `max` sin
  ocultar, más las traídas del plano), las ocultas, y las claves ocultas que no
  están entre las filas.
  """
  def partir(tabla, filas, max, clave \\ & &1["cvegeo"]) do
    {ocultas, visibles} = Enum.split_with(filas, &(clave.(&1) in tabla.ocultas))
    {primeras, resto} = Enum.split(visibles, max)

    %{
      listadas: primeras ++ Enum.filter(resto, &(clave.(&1) in tabla.traidas)),
      visibles: length(visibles),
      ocultas: ocultas,
      ausentes: tabla.ocultas |> MapSet.difference(MapSet.new(ocultas, clave)) |> Enum.sort()
    }
  end
end
