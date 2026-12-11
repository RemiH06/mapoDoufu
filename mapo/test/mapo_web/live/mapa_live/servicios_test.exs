defmodule MapoWeb.MapaLive.ServiciosTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  describe "servicios" do
    defp respuesta_servicios do
      %{
        "zona" => %{
          "clave" => "mun:14039",
          "nombre" => "Guadalajara",
          "geojson" => %{"type" => "Polygon", "coordinates" => []}
        },
        "modo" => "pie",
        "servicios" => [
          %{
            "clave" => "centro_salud",
            "titulo" => "Centro de salud",
            "grupo_etiqueta" => "personas",
            "calculado" => true,
            "total" => 1000,
            "sin_ruta" => 0,
            "dentro" => for(m <- 0..120, do: if(m < 15, do: 100, else: 600)),
            "fuente" => "CLUES de la Secretaría de Salud (DGIS)",
            "red" => "OSM, perfil foot.lua",
            "fecha" => "2026-11-22"
          },
          %{"clave" => "supermercado", "titulo" => "Supermercado", "calculado" => false}
        ],
        "plano" => %{
          "type" => "FeatureCollection",
          "features" => [
            %{
              "type" => "Feature",
              "geometry" => %{"type" => "Point", "coordinates" => [-103, 20]},
              "properties" => %{
                "c" => "1",
                "t" => "ageb",
                "p" => 10,
                "m" => %{"centro_salud" => 4, "supermercado" => 9}
              }
            }
          ]
        },
        "destinos" => %{"type" => "FeatureCollection", "features" => []}
      }
    end

    test "el enlace de /accesibilidad abre el servicio con sus minutos", %{conn: conn} do
      stub_estados_y_municipio(fn conn ->
        assert conn.request_path == "/accesibilidad/zona"
        Req.Test.json(conn, respuesta_servicios())
      end)

      {:ok, lv, _html} =
        live(
          conn,
          "/mapa?zona=mun:14039&servicio=centro_salud&modo=pie&umbral=15&ver=servicios"
        )

      # Al plano va solo el servicio pintado, no los minutos de todos.
      assert_push_event(lv, "capa_servicios", %{
        servicio: "centro_salud",
        umbral: 15,
        plano: plano
      })

      assert [%{"properties" => %{"m" => m}}] = plano["features"]
      assert m == %{"centro_salud" => 4}

      assert has_element?(lv, "#cinta-servicios", "400 personas a más de 15 minutos a pie")
      assert has_element?(lv, ".rotulo dd", "CLUES")
      lv |> element("#citar-servicios") |> render_click()
      assert has_element?(lv, "#cita-servicios", "Centro de salud")

      html =
        render_submit(lv, "mostrar_servicios", %{
          "servicios_capa" => %{"servicio" => "supermercado", "modo" => "pie", "umbral" => "999"}
        })

      assert html =~ "Ese servicio no se calcula a pie en Guadalajara"
    end

    test "Añadir capa pone el servicio y abre su cinta", %{conn: conn} do
      stub_estados_y_municipio(fn conn ->
        assert conn.request_path == "/accesibilidad/zona"
        Req.Test.json(conn, respuesta_servicios())
      end)

      {:ok, lv, _html} = live(conn, "/mapa?zona=mun:14039")
      lv |> element("#anadir-servicio-centro_salud") |> render_click()

      assert_push_event(lv, "capa_servicios", %{servicio: "centro_salud", umbral: 15})
      assert has_element?(lv, "#cinta-servicios:not([hidden])")
      assert has_element?(lv, "#pestana-servicios[aria-pressed=true]")
      assert has_element?(lv, "#anadir-servicio-centro_salud[aria-pressed=true]")
      assert has_element?(lv, "#anadir-servicios[aria-pressed=true]")
    end

    test "los minutos llevan escala propia: por omisión, los cortes del umbral", %{conn: conn} do
      stub_estados_y_municipio(fn conn -> Req.Test.json(conn, respuesta_servicios()) end)

      {:ok, lv, _html} =
        live(conn, "/mapa?zona=mun:14039&servicio=centro_salud&modo=pie&umbral=15&ver=servicios")

      assert_push_event(lv, "capa_servicios", %{escala: %{cortes: [7.5, 15.0, 30.0]}})
      assert has_element?(lv, "#cinta-servicios .escala", "Minutos a: Centro de salud")
      assert has_element?(lv, "#servicios_escala_form")

      render_change(lv, "escala_servicios", %{
        "escala" => %{"paleta" => "viridis", "metodo" => "iguales", "clases" => "3"}
      })

      # Con un solo lugar salen menos clases; lo que importa es que ya es paleta.
      assert_push_event(lv, "escala_servicios", %{escala: %{claro: [_ | _]}})
      assert_patch(lv) =~ "sesc=viridis:iguales:3"
    end

    test "en auto se van los servicios que solo van a pie", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")
      opcion = "#servicios_capa_form option[value=parada_transporte]"
      assert has_element?(lv, opcion)

      render_change(lv, "cambiar_servicios", %{
        "servicios_capa" => %{
          "servicio" => "parada_transporte",
          "modo" => "auto",
          "umbral" => "x"
        }
      })

      refute has_element?(lv, opcion)
      assert has_element?(lv, "#servicios_capa_form option[value=centro_salud][selected]")
    end

    test "en transporte público pide ese modo y lo dice", %{conn: conn} do
      stub_estados_y_municipio(fn conn ->
        assert conn.query_params["modo"] == "tp"
        Req.Test.json(conn, Map.put(respuesta_servicios(), "modo", "tp"))
      end)

      {:ok, lv, _html} =
        live(conn, "/mapa?zona=mun:14039&servicio=centro_salud&modo=tp&umbral=15&ver=servicios")

      assert has_element?(lv, "#servicios_capa_form option[value=tp][selected]")
      refute has_element?(lv, "#servicios_capa_form option[value=parada_transporte]")
      assert has_element?(lv, "#cinta-servicios [data-lamina-nota]", "en transporte público")
    end

    test "sin GTFS en la zona, el aviso dice por qué no se calcula", %{conn: conn} do
      stub_estados_y_municipio(fn conn ->
        servicio = %{"clave" => "centro_salud", "calculado" => false, "sin_cobertura" => true}

        Req.Test.json(
          conn,
          Map.merge(respuesta_servicios(), %{"modo" => "tp", "servicios" => [servicio]})
        )
      end)

      {:ok, lv, _html} = live(conn, "/mapa?zona=mun:14039")

      html =
        render_submit(lv, "mostrar_servicios", %{
          "servicios_capa" => %{"servicio" => "centro_salud", "modo" => "tp", "umbral" => "15"}
        })

      assert html =~ "en transporte público en Guadalajara: ningún GTFS con horarios reales"
    end
  end

  describe "citas en transporte público" do
    test "los destinos de su fuente y los GTFS como red; las paradas, del GTFS" do
      feed = %{
        "feed" => "jal-setran",
        "titulo" => "Jalisco",
        "productor" => "SETRAN",
        "pagina" => "https://x.test",
        "licencia" => nil,
        "fecha_ref" => "2026-12-16"
      }

      servicio = fn clave ->
        %{
          "clave" => clave,
          "titulo" => "T",
          "grupo_etiqueta" => "personas",
          "fecha" => "2026-12-11",
          "red" => "R5",
          "feeds" => [feed]
        }
      end

      resultado = %{
        "modo" => "tp",
        "zona" => %{"nombre" => "Guadalajara"},
        "servicios" => [servicio.("supermercado"), servicio.("parada_transporte")]
      }

      textos = fn clave ->
        resultado
        |> MapoWeb.Accesibilidad.citas_servicio(clave, 15, "https://mapo.test")
        |> Enum.map_join("\n", &inspect/1)
      end

      super = textos.("supermercado")
      assert super =~ "DENUE" and super =~ "SETRAN" and super =~ "viajes del 2026-12-16"
      assert super =~ "en transporte público"
      paradas = textos.("parada_transporte")
      assert paradas =~ "frecuencias del 2026-12-16" and not (paradas =~ "viajes del")
    end
  end
end
