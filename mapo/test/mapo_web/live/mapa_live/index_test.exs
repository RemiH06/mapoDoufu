defmodule MapoWeb.MapaLive.IndexTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  test "sin mapo_core, buscar una zona lo dice", %{conn: conn} do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      Plug.Conn.send_resp(conn, 502, Jason.encode!(%{"error" => "no disponible"}))
    end)

    {:ok, lv, _html} = live(conn, ~p"/mapa")

    html = lv |> form("#zona-form", zona_q: %{q: "Jalisco"}) |> render_change()
    assert html =~ "No se pudo buscar"
  end

  test "elegir una zona la pone en el membrete y la manda al plano", %{conn: conn} do
    lv = montar_con_ubicacion(conn, fn _conn -> raise "no debería llamarse" end)

    assert has_element?(lv, ".ubicacion .zona-nombre", "Jalisco")
    assert_push_event(lv, "zona_elegida", %{geojson: %{"type" => "Polygon"}})
  end

  defp pestanas(lv) do
    lv
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(".pestana[data-capa]")
    |> LazyHTML.attribute("id")
  end

  describe "mesa de planeación" do
    defp coropleta_con_valores(valores) do
      %{
        "type" => "FeatureCollection",
        "features" =>
          Enum.map(valores, fn v ->
            %{"properties" => %{"valor_choropleth" => v}, "geometry" => %{}}
          end)
      }
    end

    test "la charola trae solo lo puesto; Añadir capa abre la cinta y su pestaña la cierra", %{
      conn: conn
    } do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, html} = live(conn, ~p"/mapa")

      assert html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)
      assert pestanas(lv) == []

      html = lv |> element("#pestana-anadir") |> render_click()
      refute html =~ ~s(id="cinta-anadir" class="cinta pegado cinta-anadir" hidden)
      assert has_element?(lv, "#anadir-grupo-peligros #anadir-peligro-fuego", "Focos de calor")
      assert has_element?(lv, "#anadir-grupo-servicios #anadir-servicio-hospital_publico")

      html = lv |> element("#anadir-coropleta") |> render_click()
      refute html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)
      assert pestanas(lv) == ["pestana-coropleta"]

      # Sin ponerla, cerrar su cinta la saca de la charola.
      html = lv |> element(".pestana[aria-controls=cinta-coropleta]") |> render_click()
      assert html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)
      assert pestanas(lv) == []
    end

    test "la mesa es neutra y sin selector de piel", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, _lv, html} = live(conn, ~p"/mapa")

      assert html =~ ~s(lang="es" data-piel="neutra">)
      assert html =~ ~s(data-mesa="neutra")
      refute html =~ "piel_form"
    end

    test "arrastrar las pestañas cambia la pila; un orden con otras capas se ignora", %{
      conn: conn
    } do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      orden =
        ~w(coropleta propios meta isocrona riesgos transporte zonas voronoi servicios vivienda calle grados coloreado)

      render_hook(lv, "ordenar", %{"orden" => orden})
      assert_push_event(lv, "orden_capas", %{orden: ^orden})

      render_hook(lv, "ordenar", %{"orden" => ~w(coropleta propios inventada)})
      render_hook(lv, "ordenar", %{"orden" => ~w(coropleta coropleta)})
      render_hook(lv, "ordenar", %{"orden" => "coropleta"})
      refute_push_event(lv, "orden_capas", _)

      # La charola manda solo sus pestañas: ocupan sus lugares y las demás no se mueven.
      render_hook(lv, "ordenar", %{"orden" => ~w(coloreado coropleta)})

      assert_push_event(lv, "orden_capas", %{
        orden:
          ~w(coloreado propios meta isocrona riesgos transporte zonas voronoi servicios vivienda calle grados coropleta)
      })
    end

    test "los botones de la cinta también mueven la pila", %{conn: conn} do
      lv =
        montar_con_ubicacion(conn, fn conn ->
          Req.Test.json(conn, coropleta_con_valores([10, 20]))
        end)

      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
      |> render_submit()

      # Sola en la charola no tiene con quién cambiar; con Municipios abierto, sí.
      lv
      |> element("button[phx-click=mover][phx-value-capa=coropleta][phx-value-hacia=abajo]")
      |> render_click()

      lv |> element("#anadir-coloreado") |> render_click()

      lv
      |> element("button[phx-click=mover][phx-value-capa=coropleta][phx-value-hacia=abajo]")
      |> render_click()

      assert_push_event(lv, "orden_capas", %{
        orden: [
          "propios",
          "meta",
          "isocrona",
          "riesgos",
          "transporte",
          "zonas",
          "voronoi",
          "servicios",
          "vivienda",
          "calle",
          "grados",
          "coloreado",
          "coropleta"
        ]
      })
    end

    test "los quintiles cuentan aparte los AGEB sin dato, nunca como cero" do
      escala = MapoWeb.Escala.de_geojson(coropleta_con_valores([nil, 1, 2, 3, 4, 5, nil]))

      assert escala.nulos == 2
      assert hd(escala.limites) == 1
      assert List.last(escala.limites) == 5
      assert length(escala.cortes) == 4
    end

    test "sin valores con dato no hay escala" do
      assert MapoWeb.Escala.de_geojson(coropleta_con_valores([nil, nil])) == nil
    end
  end

  describe "Tus marcas" do
    import Mapo.TeamsFixtures
    import Mapo.SesionesFixtures

    alias Mapo.Sesiones

    defp con_sesion(scope) do
      team = team_fixture(scope, %{name: "Planeación"})
      sesion_fixture(scope, team, %{"nombre" => "Recorrido"})
    end

    test "without sessions it points to the teams", %{conn: conn} do
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      assert has_element?(lv, "#cinta-marcas a[href='/teams']")
      assert has_element?(lv, ".pestana[aria-controls=cinta-marcas]", "sin sesión")
    end

    test "?sesion= opens the strip on that session and pushes its marks", %{
      conn: conn,
      scope: scope
    } do
      sesion = con_sesion(scope)

      {:ok, _} =
        Sesiones.create_anotacion(scope, sesion, %{
          "lat" => 20.67,
          "lon" => -103.35,
          "texto" => "aquí"
        })

      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?sesion=#{sesion.id}")

      assert_push_event(lv, "marcas", %{anotaciones: [%{texto: "aquí", forma: "punto"}]})
      assert_push_event(lv, "modo_marcas", %{activo: true})
      refute has_element?(lv, "#cinta-marcas[hidden]")
      assert has_element?(lv, "#cinta-marcas", "1 marca en la sesión")
      assert has_element?(lv, "#sesion_marcas_form optgroup[label='Planeación']")
      assert has_element?(lv, ".rotulo dd", "Recorrido")
    end

    test "choosing a session in the strip patches the URL", %{conn: conn, scope: scope} do
      sesion = con_sesion(scope)
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      lv
      |> form("#sesion_marcas_form", %{"sesion" => to_string(sesion.id)})
      |> render_change()

      assert_patch(lv, ~p"/mapa?sesion=#{sesion.id}")
    end

    test "a circle drawn on /mapa is saved in the session and arrives live", %{
      conn: conn,
      scope: scope
    } do
      sesion = con_sesion(scope)
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?sesion=#{sesion.id}")

      render_click(lv, "elegir_herramienta", %{"herramienta" => "circulo"})
      assert_push_event(lv, "herramienta", %{herramienta: "circulo"})

      render_hook(lv, "crear_anotacion", %{
        "lat" => 20.67,
        "lon" => -103.35,
        "texto" => "zona sin papelerías",
        "forma" => "circulo",
        "radio_m" => 600
      })

      assert_push_event(lv, "nueva_anotacion", %{forma: "circulo", radio_m: 600.0})
      assert [%{forma: "circulo"}] = Sesiones.list_anotaciones(sesion.id)
      assert has_element?(lv, "#cinta-marcas", "1 marca en la sesión")
    end

    test "a session of someone else's team is refused", %{conn: conn} do
      ajeno = Mapo.AccountsFixtures.user_scope_fixture()
      sesion = con_sesion(ajeno)
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)

      {:ok, lv, html} = live(conn, ~p"/mapa?sesion=#{sesion.id}")

      assert html =~ "Esa sesión no es de tus equipos."
      render_hook(lv, "crear_anotacion", %{"lat" => 1.0, "lon" => 1.0, "texto" => ""})
      assert Sesiones.list_anotaciones(sesion.id) == []
    end

    test "leaving the team after mount stops the session from opening", %{
      conn: conn,
      scope: scope
    } do
      sesion = con_sesion(scope)
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      Mapo.Repo.delete_all(Mapo.Teams.Membership)

      assert render_patch(lv, ~p"/mapa?sesion=#{sesion.id}") =~
               "Esa sesión no es de tus equipos."
    end
  end
end
