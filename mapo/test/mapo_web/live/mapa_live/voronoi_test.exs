defmodule MapoWeb.MapaLive.VoronoiTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  defp mostrar_voronoi(lv, clase_actividad \\ "") do
    lv
    |> form("#voronoi_capa_form", voronoi_capa: %{"clase_actividad" => clase_actividad})
    |> render_submit()
  end

  test "mostrar_voronoi requires a zone", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
    {:ok, lv, _html} = live(conn, ~p"/mapa")

    html =
      lv
      |> form("#voronoi_capa_form", voronoi_capa: %{"clase_actividad" => ""})
      |> render_submit()

    assert html =~ "Elige una zona"
  end

  test "mostrar_voronoi with a municipio pushes the layer event", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        assert conn.request_path == "/voronoi/denue"
        assert conn.params["zona"] == "mun:14039"

        Req.Test.json(conn, %{
          "celdas" => %{"type" => "FeatureCollection", "features" => []},
          "metodo" => "recortado_a_limite"
        })
      end)

    elegir_zona(lv, "mun:14039")
    mostrar_voronoi(lv)

    assert_push_event(lv, "capa_voronoi", %{activa: true})
  end

  test "cambiar de zona vuelve a pedir el Voronoi puesto, con la zona nueva", %{conn: conn} do
    yo = self()

    lv =
      montar_con_municipio(conn, fn conn ->
        send(yo, {:voronoi, conn.params["zona"]})

        Req.Test.json(conn, %{
          "celdas" => %{"type" => "FeatureCollection", "features" => []},
          "metodo" => "recortado_a_limite",
          "num_negocios" => 3,
          "num_fuera" => 2,
          "competencia_m" => 5000
        })
      end)

    assert mostrar_voronoi(lv, "farmacia") =~ "3 en la zona y 2 de fuera a 5 km o menos"
    assert_receive {:voronoi, "mun:14039"}

    lv |> element("#zona-sumar") |> render_click()
    lv |> form("#zona-form", zona_q: %{q: "Zapopan"}) |> render_change()
    lv |> form("#zona-form", zona_q: %{q: "Zapopan"}) |> render_submit()

    assert_receive {:voronoi, "mun:14039,14120"}
    assert has_element?(lv, ".zona-chips", "Zapopan")
    assert_patch(lv, "/mapa?zona=mun:14039,14120&negocios=farmacia")
  end

  test "mostrar_voronoi includes clase_actividad when given", %{conn: conn} do
    lv =
      montar_con_municipio(conn, fn conn ->
        assert conn.params["clase_actividad"] == "papel"

        Req.Test.json(conn, %{
          "celdas" => %{"type" => "FeatureCollection", "features" => []},
          "metodo" => "recortado_a_limite"
        })
      end)

    mostrar_voronoi(lv, "papel")

    assert_push_event(lv, "capa_voronoi", %{activa: true})
  end

  test "a 422 from mapo_core (not enough businesses) shows its detail message", %{conn: conn} do
    lv =
      montar_con_municipio(conn, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(422, Jason.encode!(%{"detail" => "Solo hay 2 negocios"}))
      end)

    assert mostrar_voronoi(lv) =~ "Solo hay 2 negocios"
  end

  test "a 404 from mapo_core (municipio not found) shows an honest message", %{conn: conn} do
    lv =
      montar_con_municipio(conn, fn conn ->
        Plug.Conn.send_resp(conn, 404, Jason.encode!(%{"detail" => "no encontrado"}))
      end)

    assert mostrar_voronoi(lv) =~ "no toca nada cargado en Mapo"
  end
end
