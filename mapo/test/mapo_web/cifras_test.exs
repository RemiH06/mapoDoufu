defmodule MapoWeb.CifrasTest do
  use ExUnit.Case, async: true

  import MapoWeb.Cifras

  doctest MapoWeb.Cifras

  test "negative numbers keep the sign outside the thousands" do
    assert cifra(-123) == "-123"
    assert cifra(-1234.5) == "-1,234.5"
  end

  test "integers ask for decimals explicitly" do
    assert cifra(632, 2) == "632.00"
  end
end

defmodule MapoWeb.CifrasPreferenciasTest do
  # Las preferencias viven en el diccionario del proceso de cada prueba.
  use ExUnit.Case, async: true

  import MapoWeb.Cifras

  alias Mapo.Accounts.Preferencias

  setup do
    on_exit(fn -> MapoWeb.Preferencias.usar(nil) end)
  end

  test "separadores de cada opción" do
    MapoWeb.Preferencias.usar(%Preferencias{cifras: "punto"})
    assert cifra(-1_234_567.25, 2) == "-1.234.567,25"

    MapoWeb.Preferencias.usar(%Preferencias{cifras: "espacio"})
    assert cifra(1_234_567) == "1\u202F234\u202F567"
    assert cifra(0.5) == "0,5"
  end

  test "fechas de cada opción, con el día de México" do
    MapoWeb.Preferencias.usar(%Preferencias{fechas: "corta"})
    assert fecha(~D[2026-01-05]) == "05/01/2026"

    MapoWeb.Preferencias.usar(%Preferencias{fechas: "iso"})
    # A las 3 de la mañana UTC todavía es el día anterior en el centro de México.
    assert fecha(~U[2026-11-30 03:00:00Z]) == "2026-11-29"
    assert fecha("2026-11-03") == "2026-11-03"

    MapoWeb.Preferencias.usar(nil)
    assert fecha_hora(~U[2026-11-30 03:05:00Z]) == "29 de noviembre de 2026, 21:05"
  end
end
