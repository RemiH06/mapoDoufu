defmodule MapoWeb.LogisticaLive.Formato do
  @moduledoc """
  Cómo se dicen las cifras de /logistica en las dos herramientas (rutas y
  zona de reparto): pesos en rango, duraciones, plurales, y cómo se leen los
  números que escribe la persona.
  """

  import MapoWeb.Cifras

  def rango_pesos(a, b) when a == b, do: pesos(a)
  def rango_pesos(a, b), do: "#{pesos(a)} a #{pesos(b)}"

  def duracion(min) when is_number(min) do
    m = round(min)

    if m < 60,
      do: "#{m} min",
      else: "#{div(m, 60)} h #{String.pad_leading("#{rem(m, 60)}", 2, "0")} min"
  end

  def duracion(_), do: "sin dato"

  def plural(1, uno, _), do: "1 #{uno}"
  def plural(n, _, varios), do: "#{n} #{varios}"

  def mayuscula(nil), do: nil

  def mayuscula(texto) do
    {primera, resto} = String.split_at(texto, 1)
    String.upcase(primera) <> resto
  end

  def entero_o(v, _defecto) when is_integer(v), do: v

  def entero_o(v, defecto) do
    case Integer.parse(to_string(v || "")) do
      {n, ""} -> n
      _ -> defecto
    end
  end

  def decimal(v, defecto) do
    case Float.parse(to_string(v || "")) do
      {f, _} when f >= 0.5 and f <= 100 -> Float.round(f, 1)
      _ -> defecto
    end
  end
end
