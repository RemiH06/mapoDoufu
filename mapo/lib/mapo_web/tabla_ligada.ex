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
      ausentes:
        tabla.ocultas |> MapSet.difference(MapSet.new(ocultas, clave)) |> Enum.sort()
    }
  end
end
