defmodule MapoWeb.MapaLive.DemandaTest do
  # El contexto de demanda en la cinta de "Transporte público" (sesión 32).
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "cada municipio por separado, sin dato dicho y el CV alto marcado" do
    filas = [
      %{
        "nombre" => "Guadalajara",
        "trabajo_camion" => 41.2,
        "trabajo_mas_1h" => 12.5,
        "cv_mas_1h" => 6.0
      },
      %{
        "nombre" => "Ixtlahuacán",
        "trabajo_camion" => nil,
        "trabajo_mas_1h" => 8.1,
        "cv_mas_1h" => 22.0
      }
    ]

    html = render_component(&MapoWeb.MapaLive.Demanda.demanda/1, filas: filas)

    assert html =~ "41.2 %"
    assert html =~ "12.5 %"
    assert html =~ "sin dato"
    assert html =~ "8.1 %*"
    assert html =~ "cada municipio por separado"
    assert html =~ "Encuesta Intercensal 2025"
  end
end
