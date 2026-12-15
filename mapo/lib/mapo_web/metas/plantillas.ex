defmodule MapoWeb.Metas.Plantillas do
  @moduledoc """
  Las metas guiadas que se pueden elegir (docs/producto/metas.md), por grupo: qué pregunta
  contesta cada una, sus criterios con su valor de omisión, la nota con lo que no
  dice y los acetatos de apoyo. Qué se hace con ellas está en `MapoWeb.Metas`.
  """

  alias MapoWeb.Metas.{Calle, Gente, Negocios, Vivir}

  @grupos [
    {"Negocios", Negocios.todas()},
    {"Dónde vivir", Vivir.todas()},
    {"Qué le falta a la gente", Gente.todas()},
    {"La calle", Calle.todas()}
  ]

  def grupos, do: @grupos

  def todas, do: Enum.flat_map(@grupos, fn {_nombre, metas} -> metas end)
end
