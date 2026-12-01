defmodule MapoWeb.MapaLive.IsocronasTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  test "agregar un alcance espera el clic; cancelar y quitar apagan el modo", %{conn: conn} do
    lv = montar_con_ubicacion(conn, fn _conn -> raise "no debería llamarse" end)

    lv
    |> form("#isocrona_capa_form", isocrona_capa: %{"minutos" => "10"})
    |> render_submit()

    assert_push_event(lv, "modo_isocrona", %{activo: true})
    assert render(lv) =~ "Haz clic en el plano para elegir el punto de salida."

    lv |> element("button", "Cancelar") |> render_click()
    assert_push_event(lv, "modo_isocrona", %{activo: false})

    html =
      lv
      |> form("#isocrona_capa_form", isocrona_capa: %{"minutos" => "500"})
      |> render_submit()

    assert html =~ "Los minutos van de 1 a 120."
  end

  defp cuerpo(conn) do
    {:ok, cuerpo, _conn} = Plug.Conn.read_body(conn)
    Jason.decode!(cuerpo)
  end

  defp isocrona(lat) do
    %{
      "poligono" => %{
        "type" => "Polygon",
        "coordinates" => [[[lat, 0], [lat, 1], [0, 1], [lat, 0]]]
      },
      "metodo" => "osrm_real"
    }
  end

  test "los alcances se apilan con la gente dentro de cada uno, en todos y en alguno", %{
    conn: conn
  } do
    yo = self()

    lv =
      montar_con_ubicacion(conn, fn conn ->
        case conn.request_path do
          "/isocronas/calcular" ->
            Req.Test.json(conn, isocrona(cuerpo(conn)["lat"]))

          "/isocronas/poblacion" ->
            n = length(cuerpo(conn)["poligonos"])
            send(yo, {:poblacion, n})
            Req.Test.json(conn, poblacion(n))
        end
      end)

    for {lat, min} <- [{20.6, "10"}, {20.7, "20"}] do
      lv
      |> form("#isocrona_capa_form", isocrona_capa: %{"minutos" => min})
      |> render_submit()

      render_hook(lv, "click_mapa", %{"lat" => lat, "lon" => -103.3})
    end

    assert_receive {:poblacion, 1}
    assert_receive {:poblacion, 2}
    assert_push_event(lv, "capa_isocrona", %{activa: true, isocronas: [_], interseccion: nil})

    assert_push_event(lv, "capa_isocrona", %{
      activa: true,
      isocronas: [%{tinta: "movilidad"}, %{tinta: "urbanismo"}],
      interseccion: %{"type" => "Polygon"}
    })

    html = render(lv)
    assert html =~ "1,000 personas" and html =~ "2,000 personas"
    assert has_element?(lv, ".alcances-suma", "500 personas, sin 2 lugares con dato reservado")
    assert has_element?(lv, ".alcances-suma", "2,500 personas")
    assert html =~ "El contorno grueso es la parte que comparten todos."
    assert_patch(lv) =~ "alcance=20.6,-103.3,10;20.7,-103.3,20"

    lv |> element("button[aria-label='Quitar el alcance 1']") |> render_click()
    assert_receive {:poblacion, 1}
    assert_patch(lv) =~ "alcance=20.7,-103.3,20"

    lv |> element("button", "Quitar todos") |> render_click()
    assert_push_event(lv, "capa_isocrona", %{activa: false})
  end

  test "sin mapo_core para contar, el alcance se pinta y se dice", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        case conn.request_path do
          "/isocronas/calcular" -> Req.Test.json(conn, isocrona(20.6))
          "/isocronas/poblacion" -> Plug.Conn.send_resp(conn, 502, "{}")
        end
      end)

    lv
    |> form("#isocrona_capa_form", isocrona_capa: %{"minutos" => "10"})
    |> render_submit()

    html = render_hook(lv, "click_mapa", %{"lat" => 20.6, "lon" => -103.3})
    assert_push_event(lv, "capa_isocrona", %{activa: true, isocronas: [_]})
    assert html =~ "No se pudo contar la gente dentro"
  end

  test "click_mapa while isocrona is not active does nothing (and does not call mapo_core)", %{
    conn: conn
  } do
    lv = montar_con_ubicacion(conn, fn _conn -> raise "no debería llamarse" end)

    render_hook(lv, "click_mapa", %{"lat" => 19.4, "lon" => -99.1})

    # si hubiera llamado a mapo_core, el stub habria lanzado y tumbado
    # el proceso; si sigue vivo y renderiza, no se llamo.
    assert render(lv) =~ "Mapa técnico"
  end
end
