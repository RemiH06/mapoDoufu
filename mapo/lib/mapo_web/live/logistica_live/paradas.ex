defmodule MapoWeb.LogisticaLive.Paradas do
  @moduledoc """
  Lo que se lee de las paradas y la flota de /logistica: depósitos,
  entregas, cuántos vehículos, qué ruta pasa por cada parada y cómo se nombra.
  Funciones puras; las usan los eventos, el plano y la hoja.
  """

  def depositos(paradas), do: paradas |> Enum.filter(& &1.dep) |> Enum.sort_by(& &1.dep)

  def entregas(paradas), do: Enum.reject(paradas, & &1.dep)

  def num_paradas(paradas), do: length(entregas(paradas))

  def total_vehiculos(flota), do: flota |> Enum.map(& &1.n) |> Enum.sum()

  def ruta_de(_id, nil), do: nil

  def ruta_de(id, calculo) do
    Enum.find_index(calculo.rutas, fn r -> id in Enum.slice(r.ids, 1..-2//1) end)
  end

  def omitida?(_id, nil), do: false
  def omitida?(id, calculo), do: Enum.any?(calculo.omitidas, fn {o, _} -> o == id end)

  def etiqueta(%{dep: nil, id: id}), do: id
  def etiqueta(%{dep: dep}), do: "D#{dep}"

  def nombre(%{dep: nil, id: id}), do: "Parada #{id}"
  def nombre(%{dep: dep}), do: "Depósito #{dep}"

  def hora(min),
    do:
      "#{String.pad_leading("#{div(min, 60)}", 2, "0")}:#{String.pad_leading("#{rem(min, 60)}", 2, "0")}"
end
