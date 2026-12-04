defmodule MapoWeb.BuscadorLive.EconomiaTest do
  # Los Censos Económicos debajo del conteo de DENUE en /buscador (sesión 32): el sector
  # entero, lo reservado dicho como reservado y su cita.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.BuscadorLive.Economia

  defp economia(cambios \\ %{}) do
    %{
      "anio" => 2023,
      "sectores" => [
        Map.merge(
          %{
            "sector" => "46",
            "nombre" => "Comercio al por menor",
            "unidades" => 37_264.0,
            "personal" => 145_871.0,
            "valor_agregado" => 49_305.5,
            "pct_personal" => 23.1,
            "reservados" => 0,
            "municipios" => 1
          },
          cambios
        )
      ]
    }
  end

  test "el sector entero con su parte del personal" do
    html = render_component(&Economia.economia/1, economia: economia())

    assert html =~ "Comercio al por menor"
    assert html =~ "37,264"
    assert html =~ "145,871"
    assert html =~ "23.1 %"
    assert html =~ "49,306 mdp"
    assert html =~ "no solo el rubro"
    refute html =~ "INEGI reserva"
  end

  test "lo reservado no es cero" do
    html =
      render_component(&Economia.economia/1,
        economia:
          economia(%{
            "personal" => nil,
            "valor_agregado" => nil,
            "pct_personal" => nil,
            "reservados" => 1
          })
      )

    assert html =~ "reservado"
    assert html =~ "INEGI reserva el personal"
    refute html =~ ">0<"
  end

  test "la cita lleva los Censos Económicos si salieron" do
    resultado = %{
      "intencion" => "cuantos",
      "cifras" => %{"que" => "farmacias", "economia" => economia()}
    }

    citas = MapoWeb.BuscadorLive.Url.citas(resultado, "https://mapo.test/buscador")
    assert Enum.any?(citas, &(&1.apa =~ "Censos Económicos"))

    sin = MapoWeb.BuscadorLive.Url.citas(%{resultado | "cifras" => %{"que" => "farmacias"}}, "x")
    refute Enum.any?(sin, &(&1.apa =~ "Censos Económicos"))
  end
end
