defmodule MapoWeb.RiesgosLive.Campos do
  @moduledoc """
  Lo que se lee de un enlace de riesgos: la zona (también la de los enlaces de
  antes de la 29b), qué tan cerca contar la gente (metros) y hasta dónde buscar
  lo que ha pasado alrededor (kilómetros: sismos, volcanes, ciclones;
  `MapoWeb.Eventos`). Lo usan la tabla de Riesgos en /mapa y la redirección de
  /riesgos. Ver docs/producto/vista-riesgos.md y docs/producto/citar.md.
  """

  alias MapoWeb.Eventos

  @cercas [
    {"250 m", "250"},
    {"500 m", "500"},
    {"1 km", "1000"},
    {"2 km", "2000"},
    {"5 km", "5000"}
  ]
  @cercas_validas Enum.map(@cercas, &elem(&1, 1))

  def cercas_validas, do: @cercas_validas

  def cerca(valor) when valor in @cercas_validas, do: {:ok, String.to_integer(valor)}
  def cerca(_), do: {:error, "Elige qué tan cerca contar."}

  def alrededor(valor) do
    if valor in Eventos.alrededores_validos(),
      do: {:ok, String.to_integer(valor)},
      else: {:error, "Elige hasta dónde buscar sismos, volcanes y ciclones."}
  end

  @doc """
  La zona de un enlace: `{:circulo, lon, lat, km}`, `{:zona, clave}` o `nil`. Los
  enlaces de antes de la 29b (`modo=municipio` con `ent` y `mun`, o
  `modo=circulo` con `lat`, `lon` y `radio`) se leen como su clave de zona: ya
  hay citas con ellos.
  """
  def clave_de_url(%{"zona" => "cir:" <> resto}) do
    with [lon, lat, radio] <- String.split(resto, ","),
         {lon, ""} <- Float.parse(lon),
         {lat, ""} <- Float.parse(lat),
         {radio, ""} <- Float.parse(radio) do
      {:circulo, lon, lat, to_string(radio / 1000)}
    else
      _ -> nil
    end
  end

  def clave_de_url(%{"zona" => clave}) when is_binary(clave), do: {:zona, clave}

  def clave_de_url(%{"modo" => "circulo"} = params) do
    with {lat, ""} <- Float.parse(params["lat"] || ""),
         {lon, ""} <- Float.parse(params["lon"] || "") do
      {:circulo, lon, lat, params["radio"] || ""}
    else
      _ -> nil
    end
  end

  def clave_de_url(%{"ent" => ent, "mun" => mun}) when is_binary(ent) and is_binary(mun) do
    if String.match?(ent, ~r/^\d{2}$/) and String.match?(mun, ~r/^\d{3}$/),
      do: {:zona, "mun:#{ent}#{mun}"},
      else: nil
  end

  def clave_de_url(_params), do: nil
end
