defmodule MapoWeb.MapaLive.Cobertura do
  @moduledoc """
  Qué tanto de la zona tiene dato cada acetato de /mapa, dicho antes de ponerlo
  (docs/producto/datos.md). Sale de `datos_cobertura` de mapo_core: de cada
  fuente, en cuántos municipios de la zona hay dato. Las fuentes de cada acetato
  son las de `MapoWeb.InventarioLive.Usos`.

  En la charola, un acetato dice «sin dato aquí» si ninguna de sus fuentes tiene
  nada en la zona, y «en parte» si ninguna la cubre completa. La cinta nombra las
  fuentes que faltan o que solo están en algunos municipios, con enlace a /datos.
  La isócrona, la meta y tus datos no llevan aviso: no salen de una fuente por
  lugar. Si mapo_core no responde, no se dice nada: el aviso ayuda, no estorba.
  """

  use MapoWeb, :html

  import Phoenix.LiveView, only: [start_async: 3]

  alias Mapo.MapoCore
  alias MapoWeb.InventarioLive.Usos

  # Acetato => su uso en el catálogo de /datos.
  @uso %{
    "coropleta" => :censo,
    "grados" => :grados,
    "calle" => :calle,
    "vivienda" => :vivienda,
    "voronoi" => :negocios,
    "zonas" => :zonas,
    "transporte" => :transporte,
    "servicios" => :servicios,
    "coloreado" => :municipios,
    "riesgos" => :riesgos
  }

  @doc "Pide la cobertura de la zona; `recibir/2` la guarda cuando llega."
  def pedir(socket, zona) do
    cvegeos = Enum.map(zona["municipios"] || [], & &1["cvegeo"])
    socket = assign(socket, cobertura: nil)

    if cvegeos == [],
      do: socket,
      else:
        start_async(socket, :cobertura, fn -> {cvegeos, MapoCore.inventario_zona(cvegeos)} end)
  end

  @doc "Guarda la respuesta solo si es de la zona que sigue puesta."
  def recibir(socket, {:ok, {cvegeos, {:ok, cobertura}}}) do
    actual = Enum.map((socket.assigns.zona || %{})["municipios"] || [], & &1["cvegeo"])
    if actual == cvegeos, do: assign(socket, cobertura: cobertura), else: socket
  end

  def recibir(socket, _), do: socket

  @doc "`:todo`, `:parte`, `:nada` o `nil` (sin aviso) de un acetato."
  def estado(cobertura, capa), do: estado_lista(fuentes(cobertura, capa), cobertura)

  @doc "Lo mismo para una lista de fuentes del catálogo (una capa de \"Añadir capa\")."
  def estado_de_fuentes(nil, _claves), do: nil

  def estado_de_fuentes(cobertura, claves),
    do:
      estado_lista(
        for(k <- claves, n = cobertura["fuentes"][k], is_integer(n), do: {k, n}),
        cobertura
      )

  defp estado_lista(lista, cobertura) do
    case lista do
      [] ->
        nil

      lista ->
        mas = lista |> Enum.map(&elem(&1, 1)) |> Enum.max()

        cond do
          mas == 0 -> :nada
          mas >= cobertura["municipios"] -> :todo
          true -> :parte
        end
    end
  end

  @doc "Lo que dice la pestaña de un acetato que no está puesto."
  def rotulo(cobertura, capa) do
    case estado(cobertura, capa) do
      :nada -> "sin dato aquí"
      :parte -> "en parte"
      _ -> "en la charola"
    end
  end

  attr :cobertura, :map, default: nil
  attr :capa, :string, required: true
  attr :zona, :map, default: nil

  @doc "En la cinta: qué fuentes del acetato faltan o están a medias en la zona."
  def aviso(assigns) do
    c = assigns.cobertura
    faltan = for {k, n} <- fuentes(c, assigns.capa), n < c["municipios"], do: {k, n}

    assigns =
      assign(assigns,
        estado: estado(c, assigns.capa),
        nada: for({k, 0} <- faltan, do: c["nombres"][k]),
        medias: for({k, n} <- faltan, n > 0, do: {c["nombres"][k], n}),
        lugar: lugar(assigns.zona)
      )

    ~H"""
    <p :if={@estado in [:nada, :parte] or @nada != []} class="cobertura" role="note">
      <b :if={@estado == :nada}>Esta zona no tiene dato para este acetato.</b>
      <span :if={@estado != :nada and @nada != []}>Sin dato aquí: {Enum.join(@nada, ", ")}.</span>
      <span :for={{nombre, n} <- @medias}>
        {nombre}: en {n} de {@cobertura["municipios"]} municipios.
      </span>
      <.link navigate={~p"/datos?#{[lugar: @lugar]}"}>Qué hay en este lugar</.link>
    </p>
    """
  end

  defp fuentes(nil, _), do: []

  defp fuentes(cobertura, capa) do
    case @uso[capa] do
      nil -> []
      uso -> for k <- Usos.fuentes_de(uso), n = cobertura["fuentes"][k], is_integer(n), do: {k, n}
    end
  end

  # El lugar de /datos: el estado de la zona y, si es un solo municipio, ese.
  defp lugar(%{"municipios" => [m]}), do: m["cvegeo"]
  defp lugar(%{"estados" => [ent | _]}), do: ent
  defp lugar(_), do: ""
end
