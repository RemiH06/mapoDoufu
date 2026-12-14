defmodule MapoWeb.BuscadorLive.Lugar do
  @moduledoc """
  De qué lugares habla la pregunta de /buscador (docs/producto/buscador.md): la zona
  del membrete y el hueco de municipios se siguen uno al otro, y la pregunta puede
  nombrar otro estado, una metrópoli o una colonia.
  """

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_event: 3]

  alias Mapo.MapoCore
  alias MapoWeb.ZonaSelector

  @doc "Qué estado y qué municipios da una zona, o por qué no sirve aquí."
  def contexto(%{"tipo" => "estado", "clave" => "ent:" <> ent}), do: {:ok, ent, []}

  def contexto(%{"tipo" => t, "estados" => [ent], "municipios" => [_ | _] = ms})
      when t in ~w(municipios metropoli),
      do: {:ok, ent, Enum.map(ms, & &1["cve_mun"])}

  def contexto(%{"tipo" => t}) when t in ~w(municipios metropoli),
    do:
      {:error,
       "Esa zona cruza estados y el buscador trabaja dentro de uno: elige los municipios de un solo estado."}

  def contexto(_zona),
    do:
      {:error,
       "El buscador va por municipio: elige un estado, un municipio o una metrópoli. Una colonia se escribe en la pregunta; un dibujo se ve en el Mapa o en el Perfil."}

  def poner_contexto(socket, zona, ent) do
    socket = assign(socket, zona: zona)

    if ent == socket.assigns.cve_ent,
      do: socket,
      else: assign(socket, cve_ent: ent, municipios: municipios_de(ent))
  end

  def estado_zona(nil), do: nil

  def estado_zona(cve_ent) do
    case ZonaSelector.resolver("ent:" <> cve_ent) do
      {:ok, zona} -> zona
      {:error, _} -> nil
    end
  end

  @doc """
  Lo que mapo_core entendió de `texto`, con la zona que pide la pregunta ya puesta:
  "en Oaxaca" cambia el estado y se vuelve a preguntar con sus municipios.
  """
  def entender(socket, texto) do
    case MapoCore.buscador_interpretar(texto, socket.assigns.cve_ent) do
      {:ok, %{"zona" => clave} = respuesta} when is_binary(clave) ->
        seguir_zona(socket, texto, respuesta)

      otra ->
        {socket, otra}
    end
  end

  defp seguir_zona(%{assigns: %{cve_ent: antes}} = socket, texto, respuesta) do
    with {:ok, zona} <- ZonaSelector.resolver(respuesta["zona"]),
         {:ok, ent, _muns} <- contexto(zona) do
      socket =
        socket
        |> poner_contexto(zona, ent)
        |> push_event("zona_elegida", %{geojson: zona["geojson"]})

      if ent == antes,
        do: {socket, {:ok, respuesta}},
        else: {socket, MapoCore.buscador_interpretar(texto, ent)}
    else
      {:error, motivo} -> {socket, {:ok, Map.update!(respuesta, "avisos", &[motivo | &1])}}
    end
  end

  @doc """
  Una pregunta sin municipios ("¿dónde pongo una florería?") toma los de la zona
  elegida; si los nombra, mandan los de la pregunta. Una lista de municipios no se
  hace con uno solo: va el estado entero.
  """
  def con_municipios_de_zona(%{"municipios" => []} = plantilla, socket) do
    with false <- is_binary(plantilla["colonia"]),
         {:ok, _ent, [_ | _] = muns} <-
           socket.assigns.zona && contexto(socket.assigns.zona),
         false <-
           plantilla["intencion"] == "listado" and plantilla["nivel"] == "municipio" and
             length(muns) == 1 do
      %{plantilla | "municipios" => muns}
    else
      _ -> plantilla
    end
  end

  def con_municipios_de_zona(plantilla, _socket), do: plantilla

  @doc """
  El hueco de municipios cambió a mano o con la pregunta: la zona lo sigue (sus
  municipios o, sin ninguno, el estado).
  """
  def sincronizar_zona(%{assigns: %{plantilla: plantilla, cve_ent: ent, zona: zona}} = socket)
      when is_binary(ent) do
    muns = plantilla["municipios"]

    actuales =
      case zona && contexto(zona) do
        {:ok, ^ent, ms} -> Enum.sort(ms)
        _ -> nil
      end

    if actuales == Enum.sort(muns) do
      socket
    else
      clave =
        if muns == [], do: "ent:" <> ent, else: "mun:" <> Enum.map_join(muns, ",", &(ent <> &1))

      case ZonaSelector.resolver(clave) do
        {:ok, nueva} ->
          socket
          |> assign(zona: nueva)
          |> push_event("zona_elegida", %{geojson: nueva["geojson"]})

        {:error, _} ->
          socket
      end
    end
  end

  def sincronizar_zona(socket), do: socket

  def municipios_de(nil), do: []

  def municipios_de(cve_ent) do
    case MapoCore.municipios(cve_ent) do
      {:ok, %{"features" => features}} ->
        features
        |> Enum.map(fn %{"properties" => p} -> {p["nomgeo"], p["cve_mun"]} end)
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  @doc "La plantilla con el nombre de su colonia, que mapo_core no manda ni el enlace trae."
  def nombrar_colonia(%{"colonia" => cve} = plantilla) when is_binary(cve) do
    case ZonaSelector.resolver("col:" <> cve) do
      {:ok, %{"nombre" => nombre}} -> Map.put(plantilla, "colonia_nombre", nombre)
      _ -> %{plantilla | "colonia" => nil}
    end
  end

  def nombrar_colonia(plantilla), do: plantilla
end
