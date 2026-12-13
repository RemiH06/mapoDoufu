defmodule MapoWeb.MapaLive.Rubros do
  @moduledoc """
  El giro en las cintas de /mapa: el catálogo de rubros del buscador (se pide una
  vez, al abrir una cinta con giro) y a qué cinta va lo que se elige en el menú
  (`MapoWeb.MenuRubros`).
  """

  import Phoenix.Component, only: [assign: 2, to_form: 2]

  alias Mapo.MapoCore
  alias MapoWeb.MapaLive.Zonas

  def cargar(%{assigns: %{elegida: e}} = socket) when e in ~w(voronoi meta zonas),
    do: catalogo(socket)

  def cargar(socket), do: socket

  @doc "Deja el catálogo en `@rubros_catalogo`; si mapo_core no responde, sigue en nil."
  def catalogo(%{assigns: %{rubros_catalogo: nil}} = socket) do
    case MapoCore.buscador_catalogo() do
      {:ok, %{"sectores" => _} = catalogo} -> assign(socket, rubros_catalogo: catalogo)
      _ -> socket
    end
  end

  def catalogo(socket), do: socket

  @doc """
  Un rubro o sector del menú (`rubro:CLAVE`, `sector:CLAVE`) en la cinta abierta:
  el de la meta, el de las zonas candidatas (que se calculan al elegirlo) o el del
  área por negocio. mapo_core reconoce el nombre (rubros.py).
  """
  def elegir(socket, que) do
    case {nombre(socket.assigns.rubros_catalogo, que), socket.assigns.elegida} do
      {nil, _} ->
        socket

      {nombre, "meta"} ->
        assign(socket, meta_giro: nombre)

      {_nombre, "zonas"} ->
        Zonas.elegir(socket, que)

      {nombre, _} ->
        assign(socket, voronoi_form: to_form(%{"clase_actividad" => nombre}, as: "voronoi_capa"))
    end
  end

  @doc "El nombre de `rubro:CLAVE` o `sector:CLAVE`, o nil si no está en el catálogo."
  def nombre(%{"sectores" => sectores}, "sector:" <> clave),
    do: Enum.find_value(sectores, &(&1["sector"] == clave && &1["nombre"]))

  def nombre(%{"sectores" => sectores}, "rubro:" <> clave) do
    sectores
    |> Enum.flat_map(& &1["rubros"])
    |> Enum.find_value(&(&1["rubro"] == clave && &1["nombre"]))
  end

  def nombre(_catalogo, _que), do: nil

  @doc "Si el giro es del sector público: se cuentan unidades, no negocios."
  def de_gobierno?(_catalogo, "sector:gobierno_y_seguridad"), do: true

  def de_gobierno?(%{"sectores" => sectores}, "rubro:" <> clave),
    do:
      Enum.any?(
        sectores,
        &(&1["sector"] == "gobierno_y_seguridad" and
            Enum.any?(&1["rubros"], fn r -> r["rubro"] == clave end))
      )

  def de_gobierno?(_catalogo, _que), do: false
end
