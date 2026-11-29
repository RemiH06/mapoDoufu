defmodule MapoWeb.Agente do
  @moduledoc """
  El navegador y el sistema de un `User-Agent`, para reconocer una sesión
  ("Firefox en Windows"). Es una pista, no una prueba: el cliente lo escribe.
  """

  @navegadores [
    {"Edg/", "Edge"},
    {"OPR/", "Opera"},
    {"SamsungBrowser/", "Samsung Internet"},
    {"Firefox/", "Firefox"},
    {"Chrome/", "Chrome"},
    {"Safari/", "Safari"}
  ]
  @sistemas [
    {"Android", "Android"},
    {"iPhone", "iPhone"},
    {"iPad", "iPad"},
    {"Windows", "Windows"},
    {"Mac OS X", "macOS"},
    {"CrOS", "ChromeOS"},
    {"Linux", "Linux"}
  ]

  @doc """
      iex> MapoWeb.Agente.resumir("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0")
      "Firefox en Windows"
      iex> MapoWeb.Agente.resumir(nil)
      "Navegador desconocido"
  """
  def resumir(nil), do: "Navegador desconocido"

  def resumir(agente) do
    nav = buscar(agente, @navegadores) || "Navegador"
    sis = buscar(agente, @sistemas)
    if sis, do: "#{nav} en #{sis}", else: nav
  end

  defp buscar(agente, lista),
    do:
      Enum.find_value(lista, fn {marca, nombre} -> String.contains?(agente, marca) && nombre end)
end
