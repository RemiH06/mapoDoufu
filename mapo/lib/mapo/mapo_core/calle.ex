defmodule Mapo.MapoCore.Calle do
  @moduledoc "Lo de `Mapo.MapoCore` del acetato \"Calle a pie\" (docs/producto/caminabilidad.md)."

  import Mapo.MapoCore, only: [get: 3]

  @doc """
  Un indicador de caminabilidad (`banqueta`, `temperatura`, `cruces`...) por manzana o
  por AGEB de una zona, con `valor_choropleth` (`nil` sin dato), `nivel` y `pobtot`.
  Por manzana, una zona de más de 30,000 regresa 422 con el motivo.
  """
  def caminabilidad(indicador, zona),
    do: get("/caminabilidad", [indicador: indicador, zona: zona], receive_timeout: 60_000)

  @doc "Las metrópolis con calor, dosel y edificios por manzana: `%{\"metropolis\" => [%{\"nombre\" => _}]}`."
  def medidas, do: get("/caminabilidad/metropolis", [], receive_timeout: 10_000)

  @doc """
  A dónde acercar los edificios en 3D: `%{"centro" => [lon, lat]}`, donde vive más gente de lo
  que se ve de la zona. `nil` si ya hay gente en el centro del plano o no hay edificios a la
  vista. `vista`: `lat`, `lon` (el centro) y `oeste`, `sur`, `este`, `norte`.
  """
  def centro_3d(zona, vista),
    do: get("/caminabilidad/centro", [zona: zona] ++ vista, receive_timeout: 10_000)
end
