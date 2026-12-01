defmodule MapoWeb.MapaLive.CoropletaTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  test "mostrar_coropleta pushes the layer event", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        assert conn.request_path == "/censo/choropleth"
        Req.Test.json(conn, coleccion_con_una_feature())
      end)

    lv
    |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
    |> render_submit()

    # Un conteo va en círculos, nunca en color.
    assert_push_event(lv, "capa_coropleta", %{
      activa: true,
      modo: "circulos",
      textos: %{s: %{nombre: "Población total", unidad: "personas"}}
    })
  end

  describe "escalas y dos indicadores" do
    defp ageb(cvegeo, valor, valores) do
      %{
        "type" => "Feature",
        "geometry" => %{},
        "properties" => %{
          "cvegeo" => cvegeo,
          "indicador" => "vph_inter",
          "valor_choropleth" => valor,
          "valores" => valores,
          "area_km2" => 1.0,
          "centro" => [-103.3, 20.6]
        }
      }
    end

    defp agebs_internet do
      %{
        "type" => "FeatureCollection",
        "features" => [
          ageb("1", 10, %{"tvivparhab" => 100, "pobtot" => 400}),
          ageb("2", 30, %{"tvivparhab" => 60, "pobtot" => 200}),
          ageb("3", 45, %{"tvivparhab" => 50, "pobtot" => 150}),
          ageb("4", 5, %{"tvivparhab" => nil, "pobtot" => 20})
        ]
      }
    end

    # Como en la cinta: primero el indicador (cambian las lecturas), luego "%".
    defp poner_internet_pct(lv) do
      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "vph_inter"})
      |> render_change()

      lv
      |> form("#coropleta_capa_form",
        coropleta_capa: %{"indicador" => "vph_inter", "como" => "pct"}
      )
      |> render_submit()
    end

    defp montar_internet(conn) do
      yo = self()

      montar_con_ubicacion(conn, fn conn ->
        send(yo, {:censo, conn.query_string})
        Req.Test.json(conn, agebs_internet())
      end)
    end

    test "una tasa va en color, con su denominador pedido a mapo_core y su fórmula", %{conn: conn} do
      lv = montar_internet(conn)

      html = poner_internet_pct(lv)

      assert_receive {:censo, query}
      assert query =~ "extra=tvivparhab"

      assert_push_event(lv, "capa_coropleta", %{modo: "color", geojson: %{"features" => features}})

      assert Enum.map(features, & &1["properties"]["v"]) == [10.0, 50.0, 90.0, nil]
      assert html =~ "Viviendas con internet ÷ Viviendas particulares habitadas × 100"
      assert html =~ "Sin dato: 1"
      assert_patch(lv, "/mapa?zona=ent:14&censo=vph_inter&como=pct")
    end

    test "cambiar la escala repinta sin pedir datos y queda en el enlace", %{conn: conn} do
      lv = montar_internet(conn)

      poner_internet_pct(lv)

      assert_receive {:censo, _}

      lv
      |> form("#coropleta_escala_form",
        escala: %{"paleta" => "viridis", "metodo" => "naturales", "clases" => "3"}
      )
      |> render_change()

      # Cada paleta se ve como su rampa, y la elegida queda marcada.
      assert has_element?(
               lv,
               "label.paleta[title=Viridis][style*='linear-gradient'] input[checked]"
             )

      assert has_element?(lv, "label.paleta[title='La tinta de la capa'][style*='color-mix']")

      refute_receive {:censo, _}
      assert_push_event(lv, "escala_coropleta", %{escala: %{claro: [_, _, _], cortes: [_, _]}})
      assert_patch(lv, "/mapa?zona=ent:14&censo=vph_inter&como=pct&esc=viridis:naturales:3")
    end

    test "el enlace reconstruye la lectura, el segundo indicador y la escala", %{conn: conn} do
      stub_estados_y_municipio(fn conn -> Req.Test.json(conn, agebs_internet()) end)

      {:ok, lv, html} =
        live(
          conn,
          ~p"/mapa?zona=ent:14&censo=vph_inter&como=pct&censo2=pobtot&esc=cividis:iguales:4:inv"
        )

      assert_push_event(lv, "capa_coropleta", %{
        modo: "color_circulos",
        escala: %{cortes: [_, _, _]},
        circulos: %{max: 400}
      })

      assert html =~ "El área va con el valor"
    end

    test "dos conteos no se leen juntos y se dice", %{conn: conn} do
      lv = montar_internet(conn)

      html =
        lv
        |> form("#coropleta_capa_form",
          coropleta_capa: %{
            "indicador" => "vph_inter",
            "como" => "conteo",
            "indicador2" => "pobtot"
          }
        )
        |> render_change()

      assert html =~ "Dos conteos no se leen juntos"
    end
  end

  test "mostrar_coropleta manda la clave de la zona, no un estado y un municipio", %{
    conn: conn
  } do
    lv =
      montar_con_municipio(conn, fn conn ->
        assert conn.params["zona"] == "mun:14039"
        refute Map.has_key?(conn.params, "cve_ent")
        Req.Test.json(conn, coleccion_con_una_feature())
      end)

    lv
    |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
    |> render_submit()

    assert_push_event(lv, "capa_coropleta", %{activa: true})
  end

  test "an empty coropleta from mapo_core shows an honest message", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
      end)

    html =
      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
      |> render_submit()

    assert html =~ "no tiene AGEB o censo cargados en esa zona"
  end

  test "mostrar_coropleta without an estado shows a flash", %{conn: conn} do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
    end)

    {:ok, lv, _html} = live(conn, ~p"/mapa")

    html =
      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
      |> render_submit()

    assert html =~ "Elige una zona"
  end

  test "quitar_coropleta pushes activa: false", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        Req.Test.json(conn, coleccion_con_una_feature())
      end)

    lv
    |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
    |> render_submit()

    lv |> element("[phx-click='quitar_coropleta']") |> render_click()

    assert_push_event(lv, "capa_coropleta", %{activa: false})
  end
end
