defmodule MapoWeb.MapaLive.PropiosTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  describe "tus datos" do
    alias Mapo.Capas

    defp capa_fixture(scope, tipo, filas, extra \\ %{}) do
      team = Mapo.TeamsFixtures.team_fixture(scope)

      {:ok, capa} =
        Capas.crear_capa(
          scope,
          team.id,
          Map.merge(
            %{
              nombre: "Ventas",
              archivo: "ventas.csv",
              tamano_bytes: 1,
              tipo: tipo,
              columnas: ["ventas", "tienda"],
              numericas: ["ventas"],
              num_filas: length(filas),
              num_descartadas: 0,
              repetidas: 0
            },
            extra
          ),
          filas
        )

      capa
    end

    defp punto(tienda) do
      %{"lat" => 20.6, "lon" => -103.3, "datos" => %{"tienda" => tienda, "ventas" => 12.345}}
    end

    defp zona(clave, ventas), do: %{"clave" => clave, "datos" => %{"ventas" => ventas}}

    defp feature(clave) do
      %{"type" => "Feature", "properties" => %{"cvegeo" => clave}, "geometry" => %{}}
    end

    test "sin capas la cinta manda a subir una", %{conn: conn} do
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, _lv, html} = live(conn, ~p"/mapa")

      assert html =~ "Tus datos"
      assert html =~ "Sube un archivo"
    end

    test "?capa= prende los puntos sin mandar los datos de cada renglón", %{
      conn: conn,
      scope: scope
    } do
      capa = capa_fixture(scope, "puntos", [punto("secreta")])
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")

      assert_push_event(lv, "capa_propios", %{tono: "consumo", puntos: [%{lat: 20.6} = p]})
      refute Map.has_key?(p, :datos)
    end

    test "la ficha se pide al abrirla, sin redondear", %{conn: conn, scope: scope} do
      capa = capa_fixture(scope, "puntos", [punto("Centro")])
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{puntos: [%{id: id}]})

      render_hook(element(lv, "#mapa-tecnico"), "ver_fila", %{"capa" => capa.id, "id" => id})
      assert_reply(lv, %{campos: [["ventas", "12.345"], ["tienda", "Centro"]], otras: 0})
    end

    test "un rango de fechas deja solo esos renglones en el plano", %{conn: conn, scope: scope} do
      fila = fn fecha ->
        %{"lat" => 20.6, "lon" => -103.3, "datos" => %{"tienda" => "x", "fecha" => fecha}}
      end

      capa =
        capa_fixture(
          scope,
          "puntos",
          [fila.("2024-03-15"), fila.("2025-01-02"), fila.("2025")],
          %{
            columnas: ["tienda", "fecha"],
            fechas: ["fecha"]
          }
        )

      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{puntos: [_, _, _]})

      html =
        lv
        |> form("#fechas_#{capa.id}", %{columna: "fecha", desde: "2025-01-01", hasta: ""})
        |> render_change()

      assert_push_event(lv, "capa_propios", %{puntos: [_, _]})
      assert html =~ "2 en el rango"

      # Al revés no hace nada: sigue lo de antes.
      lv
      |> form("#fechas_#{capa.id}", %{columna: "fecha", desde: "2025-02-01", hasta: "2025-01-01"})
      |> render_change()

      refute_push_event(lv, "capa_propios", %{})
    end

    test "la procedencia va aparte en la ficha, en su orden", %{conn: conn, scope: scope} do
      fila = %{
        "lat" => 20.6,
        "lon" => -103.3,
        "datos" => %{"tienda" => "Centro", "url" => "https://x.mx", "fuente" => "INEGI"}
      }

      capa = capa_fixture(scope, "puntos", [fila], %{columnas: ["url", "tienda", "fuente"]})
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{puntos: [%{id: id}]})

      render_hook(element(lv, "#mapa-tecnico"), "ver_fila", %{"capa" => capa.id, "id" => id})

      assert_reply(lv, %{
        campos: [["tienda", "Centro"]],
        procedencia: [["fuente", "INEGI"], ["url", "https://x.mx"]]
      })
    end

    test "una capa de otro equipo no abre por URL ni por el select", %{conn: conn} do
      ajena = capa_fixture(Mapo.AccountsFixtures.user_scope_fixture(), "puntos", [punto("x")])
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, html} = live(conn, ~p"/mapa?#{[capa: ajena.id]}")

      assert html =~ "no es de tus equipos"
      refute_push_event(lv, "capa_propios", %{})

      render_hook(element(lv, "#mapa-tecnico"), "ver_fila", %{"capa" => ajena.id, "id" => 1})
      assert_reply(lv, %{campos: []})
    end

    test "si sacan a la persona del equipo, repintar ya no trae datos", %{
      conn: conn,
      scope: scope
    } do
      capa = capa_fixture(scope, "municipio", [zona("14039", 10)])

      stub_estados_y_municipio(fn conn ->
        Req.Test.json(conn, %{"features" => [feature("14039")]})
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{escala: nil})

      Mapo.Repo.delete_all(Mapo.Teams.Membership)
      render_change(lv, "pintar_capa", %{"capa" => capa.id, "columna" => "ventas"})
      refute_push_event(lv, "capa_propios", %{})
    end

    test "un id que no es número no tumba la vista", %{conn: conn} do
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, _lv, html} = live(conn, ~p"/mapa?capa=abc")
      assert html =~ "no es de tus equipos"
    end

    test "las zonas se pintan por columna con quintiles y sin inventar ceros", %{
      conn: conn,
      scope: scope
    } do
      capa = capa_fixture(scope, "municipio", [zona("14039", 10), zona("14120", nil)])

      stub_estados_y_municipio(fn conn ->
        assert conn.request_path == "/geo/por_clave"
        Req.Test.json(conn, %{"features" => [feature("14039"), feature("14120")]})
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{escala: nil})

      html =
        lv
        |> form("#pintar_#{capa.id}")
        |> render_change(%{"capa" => capa.id, "columna" => "ventas"})

      assert html =~ "Sin dato: 1"
      assert_push_event(lv, "capa_propios", %{geojson: geojson, tono: "consumo"})
      valores = Enum.map(geojson["features"], & &1["properties"]["valor_choropleth"])
      assert valores == [10, nil]
    end

    test "la escala de una capa propia se cambia y se queda al cambiar de columna", %{
      conn: conn,
      scope: scope
    } do
      capa = capa_fixture(scope, "municipio", [zona("14039", 10), zona("14120", 30)])

      stub_estados_y_municipio(fn conn ->
        Req.Test.json(conn, %{"features" => [feature("14039"), feature("14120")]})
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      render_change(lv, "pintar_capa", %{"capa" => capa.id, "columna" => "ventas"})
      assert has_element?(lv, "#propia_escala_#{capa.id}_form")

      lv
      |> form("#propia_escala_#{capa.id}_form")
      |> render_change(%{
        "escala" => %{"paleta" => "viridis", "metodo" => "iguales", "clases" => "3"}
      })

      id = capa.id
      assert_push_event(lv, "escala_propia", %{id: ^id, escala: %{cortes: cortes}})
      assert length(cortes) == 2

      # Volver a pintar trae otra vez la capa, con la escala elegida.
      render_change(lv, "pintar_capa", %{"capa" => capa.id, "columna" => "ventas"})
      assert_push_event(lv, "capa_propios", %{escala: %{cortes: [_, _]}})
    end

    test "con zonas repetidas no se pinta, y se dice por qué", %{conn: conn, scope: scope} do
      capa =
        capa_fixture(scope, "municipio", [zona("14039", 1), zona("14039", 2)], %{repetidas: 1})

      stub_estados_y_municipio(fn conn ->
        Req.Test.json(conn, %{"features" => [feature("14039")]})
      end)

      {:ok, lv, html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert html =~ "se necesita uno por zona"

      render_change(lv, "pintar_capa", %{"capa" => capa.id, "columna" => "ventas"})
      assert_push_event(lv, "capa_propios", %{escala: nil})
    end

    test "una capa vectorial viaja con geometría y se pinta por id", %{conn: conn, scope: scope} do
      fila = %{
        "geometria" => %{
          "type" => "Polygon",
          "coordinates" => [[[-103.4, 20.6], [-103.3, 20.6], [-103.3, 20.7], [-103.4, 20.6]]]
        },
        "datos" => %{"ventas" => 7}
      }

      capa = capa_fixture(scope, "vector", [fila])
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{geojson: %{"features" => [%{"geometry" => geom}]}})
      assert geom["type"] == "Polygon"

      html = render_change(lv, "pintar_capa", %{"capa" => capa.id, "columna" => "ventas"})
      assert html =~ "a 7"
      refute html =~ "Sin dato"
    end

    test "un ráster manda el lugar y la imagen se sirve por el scope", %{conn: conn, scope: scope} do
      team = Mapo.TeamsFixtures.team_fixture(scope)

      {:ok, capa} =
        Capas.crear_capa(
          scope,
          team.id,
          %{
            nombre: "Altura",
            archivo: "a.tif",
            tamano_bytes: 1,
            tipo: "raster",
            columnas: [],
            numericas: [],
            num_filas: 0,
            num_descartadas: 0,
            repetidas: 0
          },
          [],
          %{
            png: "imagen",
            oeste: -104.0,
            sur: 20.0,
            este: -103.0,
            norte: 21.0,
            limites: [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]
          }
        )

      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: capa.id]}")
      assert_push_event(lv, "capa_propios", %{raster: %{url: url, oeste: -104.0}})

      # Una capa de antes de guardar valores lo dice en vez de inventar uno.
      render_hook(element(lv, "#mapa-tecnico"), "ver_fila", %{
        "capa" => capa.id,
        "lat" => 20.5,
        "lon" => -103.5
      })

      assert_reply(lv, %{campos: [["valor", "se subió antes" <> _]]})

      assert conn |> get(url) |> response(200) == "imagen"
      assert ["image/png" <> _] = conn |> get(url) |> get_resp_header("content-type")

      ajeno = Mapo.AccountsFixtures.user_fixture()
      assert build_conn() |> log_in_user(ajeno) |> get(url) |> response(404) == ""
      assert build_conn() |> get(url) |> redirected_to() =~ "log-in"
    end

    test "caben tres capas, cada una con su tinta, y se quitan una por una", %{
      conn: conn,
      scope: scope
    } do
      ids = for _ <- 1..4, do: capa_fixture(scope, "puntos", [punto("x")]).id
      [a, b, c, d] = ids
      stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa?#{[capa: a]}")
      assert_push_event(lv, "capa_propios", %{id: ^a, tono: "consumo"})

      render_change(lv, "agregar_capa", %{"capa" => b})
      assert_push_event(lv, "capa_propios", %{id: ^b, tono: "seguridad"})
      render_change(lv, "agregar_capa", %{"capa" => c})
      assert_push_event(lv, "capa_propios", %{id: ^c, tono: "laboral"})

      assert render_change(lv, "agregar_capa", %{"capa" => d}) =~ "Caben 3 capas"
      refute has_element?(lv, "#capa_propia_form")

      render_click(lv, "quitar_capa", %{"id" => to_string(b)})
      assert_push_event(lv, "capa_propios_fuera", %{id: ^b})

      render_change(lv, "agregar_capa", %{"capa" => d})
      assert_push_event(lv, "capa_propios", %{id: ^d, tono: "seguridad"})
    end
  end
end
