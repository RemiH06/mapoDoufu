defmodule MapoWeb.MapaLive.RiesgosTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  describe "riesgos" do
    defp capa_riesgo(clave, titulo, n, total) do
      punto = %{
        "type" => "Feature",
        "properties" => %{"fecha" => "2025-03-01"},
        "geometry" => %{"type" => "Point", "coordinates" => [-103.3, 20.6]}
      }

      %{
        "clave" => clave,
        "titulo" => titulo,
        "fuente" => "NASA FIRMS, VIIRS S-NPP",
        "fecha_dato" => "2025",
        "nivel" => "punto (píxel de 375 m)",
        "metodo" => "Un foco es un píxel.",
        "datos" => %{
          "type" => "FeatureCollection",
          "total" => total,
          "features" => List.duplicate(punto, n)
        }
      }
    end

    test "pone los peligros elegidos, dice cuántos se dibujan y los cita", %{conn: conn} do
      lv =
        montar_con_municipio(conn, fn conn ->
          assert conn.request_path == "/riesgos/capas"
          assert conn.params["zona"] == "mun:14039"
          assert conn.params["peligros"] == "fuego"
          assert conn.params["cerca_m"] == "500"
          Req.Test.json(conn, %{"capas" => [capa_riesgo("fuego", "Focos de calor", 2, 3000)]})
        end)

      html =
        lv
        |> form("#riesgos_capa_form", riesgos_capa: %{peligros: ["fuego"], cerca_m: "500"})
        |> render_submit()

      assert html =~ "(2 de 3,000)"
      assert_push_event(lv, "capa_riesgos", %{activa: true, capas: [%{"clave" => "fuego"}]})
      assert_patch(lv) =~ "riesgos=fuego&cerca=500"
      assert has_element?(lv, ".rotulo dd", "NASA FIRMS")

      assert has_element?(
               lv,
               "#cinta-riesgos .cinta-fuentes a[href='/riesgos?zona=mun:14039&cerca=500']"
             )

      lv |> element("#citar-riesgos") |> render_click()
      assert has_element?(lv, "#cita-riesgos", "Focos de calor, Guadalajara")

      render_click(lv, "quitar_riesgos", %{})
      assert_push_event(lv, "capa_riesgos", %{activa: false})
    end

    test "sin zona o sin peligros no pide nada", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")
      params = %{"peligros" => ["fuego"], "cerca_m" => "1000"}

      assert render_submit(lv, "mostrar_riesgos", %{"riesgos_capa" => params}) =~
               "Elige una zona primero"

      lv = montar_con_municipio(conn, fn _conn -> raise "no debería llamarse" end)

      assert render_submit(lv, "mostrar_riesgos", %{
               "riesgos_capa" => %{"peligros" => ["inventado"], "cerca_m" => "7"}
             }) =~ "Elige al menos un peligro"
    end

    test "el enlace de /riesgos abre el acetato; lo que no es del catálogo se ignora", %{
      conn: conn
    } do
      stub_estados_y_municipio(fn conn ->
        assert conn.params["peligros"] == "fuego"
        Req.Test.json(conn, %{"capas" => [capa_riesgo("fuego", "Focos de calor", 1, 1)]})
      end)

      {:ok, lv, _html} =
        live(
          conn,
          "/mapa?zona=mun:14039&riesgos=fuego,defunciones,x&cerca=2000&ver=riesgos"
        )

      assert_push_event(lv, "capa_riesgos", %{activa: true})
      assert has_element?(lv, "#cinta-riesgos:not([hidden])")
      assert has_element?(lv, "#pestana-riesgos[aria-pressed=true]")
    end

    test "Añadir capa suma el peligro a los que ya están y abre la cinta", %{conn: conn} do
      stub_estados_y_municipio(fn conn ->
        capas = for c <- String.split(conn.params["peligros"], ","), do: capa_riesgo(c, c, 1, 1)
        Req.Test.json(conn, %{"capas" => capas})
      end)

      {:ok, lv, _html} = live(conn, "/mapa?zona=mun:14039&riesgos=fuego")
      assert_push_event(lv, "capa_riesgos", %{capas: [%{"clave" => "fuego"}]})
      assert has_element?(lv, "#anadir-peligro-fuego[aria-pressed=true]")

      lv |> element("#anadir-peligro-sequia") |> render_click()

      assert_push_event(lv, "capa_riesgos", %{
        capas: [%{"clave" => "fuego"}, %{"clave" => "sequia"}]
      })

      assert has_element?(lv, "#cinta-riesgos:not([hidden])")
      assert has_element?(lv, "#anadir-peligro-sequia[aria-pressed=true]")
      assert_patch(lv) =~ "riesgos=fuego%2Csequia"

      # Uno que ya está no vuelve a pedir nada; uno fuera del catálogo, tampoco.
      lv |> element("#anadir-peligro-fuego") |> render_click()
      render_click(lv, "anadir", %{"capa" => "peligro-inventado"})
      refute_push_event(lv, "capa_riesgos", _)
    end

    test "sin zona, Añadir capa deja el peligro marcado en la cinta y lo dice", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      assert lv |> element("#anadir-peligro-sequia") |> render_click() =~ "Elige una zona primero"
      assert has_element?(lv, "#cinta-riesgos:not([hidden])")
      assert has_element?(lv, "#riesgos_capa_form input[value=sequia][checked]")
    end
  end
end
