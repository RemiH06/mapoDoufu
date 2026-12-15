defmodule MapoWeb.Mapas.Seguir do
  @moduledoc """
  Un mapa que sigue a otro (docs/producto/mapas-guardados.md, "Mapas ligados").
  Aquí se parten los parámetros de un mapa en lo que se puede seguir por separado
  (la zona, cada acetato, lo oculto) y se decide qué trae cada quien.

  Es una mezcla de tres: lo que tiene el mapa, lo que tiene el original y `base`,
  cómo estaba el original la última vez que se trajo. Si el mapa ya no es igual a
  `base`, esa parte se tocó y es suya; si el original ya no es igual, cambió.

  Ligar siempre hace un mapa nuevo, así que no puede haber ciclos.
  """

  alias Mapo.Mapas
  alias Mapo.Mapas.{Mapa, Versiones}
  alias MapoWeb.Mapas.Combinar

  # Los planes juntos no se editan ni tienen "Guardar en mapa".
  @vistas ~w(buscador mapa logistica)

  # Cómo se está viendo, no qué dice el mapa: no se sigue ni cuenta como tocado.
  # `q` es el texto de la pregunta; lo que se calcula es la plantilla.
  @pasajeras ~w(ver ficha rutas q c_orden meta_orden)

  # Cada lista de ocultas y las claves que la sostienen.
  @ocultas %{
    "ocultas" => ~w(que),
    "c_ocultas" => ~w(candidatas),
    "meta_ocultas" => ~w(meta),
    "ocultos" => ~w(tabla stabla)
  }

  @nombres %{
    "oculto" => "Lo oculto",
    "pregunta" => "La pregunta y sus criterios",
    "lugares" => "Las paradas o la zona de reparto",
    "flota" => "La flota y las opciones"
  }

  def se_sigue?(%Mapa{vista: vista}), do: vista in @vistas

  def nombre(parte), do: @nombres[parte] || Combinar.nombre(parte)

  @doc "Las partes que se pueden seguir, en el orden en que se listan."
  def partes("mapa"), do: ["zona"] ++ Combinar.acetatos() ++ ["oculto"]
  def partes("buscador"), do: ~w(zona pregunta oculto)
  def partes("logistica"), do: ~w(lugares flota)

  @doc "Las que tiene puestas un mapa."
  def puestas(%Mapa{} = m) do
    tiene = partir(m.vista, m.params)
    Enum.filter(partes(m.vista), &Map.has_key?(tiene, &1))
  end

  @doc "Los parámetros por parte; los pasajeros no van."
  def partir(vista, params) do
    params
    |> Enum.group_by(fn {clave, _} -> parte(vista, clave, params) end)
    |> Map.delete(nil)
    |> Map.new(fn {parte, pares} -> {parte, Map.new(pares)} end)
  end

  defp parte(_vista, clave, _params) when clave in @pasajeras, do: nil
  defp parte(_vista, clave, _params) when is_map_key(@ocultas, clave), do: "oculto"

  # En un listado `orden` es parte de la pregunta; en las zonas, cómo va la tabla.
  defp parte("buscador", "orden", %{"que" => "donde_poner"}), do: nil
  defp parte("buscador", clave, _params) when clave in ~w(zona colonia punto), do: "zona"
  defp parte("buscador", _clave, _params), do: "pregunta"

  defp parte("logistica", clave, _params) when clave in ~w(modo paradas zona deposito),
    do: "lugares"

  defp parte("logistica", _clave, _params), do: "flota"

  defp parte("mapa", "zona", _params), do: "zona"
  # Las zonas fijas son de la tabla que esté abierta.
  defp parte("mapa", "fijas", p), do: if(p["tabla"], do: "riesgos", else: "servicios")
  defp parte("mapa", clave, _params), do: Combinar.acetato_de(clave)

  # --- Cómo va cada parte ---

  @doc "El original, si todavía se puede ver; `nil` si no, sin decir por qué."
  def original(scope, %Mapa{sigue: %{}, sigue_id: id}) when id != nil,
    do: Mapas.obtener(scope, id)

  def original(_scope, _mapa), do: nil

  @doc """
  Cada parte con cómo va: `:igual`, `:propia` (no se sigue o se tocó aquí) o
  `:cambio` (el original trae otra cosa). Sin original no hay cambios.
  """
  def estados(%Mapa{sigue: %{"base" => base, "propias" => propias}} = mapa, original) do
    mios = partir(mapa.vista, mapa.params)
    suyos = if original, do: partir(mapa.vista, original.params), else: base

    {estados, _zona_propia?} =
      Enum.map_reduce(partes(mapa.vista), false, fn parte, zona_propia? ->
        # Lo oculto son lugares de la zona: en otra zona no dice nada.
        no_se_sigue? = parte in propias or (parte == "oculto" and zona_propia?)
        estado = estado(mios[parte], suyos[parte], base[parte], no_se_sigue?)
        {{parte, estado}, zona_propia? or (parte == "zona" and estado == :propia)}
      end)

    for {parte, _} = e <- estados, mios[parte] || suyos[parte] || base[parte], do: e
  end

  defp estado(_mia, _suya, _base, true), do: :propia
  defp estado(igual, igual, _base, _), do: :igual
  defp estado(base, _suya, base, _), do: :cambio
  defp estado(_mia, _suya, _base, _), do: :propia

  def cambios(estados), do: for({parte, :cambio} <- estados, do: parte)

  @doc "Si a esta parte propia se le puede regresar lo del original."
  def vuelve?(estados, "oculto"), do: List.keyfind(estados, "zona", 0) != {"zona", :propia}
  def vuelve?(_estados, _parte), do: true

  # --- Ligar, traer y volver ---

  @doc """
  Un mapa nuevo de la cuenta que sigue al mapa `id` en todo menos en `propias`,
  que empiezan iguales.
  """
  def crear(scope, id, nombre, propias) do
    original = Mapas.obtener(scope, id)

    cond do
      is_nil(original) or not se_sigue?(original) ->
        {:error, "Ese mapa ya no se puede seguir."}

      puestas(original) -- ["oculto" | propias] == [] ->
        {:error, "Sigue al menos una parte. Para no seguir ninguna, haz una copia."}

      true ->
        Mapas.seguir(scope, original, nombre, %{
          "nombre" => original.nombre,
          "propias" => Enum.filter(partes(original.vista), &(&1 in propias)),
          "base" => original.vista |> partir(original.params) |> Map.drop(propias)
        })
    end
  end

  @doc "Trae lo que cambió en el original. Lo propio se queda."
  def traer(scope, id) do
    con_original(scope, id, fn mapa, original ->
      poner(mapa, original, mapa.sigue["propias"], cambios(estados(mapa, original)))
    end)
  end

  @doc "Regresa una parte propia a lo del original, y desde ahí la sigue."
  def volver(scope, id, parte) do
    con_original(scope, id, fn mapa, original ->
      estados = estados(mapa, original)

      if List.keyfind(estados, parte, 0) == {parte, :propia} and vuelve?(estados, parte),
        do: poner(mapa, original, mapa.sigue["propias"] -- [parte], [parte]),
        else: {:error, "Esa parte ya sigue al original."}
    end)
  end

  # Los dos se leen otra vez: pudo cambiar el mapa en otra pestaña o perderse el acceso.
  defp con_original(scope, id, f) do
    with %Mapa{sigue: %{}} = mapa <- Mapas.obtener(scope, id),
         %Mapa{} = original <- original(scope, mapa),
         {%{} = params, sigue} <- f.(mapa, original) do
      Mapas.traer(scope, mapa, params, Versiones.de(mapa.vista, params), sigue)
    else
      {:error, mensaje} -> {:error, mensaje}
      _ -> {:error, "Ya no se puede ver el original. Este mapa se queda como está."}
    end
  end

  defp poner(mapa, original, propias, traer) do
    mios = partir(mapa.vista, mapa.params)
    suyos = partir(mapa.vista, original.params)
    tocadas = for {parte, :propia} <- estados(mapa, original), parte not in traer, do: parte

    partes = mios |> Map.drop(traer) |> Map.merge(Map.take(suyos, traer))

    params =
      mapa.params
      |> Map.reject(fn {clave, _} -> parte(mapa.vista, clave, mapa.params) end)
      |> then(&Enum.reduce(Map.values(partes), &1, fn p, junto -> Map.merge(junto, p) end))
      |> texto_de_la_pregunta(traer, original, misma_pregunta?(partes, suyos))
      |> sin_sueltas()

    # De lo tocado se conserva la base vieja: si se deshace a mano, se vuelve a seguir.
    base = suyos |> Map.drop(tocadas) |> Map.merge(Map.take(mapa.sigue["base"], tocadas))

    {params,
     %{"nombre" => original.nombre, "propias" => propias, "base" => Map.drop(base, propias)}}
  end

  defp misma_pregunta?(a, b), do: Map.take(a, ~w(zona pregunta)) == Map.take(b, ~w(zona pregunta))

  # "Florerías en Zapopan" no sirve si la zona es otra: se queda la plantilla sola.
  defp texto_de_la_pregunta(params, traer, original, misma?) do
    cond do
      "pregunta" not in traer and "zona" not in traer -> params
      misma? and original.params["q"] -> Map.put(params, "q", original.params["q"])
      true -> Map.delete(params, "q")
    end
  end

  # Lo oculto de un acetato que el original quitó.
  defp sin_sueltas(params) do
    Map.reject(params, fn {clave, _} ->
      sosten = @ocultas[clave]
      sosten != nil and not Enum.any?(sosten, &params[&1])
    end)
  end
end
