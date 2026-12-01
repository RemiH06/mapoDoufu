defmodule MapoWeb.MapaLive.IndexTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures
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

  describe "riesgos y servicios" do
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
  end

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

  test "mostrar_coloreado pushes the layer event", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        assert conn.request_path == "/coloreado/municipios"

        Req.Test.json(conn, Map.put(coleccion_con_una_feature(), "num_colores", 1))
      end)

    lv
    |> element("[phx-click='mostrar_coloreado']")
    |> render_click()

    assert_push_event(lv, "capa_coloreado", %{activa: true})
  end

  test "mostrar_coloreado without an estado shows a flash", %{conn: conn} do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
    end)

    {:ok, lv, _html} = live(conn, ~p"/mapa")

    html = lv |> element("[phx-click='mostrar_coloreado']") |> render_click()

    assert html =~ "Elige una zona"
  end

  test "an empty coloreado from mapo_core shows an honest message", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
      end)

    html = lv |> element("[phx-click='mostrar_coloreado']") |> render_click()

    assert html =~ "no tiene municipios cargados en esa zona"
  end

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

    test "tocar una pestaña abre su cinta y tocarla otra vez la cierra", %{conn: conn} do
      stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
      {:ok, lv, html} = live(conn, ~p"/mapa")

      assert html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)

      html = lv |> element(".pestana[aria-controls=cinta-coropleta]") |> render_click()
      refute html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)

      html = lv |> element(".pestana[aria-controls=cinta-coropleta]") |> render_click()
      assert html =~ ~s(id="cinta-coropleta" class="cinta pegado" hidden)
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
        ~w(coropleta propios meta isocrona riesgos transporte voronoi servicios vivienda coloreado)

      render_hook(lv, "ordenar", %{"orden" => orden})
      assert_push_event(lv, "orden_capas", %{orden: ^orden})
      assert ["pestana-coropleta" | _] = pestanas(lv)

      render_hook(lv, "ordenar", %{"orden" => ~w(coropleta propios inventada)})
      render_hook(lv, "ordenar", %{"orden" => "coropleta"})
      assert ["pestana-coropleta", "pestana-propios" | _] = pestanas(lv)
    end

    test "los botones de la cinta también mueven la pila", %{conn: conn} do
      lv =
        montar_con_ubicacion(conn, fn conn ->
          Req.Test.json(conn, coropleta_con_valores([10, 20]))
        end)

      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
      |> render_submit()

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
          "voronoi",
          "servicios",
          "vivienda",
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

  describe "enlace permanente y cómo citar" do
    defp stub_con_carga(extra) do
      stub_estados_y_municipio(fn conn ->
        case conn.request_path do
          "/fuentes/carga" -> Req.Test.json(conn, %{"cargada" => "2026-11-17"})
          _ -> extra.(conn)
        end
      end)
    end

    test "la URL reconstruye estado, municipio, acetato y cinta", %{conn: conn} do
      yo = self()

      stub_con_carga(fn conn ->
        assert conn.request_path == "/censo/choropleth"
        send(yo, {:censo, conn.query_string})
        Req.Test.json(conn, coleccion_con_una_feature())
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?ent=14&mun=039&censo=graproes&ver=coropleta")

      assert_receive {:censo, consulta}
      assert consulta =~ "indicador=graproes" and consulta =~ "zona=mun%3A14039"
      assert_push_event(lv, "zona_elegida", %{geojson: _})
      assert_push_event(lv, "capa_coropleta", %{activa: true})
      refute has_element?(lv, "#cinta-coropleta[hidden]")
      assert has_element?(lv, ".rotulo-titulo", "Guadalajara, Jalisco")
      assert has_element?(lv, "#coropleta_capa_form option[selected][value=graproes]")
    end

    test "parámetros raros caen al valor por defecto sin error", %{conn: conn} do
      # El catálogo de vivienda se pide para saber que "nada" no está en él.
      stub_con_carga(fn %{request_path: "/vivienda/catalogo"} = conn ->
        Req.Test.json(conn, %{"indicadores" => [], "segmentos" => [], "anios_sniiv" => []})
      end)

      {:ok, lv, _html} =
        live(
          conn,
          "/mapa?ent=99&mun=039&censo=x%27%3BDROP&viv=nada&alcance=a,b,c&piel=zzz&ver=propios&anio=1"
        )

      assert has_element?(lv, ".rotulo-titulo", "México")
      assert has_element?(lv, ".rotulo dd", "sin acetatos")
      refute render(lv) =~ "DROP"
    end

    test "un punto fuera de México o minutos de más no piden la isócrona", %{conn: conn} do
      stub_con_carga(fn _ -> raise "no debería llamarse" end)
      {:ok, lv, _html} = live(conn, "/mapa?alcance=40.7,-74.0,10")
      assert has_element?(lv, ".pestana[aria-controls=cinta-isocrona]", "en la charola")
      {:ok, lv, _html} = live(conn, "/mapa?alcance=20.67,-103.35,9999")
      assert has_element?(lv, ".pestana[aria-controls=cinta-isocrona]", "en la charola")
    end

    test "poner un acetato escribe la URL sin agregar historial", %{conn: conn} do
      stub_con_carga(fn conn -> Req.Test.json(conn, coleccion_con_una_feature()) end)
      {:ok, lv, _html} = live(conn, ~p"/mapa")

      elegir_zona(lv, "ent:14")
      assert_patch(lv, "/mapa?zona=ent:14")

      elegir_zona(lv, "mun:14039")
      assert_patch(lv, "/mapa?zona=mun:14039")

      lv
      |> form("#coropleta_capa_form", coropleta_capa: %{"indicador" => "pobtot"})
      |> render_submit()

      assert_patch(lv, "/mapa?zona=mun:14039&censo=pobtot")

      lv |> element("[phx-click='quitar_coropleta']") |> render_click()
      assert_patch(lv, "/mapa?zona=mun:14039")
    end

    test "los alcances guardan su punto y sus minutos; la cita lleva el censo si se contó", %{
      conn: conn
    } do
      stub_con_carga(fn conn ->
        case conn.request_path do
          "/isocronas/calcular" ->
            Req.Test.json(conn, %{"poligono" => %{}, "metodo" => "carretera_real"})

          "/isocronas/poblacion" ->
            Req.Test.json(conn, poblacion(2))
        end
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?alcance=20.67,-103.35,15;20.7,-103.4,30")

      refute_push_event(lv, "modo_isocrona", %{activo: true})
      assert_push_event(lv, "capa_isocrona", %{activa: true, isocronas: [_, _]})
      assert has_element?(lv, "#isocrona_capa_form input[value='30']")

      lv |> element("#citar-isocrona") |> render_click()
      assert has_element?(lv, "#cita-isocrona", "Colaboradores de OpenStreetMap")
      assert has_element?(lv, "#cita-isocrona", "15 min desde 20.67000, -103.35000; 30 min desde")
      assert has_element?(lv, "#cita-isocrona", "método carretera_real")
      assert has_element?(lv, "#cita-isocrona", "población dentro de cada alcance en auto")
    end

    test "la cita pone la fuente original primero, su versión y el enlace", %{conn: conn} do
      yo = self()

      stub_estados_y_municipio(fn
        %{request_path: "/fuentes/carga"} = conn ->
          send(yo, {:carga, conn.query_string})
          Req.Test.json(conn, %{"cargada" => "2026-11-17"})

        conn ->
          Req.Test.json(conn, coleccion_con_una_feature())
      end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?ent=14&censo=pobtot&ver=coropleta")

      lv |> element("#citar-coropleta") |> render_click()

      html = lv |> element("#cita-coropleta") |> render()
      assert html =~ "INEGI. (2021). Censo de Población y Vivienda 2020"

      assert html =~
               "Procesado por Mapo: Población total (personas) por AGEB, Jalisco; tabla cargada en Mapo el 2026-11-17."

      assert html =~ "@misc{inegi_censo2020_mapo_"
      assert html =~ "author = {{Instituto Nacional de Estadística y Geografía}}"
      assert html =~ "/mapa?zona=ent:14&amp;censo=pobtot&amp;ver=coropleta"
      assert_receive {:carga, consulta}
      assert consulta =~ "tabla=censo" and consulta =~ "cve_ent=14"

      # Otra vista ya no es lo que se citaba: la cita se cierra.
      lv |> element("[phx-click='quitar_coropleta']") |> render_click()
      refute has_element?(lv, "#cita-coropleta")
    end

    test "el mapa completo recibe el lugar, cada fuente con su versión y el equipo", %{
      conn: conn,
      scope: scope
    } do
      team = Mapo.TeamsFixtures.team_fixture(scope, %{name: "Planeación"})
      sesion = Mapo.SesionesFixtures.sesion_fixture(scope, team, %{"nombre" => "Recorrido"})
      stub_con_carga(fn conn -> Req.Test.json(conn, coleccion_con_una_feature()) end)

      {:ok, lv, _html} =
        live(conn, ~p"/mapa?ent=14&censo=pobtot&municipios=1&sesion=#{sesion.id}")

      render_hook(lv, "lamina", %{})

      assert_reply(lv, %{
        lugar: "Jalisco",
        equipo: "Planeación",
        sesion: "Recorrido",
        enlace: enlace,
        fuentes: fuentes,
        fecha: fecha,
        fuentes_por_capa: %{"coropleta" => [censo], "coloreado" => [_marco]}
      })

      assert censo in fuentes

      assert fecha =~ ~r/^\d{1,2} de [a-z]+ de \d{4}$/
      # El enlace es la vista; la sesión del equipo no va en él.
      assert enlace =~ "/mapa?zona=ent:14"
      refute enlace =~ "sesion"

      assert "INEGI (2021). Censo de Población y Vivienda 2020: principales resultados por AGEB y manzana urbana. Datos de 2020. Tabla cargada en Mapo el 2026-11-17." in fuentes

      assert Enum.any?(fuentes, &(&1 =~ "Marco Geoestadístico"))
    end

    test "la sesión del equipo va en la barra pero no en el enlace de la cita", %{
      conn: conn,
      scope: scope
    } do
      team = Mapo.TeamsFixtures.team_fixture(scope, %{name: "Planeación"})
      sesion = Mapo.SesionesFixtures.sesion_fixture(scope, team, %{"nombre" => "Recorrido"})
      stub_con_carga(fn conn -> Req.Test.json(conn, coleccion_con_una_feature()) end)

      {:ok, lv, _html} = live(conn, ~p"/mapa?ent=14&municipios=1&sesion=#{sesion.id}")

      assert_push_event(lv, "capa_coloreado", %{activa: true})
      lv |> element(".pestana[aria-controls=cinta-coloreado]") |> render_click()
      lv |> element("#citar-coloreado") |> render_click()

      enlace = lv |> element("#cita-coloreado-enlace") |> render()
      assert enlace =~ "municipios=1"
      refute enlace =~ "sesion"
      assert has_element?(lv, "#cita-coloreado", "Marco Geoestadístico")
    end

    test "vivienda reconstruye indicador, año, segmento y ficha; la cita lleva las cuatro fuentes",
         %{conn: conn} do
      yo = self()

      stub_con_carga(fn conn ->
        case conn.request_path do
          "/vivienda/catalogo" ->
            Req.Test.json(conn, %{
              "indicadores" => [
                %{
                  "clave" => "sniiv_acciones",
                  "fuente" => "SNIIV",
                  "etiqueta" => "Créditos",
                  "unidad" => "acciones"
                }
              ],
              "segmentos" => ["Media"],
              "anios_sniiv" => [%{"anio" => 2025, "meses" => 12}]
            })

          "/vivienda/municipios" ->
            send(yo, {:vivienda, conn.query_string})

            Req.Test.json(conn, %{
              "type" => "FeatureCollection",
              "features" => [%{}],
              "indicador" => %{
                "clave" => "sniiv_acciones",
                "etiqueta" => "Créditos",
                "unidad" => "acciones"
              },
              "nivel" => "municipio",
              "anio" => 2025,
              "meses" => 12,
              "segmento" => "Media",
              "metodo" => "Suma de acciones."
            })

          "/vivienda/ficha" ->
            Req.Test.json(conn, %{"cve_mun" => "039", "nombre" => "Guadalajara"})
        end
      end)

      {:ok, lv, _html} =
        live(conn, ~p"/mapa?ent=14&viv=sniiv_acciones&anio=2025&seg=Media&ficha=039&ver=vivienda")

      assert_receive {:vivienda, consulta}
      assert consulta =~ "anio=2025" and consulta =~ "segmento=Media"
      assert has_element?(lv, "#ficha-vivienda", "Guadalajara")

      lv |> element("#citar-vivienda") |> render_click()
      html = lv |> element("#cita-vivienda") |> render()
      assert html =~ "Datos de 2025, segmento Media."
      assert html =~ "Índice SHF" and html =~ "Encuesta Intercensal 2025" and html =~ "ENVI"
      assert html =~ "ficha de vivienda de Guadalajara"

      # La ficha que la URL escribe hoy (cvegeo) se abre igual que la de tres dígitos.
      {:ok, lv, _html} = live(conn, ~p"/mapa?ent=14&viv=sniiv_acciones&ficha=14039")
      assert has_element?(lv, "#ficha-vivienda", "Guadalajara")
    end

    test "un año o segmento fuera del catálogo no llega a mapo_core", %{conn: conn} do
      yo = self()

      stub_con_carga(fn conn ->
        case conn.request_path do
          "/vivienda/catalogo" ->
            Req.Test.json(conn, %{
              "indicadores" => [
                %{
                  "clave" => "sniiv_acciones",
                  "fuente" => "SNIIV",
                  "etiqueta" => "C",
                  "unidad" => "a"
                }
              ],
              "segmentos" => ["Media"],
              "anios_sniiv" => [%{"anio" => 2025, "meses" => 12}]
            })

          "/vivienda/municipios" ->
            send(yo, {:vivienda, conn.query_string})
            Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
        end
      end)

      {:ok, _lv, _html} = live(conn, "/mapa?ent=14&viv=sniiv_acciones&anio=1900&seg=%27x")

      assert_receive {:vivienda, consulta}
      refute consulta =~ "anio" or consulta =~ "segmento"
    end
  end
end
