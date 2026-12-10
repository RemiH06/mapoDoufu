defmodule MapoWeb.ZonaCirculoTest do
  # "Círculo en el plano" del selector de zona común (docs/producto/zona.md): un
  # clic en el centro y otro en el borde; el plano manda centro y radio.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  alias MapoWeb.ZonaSelector

  setup :register_and_log_in_user

  test "la clave del círculo: radio de 100 m a 25 km, centro con 5 decimales" do
    assert ZonaSelector.clave_de_circulo(%{
             "lon" => -103.351234567,
             "lat" => 20.67,
             "radio_m" => 2500.4
           }) == {:ok, "cir:-103.35123,20.67,2500"}

    for malo <- [
          %{"lon" => -103.3, "lat" => 20.6, "radio_m" => 99},
          %{"lon" => -103.3, "lat" => 20.6, "radio_m" => 25_001},
          %{"lon" => "x", "lat" => 20.6, "radio_m" => 500},
          %{"lon" => -203.3, "lat" => 20.6, "radio_m" => 500},
          %{}
        ] do
      assert ZonaSelector.clave_de_circulo(malo) == :error, inspect(malo)
    end
  end

  test "el círculo dibujado en /mapa se vuelve la zona", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> nil end)
    {:ok, lv, _} = live(conn, "/mapa")

    lv |> element("#zona-circulo") |> render_click()
    assert_push_event(lv, "dibujar_zona", %{destino: "#zona", forma: "circulo"})
    assert has_element?(lv, "#zona-circulo[aria-pressed=true]", "Dejar el círculo")

    lv
    |> with_target("#zona")
    |> render_hook("circulo", %{"lon" => -103.35, "lat" => 20.67, "radio_m" => 2500})

    assert_patch(lv) =~ "zona=cir:-103.35,20.67,2500"
    assert render(lv) =~ "Círculo de 2.5 km"
    refute has_element?(lv, "#zona-circulo[aria-pressed=true]")

    lv |> element("#zona-cambiar") |> render_click()
    lv |> element("#zona-circulo") |> render_click()

    lv
    |> with_target("#zona")
    |> render_hook("circulo", %{"lon" => -103.35, "lat" => 20.67, "radio_m" => 30_000})

    assert render(lv) =~ "Ese círculo no sirve: de 0.1 a 25 km de radio."
  end
end
