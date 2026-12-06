defmodule MapoWeb.MapaLive.GradosTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  defp ageb(cvegeo, grado, n, pob) do
    %{
      "type" => "Feature",
      "properties" => %{
        "cvegeo" => cvegeo,
        "grado" => grado,
        "valor_choropleth" => n,
        "pobtot" => pob
      },
      "geometry" => %{
        "type" => "Polygon",
        "coordinates" => [[[-103.4, 20.6], [-103.39, 20.6], [-103.39, 20.61], [-103.4, 20.6]]]
      }
    }
  end

  defp mapo_core(conn) do
    case conn.request_path do
      "/grados/ageb" ->
        assert conn.params["zona"] == "mun:14039"

        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" => [
            ageb("1403900010010", "Alto", 4, 998),
            ageb("1403900010020", "Alto", 4, nil),
            ageb("1403900010030", "Muy bajo", 1, 1_500),
            ageb("1403900010040", nil, nil, nil)
          ]
        })

      "/fuentes/carga" ->
        Req.Test.json(conn, %{"cargada" => "2026-11-22"})
    end
  end

  test "pone el grado en sus clases fijas, con su gente, su cita y su enlace", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)

    html =
      lv
      |> form("#grados_capa_form", grados_capa: %{fuente: "marginacion"})
      |> render_submit()

    # Una AGEB alta sin población publicada no se cuenta como cero.
    assert html =~ "Alto: 2 AGEB, 998 personas"
    assert html =~ "Muy bajo: 1 AGEB, 1,500 personas"
    assert html =~ "Sin dato: 1 AGEB"
    refute html =~ "Medio:"

    # Cinco clases fijas: los cortes no dependen de la zona.
    assert_push_event(lv, "capa_grados", %{
      activa: true,
      titulo: "Grado de marginación urbana",
      escala: %{cortes: [1, 2, 3, 4], claro: [_, _, _, _, _]}
    })

    assert_patch(lv) =~ "grado=marginacion"
    assert has_element?(lv, ".rotulo dd", "CONAPO")

    lv |> element("#citar-grados") |> render_click()
    assert has_element?(lv, "#cita-grados", "Grado de marginación urbana por AGEB urbana, Guadalajara")
    assert has_element?(lv, "#cita-grados", "Índice de marginación urbana 2020")

    render_click(lv, "quitar_grados", %{})
    assert_push_event(lv, "capa_grados", %{activa: false})
  end

  test "el enlace pone el acetato; una fuente fuera del catálogo no pide nada", %{conn: conn} do
    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&grado=rezago")
    assert_push_event(lv, "capa_grados", %{activa: true, titulo: "Grado de rezago social"})

    lv = montar_con_municipio(conn, fn _conn -> raise "no debería llamarse" end)
    render_submit(lv, "mostrar_grados", %{"grados_capa" => %{"fuente" => "pobreza"}})
    refute has_element?(lv, "#citar-grados")
  end

  test "sin zona lo dice", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
    {:ok, lv, _html} = live(conn, ~p"/mapa")

    assert render_submit(lv, "mostrar_grados", %{"grados_capa" => %{"fuente" => "rezago"}}) =~
             "Elige una zona primero"
  end
end
