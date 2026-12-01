defmodule MapoWeb.MapaLive.TransporteTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  describe "transporte" do
    defp respuesta_transporte(origen, feeds, rutas \\ []) do
      %{
        "zona" => %{"clave" => "mun:14039", "nombre" => "Guadalajara"},
        "origen" => origen,
        "rutas" => %{"type" => "FeatureCollection", "features" => rutas},
        "paradas" => %{"type" => "FeatureCollection", "features" => []},
        "resumen" => %{
          "rutas" => 3,
          "por_modo" => %{},
          "por_clase" => %{"10" => 2, "mas" => 1},
          "paradas" => 0
        },
        "clases" => %{"10" => "cada 10 min o menos", "mas" => "más de 30 min"},
        "modos" => %{"autobus" => "Autobús"},
        "frecuente_min" => 15,
        "pico" => "de 7:00 a 9:00 de un día hábil",
        "feeds" => feeds
      }
    end

    test "necesita una zona y dice por qué una muy grande no se calcula", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")
      assert render_click(lv, "mostrar_transporte", %{}) =~ "Elige una zona primero"

      lv =
        montar_con_ubicacion(conn, fn conn ->
          assert conn.params["zona"] == "ent:14"

          conn
          |> Plug.Conn.put_status(422)
          |> Req.Test.json(%{
            "detail" => "la zona mide 78,601 km² y aquí se calcula hasta 5,000 km²"
          })
        end)

      assert render_click(lv, "mostrar_transporte", %{}) =~
               "Transporte: la zona mide 78,601 km² y aquí se calcula hasta 5,000 km²."
    end

    test "pone las rutas, dice cuántas son frecuentes y la licencia de cada feed", %{conn: conn} do
      ruta = %{
        "type" => "Feature",
        "properties" => %{"id" => "R1", "col" => "#FF8800"},
        "geometry" => %{}
      }

      feed = %{
        "feed" => "jal-setran",
        "titulo" => "Jalisco",
        "productor" => "SETRAN",
        "licencia" => nil,
        "pagina" => "https://x.test",
        "fecha_ref" => "2026-11-25",
        "vencido" => false,
        "frecuencia_util" => true,
        "cargado" => "2026-11-22",
        "padron" => %{
          "productor" => "SETRAN Jalisco",
          "corte" => "septiembre de 2025",
          "pagina" => "https://setran.test/padron",
          "claves" => 221,
          "vehiculos" => 5890,
          "vehiculos_faltan" => 48,
          "faltan" => [%{"clave" => "C05"}, %{"clave" => "C11"}]
        }
      }

      lv =
        montar_con_municipio(conn, fn conn ->
          assert conn.request_path == "/transporte/zona"
          assert conn.params["zona"] == "mun:14039"
          Req.Test.json(conn, respuesta_transporte("gtfs", [feed], [ruta]))
        end)

      html = render_click(lv, "mostrar_transporte", %{})
      # Pocas rutas y con color en su GTFS: cada una con el suyo.
      assert_push_event(lv, "capa_transporte", %{activa: true, origen: "gtfs", color: "ruta"})
      assert html =~ "Cada ruta con el color que le da su GTFS"

      html = lv |> form("#transporte_color_form", %{"color" => "frecuencia"}) |> render_change()
      assert_push_event(lv, "color_rutas", %{color: "frecuencia"})
      assert html =~ "Más gruesa y con más tinta, pasa más seguido."
      assert html =~ "3 rutas pasan por Guadalajara; 2 pasan cada 15 minutos o menos"
      assert html =~ "Sin licencia declarada"
      assert html =~ "frecuencias del 2026-11-25"
      # El padrón de SETRAN: las rutas que el GTFS no trae, por clave.
      assert html =~
               "tiene 2 de 221 rutas que este GTFS no trae (48 de 5,890 vehículos): C05, C11."

      assert_patch(lv) =~ "transporte=1"

      render_click(lv, "quitar_transporte", %{})
      assert_push_event(lv, "capa_transporte", %{activa: false})
    end

    test "sin GTFS ni OSM lo dice en vez de pintar nada", %{conn: conn} do
      lv =
        montar_con_municipio(conn, fn conn ->
          Req.Test.json(conn, put_in(respuesta_transporte("osm", []), ["resumen", "rutas"], 0))
        end)

      assert render_click(lv, "mostrar_transporte", %{}) =~
               "Ningún GTFS ni OpenStreetMap tiene rutas que pasen por Guadalajara"
    end
  end
end
