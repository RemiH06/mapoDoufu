defmodule MapoWeb.Cifras do
  @moduledoc """
  Cifras y fechas para leer en pantalla. Por omisión, separador de miles con
  coma y punto decimal, como se escriben en México; cada cuenta puede pedir
  otros separadores y otra forma de fecha (MapoWeb.Preferencias).
  """

  alias MapoWeb.Preferencias

  @doc """
  Un entero va tal cual y un flotante con un decimal, salvo que se pida
  otra cantidad de decimales.

      iex> MapoWeb.Cifras.cifra(1385629)
      "1,385,629"
      iex> MapoWeb.Cifras.cifra(632.0584, 2)
      "632.06"
  """
  def cifra(v) when is_integer(v), do: v |> Integer.to_string() |> miles()
  def cifra(v) when is_float(v), do: cifra(v, 1)
  def cifra(v), do: to_string(v)

  def cifra(v, decimales) when is_number(v),
    do: (v / 1) |> :erlang.float_to_binary(decimals: decimales) |> miles()

  # Miles y decimal de cada opción de `cifras`. El espacio es el angosto que no
  # se parte (U+202F), el mismo que usa Intl en fr-FR.
  defp separadores do
    case Preferencias.actuales().cifras do
      "punto" -> {".", ","}
      "espacio" -> {" ", ","}
      _ -> {",", "."}
    end
  end

  defp miles(texto) do
    {sep_miles, sep_decimal} = separadores()

    {signo, texto} =
      case texto do
        "-" <> resto -> {"-", resto}
        resto -> {"", resto}
      end

    [entero | decimales] = String.split(texto, ".")

    entero =
      entero
      |> String.reverse()
      |> String.graphemes()
      |> Enum.chunk_every(3)
      |> Enum.join(String.reverse(sep_miles))
      |> String.reverse()

    signo <> Enum.join([entero | decimales], sep_decimal)
  end

  @doc """
  Pesos redondeados al entero, con signo; sin valor, "sin dato".

      iex> MapoWeb.Cifras.pesos(1234.6)
      "$1,235"
      iex> MapoWeb.Cifras.pesos(nil)
      "sin dato"
  """
  def pesos(nil), do: "sin dato"
  def pesos(v), do: "$" <> cifra(round(v))

  @meses ~w(enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre)

  @doc """
  El mes de una fecha ISO, como se dice: "diciembre de 2024".

      iex> MapoWeb.Cifras.mes("2024-12-31")
      "diciembre de 2024"
  """
  def mes(<<anio::binary-size(4), "-", m::binary-size(2), _::binary>>),
    do: "#{Enum.at(@meses, String.to_integer(m) - 1)} de #{anio}"

  @doc """
  Una fecha (o el día de un `DateTime`, en la hora del centro de México) en la
  forma que pidió la cuenta: "29 de noviembre de 2026", "2026-11-29" o "29/11/2026".

      iex> MapoWeb.Cifras.fecha(~D[2026-11-29])
      "29 de noviembre de 2026"
  """
  def fecha(%DateTime{} = dt), do: dt |> DateTime.add(-6 * 3600) |> DateTime.to_date() |> fecha()
  def fecha(%NaiveDateTime{} = dt), do: dt |> DateTime.from_naive!("Etc/UTC") |> fecha()

  def fecha(%Date{} = d) do
    case Preferencias.actuales().fechas do
      "iso" -> Date.to_iso8601(d)
      "corta" -> Calendar.strftime(d, "%d/%m/%Y")
      _ -> "#{d.day} de #{Enum.at(@meses, d.month - 1)} de #{d.year}"
    end
  end

  def fecha(<<_::binary-size(10)>> = iso), do: iso |> Date.from_iso8601!() |> fecha()
  def fecha(nil), do: nil

  @doc "Fecha y hora del centro de México (UTC-6, sin horario de verano desde 2022)."
  def fecha_hora(%DateTime{} = dt) do
    hora = dt |> DateTime.add(-6 * 3600) |> Calendar.strftime("%H:%M")
    "#{fecha(dt)}, #{hora}"
  end
end
