defmodule MapoWeb.MapaLive.TablaServiciosTest do
  # "Ver como tabla" del acetato Servicios: lo que era /accesibilidad, ahora
  # plantilla de /mapa (docs/producto/accesibilidad.md).
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures
  import MapoWeb.MapaHelpers

  alias MapoWeb.Cotejo

  setup :register_and_log_in_user

  # 1,000 personas: 400 a 5 min o menos, 700 a 20 o menos, 100 sin ruta.
  defp dentro, do: for(m <- 0..120, do: if(m < 5, do: 0, else: if(m < 20, do: 400, else: 700)))

  defp servicio(clave, titulo, extra) do
    Map.merge(
      %{
        "clave" => clave,
        "titulo" => titulo,
        "grupo" => "POBTOT",
        "grupo_etiqueta" => "personas",
        "calculado" => true,
        "total" => 1000,
        "reservados" => 0,
        "sin_ruta" => 100,
        "dentro" => dentro(),
        "fuente" => "DENUE de INEGI",
        "red" => "OSM, perfil foot.lua",
        "fecha" => "2026-11-22",
        "destinos_estado" => 623,
        "destinos_zona" => 12,
        "metodo" => "Minutos a pie por calle.",
        "solo_agebs" => false,
        "sin_calcular" => 0,
        "sin_calcular_lugares" => 0
      },
      extra
    )
  end

  defp resultado(clave, modo) do
    %{
      "zona" => %{
        "clave" => clave,
        "estados" => ["14"],
        "nombre" => "Mezquitic",
        "poblacion" => 1000,
        "municipios" => [%{"cvegeo" => "14061", "nombre" => "Mezquitic", "poblacion" => 1000}],
        "limites" => %{"type" => "FeatureCollection", "features" => []},
        "geojson" => %{
          "type" => "Polygon",
          "coordinates" => [[[-104, 22], [-104, 23], [-103, 23], [-104, 22]]]
        }
      },
      "modo" => modo,
      "max_minutos" => 120,
      "lugares" => 96,
      "agebs" => 4,
      "servicios" => [
        servicio("centro_salud", "Centro de salud", %{
          "reservados" => 2,
          "fuente" => "CLUES de la Secretaría de Salud (DGIS), corte 2026-10"
        }),
        servicio("primaria_publica", "Primaria pública", %{
          "grupo" => "P_6A11",
          "grupo_etiqueta" => "personas de 6 a 11 años",
          "solo_agebs" => true,
          "sin_calcular" => 2178,
          "sin_calcular_lugares" => 92
        }),
        %{
          "clave" => "supermercado",
          "titulo" => "Supermercado",
          "grupo" => "POBTOT",
          "grupo_etiqueta" => "personas",
          "calculado" => false
        }
      ],
      "plano" => %{"type" => "FeatureCollection", "features" => []},
      "destinos" => %{"type" => "FeatureCollection", "features" => []}
    }
  end

  # Dos municipios: uno con la mitad lejos y otro sin calcular.
  defp metropoli(clave, modo) do
    m = fn lugares ->
      %{
        "lugares" => lugares,
        "total" => 100,
        "sin_ruta" => 0,
        "reservados" => 0,
        "sin_calcular" => 0,
        "dentro" => for(i <- 0..120, do: if(i < 20, do: 40, else: 100))
      }
    end

    resultado(clave, modo)
    |> put_in(["zona", "nombre"], "Zona metropolitana de Guadalajara")
    |> put_in(["zona", "municipios"], [
      %{"cvegeo" => "14039", "nombre" => "Guadalajara", "poblacion" => 100},
      %{"cvegeo" => "14051", "nombre" => "Juanacatlán", "poblacion" => 100}
    ])
    |> update_in(["servicios"], fn servicios ->
      for s <- servicios,
          do:
            if(s["calculado"],
              do: Map.put(s, "municipios", %{"14039" => m.(40), "14051" => m.(0)}),
              else: s
            )
    end)
  end

  # mapo_core de mentiras: cada consulta le llega a la prueba.
  defp stub do
    yo = self()

    stub_estados_y_municipio(fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      send(yo, {conn.request_path, conn.query_params})

      case conn.request_path do
        "/accesibilidad/zona" ->
          %{"zona" => z, "modo" => modo} = conn.query_params

          Req.Test.json(
            conn,
            if(z == "zm:14.1.01", do: metropoli(z, modo), else: resultado(z, modo))
          )

        "/riesgos/zona" ->
          conn |> Plug.Conn.put_status(500) |> Req.Test.json(%{})
      end
    end)
  end

  defp ultima_ruta(lv, ultima \\ nil) do
    ultima_ruta(lv, assert_patch(lv, 50))
  rescue
    ArgumentError -> ultima
  end

  test "resumen resta la gente sin ruta y lee el minuto del umbral" do
    s = %{"total" => 1000, "sin_ruta" => 100, "dentro" => dentro()}
    assert Cotejo.resumen(s, 15) == %{dentro: 400, fuera: 500, con_ruta: 900}
    assert Cotejo.resumen(s, 4) == %{dentro: 0, fuera: 900, con_ruta: 900}
    assert Cotejo.resumen(s, 500).dentro == 700
  end

  test "Ver como tabla pone el acetato y lee cada servicio por separado", %{conn: conn} do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14061&ver=servicios")
    refute_received {"/accesibilidad/zona", _}

    html = lv |> element("#ver-tabla-servicios") |> render_click()
    assert_received {"/accesibilidad/zona", %{"zona" => "mun:14061", "modo" => "pie"}}
    # Con la tabla abierta, el plano toma los minutos de los mapas chicos.
    assert_push_event(lv, "capa_servicios", %{activa: true, servicio: "centro_salud", plano: nil})
    assert_push_event(lv, "zona", %{plano: %{}, titulos: titulos})

    assert titulos == %{
             "centro_salud" => "Centro de salud",
             "primaria_publica" => "Primaria pública"
           }

    assert html =~ "Servicios de Mezquitic"
    assert has_element?(lv, "#vista-lista[aria-pressed=true]")
    assert has_element?(lv, "#servicio-centro_salud .cerca", "500")
    assert html =~ "el 55.6 % de 900 con ruta"
    assert html =~ "a más de 15 minutos a pie"
    assert html =~ "INEGI reserva el dato en 2 lugares"
    # Con menos de la mitad del grupo calculado no hay cifra.
    assert has_element?(
             lv,
             "#servicio-primaria_publica .cotejo-ficha[data-estado=rayada]",
             "parcial"
           )

    assert html =~ "Todavía no se calcula a pie para este estado."
    assert ultima_ruta(lv) =~ "stabla=1"

    lv |> element("#ver-tabla-servicios") |> render_click()
    refute has_element?(lv, "#tabla-servicios")
    refute ultima_ruta(lv) =~ "stabla="
  end

  test "elegir un servicio lo pone en el acetato sin consultar; uno sin calcular no", %{
    conn: conn
  } do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14061&servicio=centro_salud&stabla=lista")
    assert_receive {"/accesibilidad/zona", _}
    refute_received {"/accesibilidad/zona", _}

    lv |> element("#ver-primaria_publica") |> render_click()
    refute_received {"/accesibilidad/zona", _}

    assert_push_event(lv, "escala_servicios", %{
      servicio: "primaria_publica",
      titulo: "Primaria pública"
    })

    assert has_element?(lv, "#servicio-primaria_publica.activo", "personas de 6 a 11 años")
    assert has_element?(lv, "#servicios_capa_form option[selected][value=primaria_publica]")
    assert ultima_ruta(lv) =~ "servicio=primaria_publica"

    # Lo mismo desde la cinta, con el mismo modo y umbral.
    lv
    |> form("#servicios_capa_form",
      servicios_capa: %{servicio: "centro_salud", modo: "pie", umbral: "15"}
    )
    |> render_submit()

    refute_received {"/accesibilidad/zona", _}
    assert_push_event(lv, "escala_servicios", %{servicio: "centro_salud"})

    render_click(lv, "ver", %{"clave" => "supermercado"})
    refute_received {"/accesibilidad/zona", _}
    assert has_element?(lv, "#servicio-centro_salud.activo")

    # Cerrada la tabla, otro servicio vuelve a consultar.
    lv |> element("#ver-tabla-servicios") |> render_click()

    lv
    |> form("#servicios_capa_form",
      servicios_capa: %{servicio: "primaria_publica", modo: "pie", umbral: "15"}
    )
    |> render_submit()

    assert_received {"/accesibilidad/zona", _}
    assert_push_event(lv, "capa_servicios", %{servicio: "primaria_publica", plano: %{}})
  end

  test "la matriz por municipio y la zona fija, que va en el enlace", %{conn: conn} do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14061&stabla=matriz&ver=servicios")

    lv |> element("#fijar") |> render_click()
    assert ultima_ruta(lv) =~ "fijas=mun:14061"

    elegir_zona(lv, "zm:14.1.01")
    assert has_element?(lv, "#matriz-14039 td[data-clase='4']", "60 %")
    assert has_element?(lv, "#matriz-14051 td[data-estado=rayada]", "sin calc.")
    assert has_element?(lv, "#matriz button[phx-value-clave=supermercado][disabled]")
    assert has_element?(lv, "#matriz tr[id^=matriz-fija]", "Mezquitic")

    lv |> element("#matriz .cotejo-quitar") |> render_click()
    refute has_element?(lv, "#matriz tr[id^=matriz-fija]")
  end

  test "ocultar un municipio sin volver a consultar; quitar el acetato limpia el plano", %{
    conn: conn
  } do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=zm:14.1.01&stabla=1&ver=servicios")
    assert_receive {"/accesibilidad/zona", _}
    assert_push_event(lv, "municipios_tabla", %{tipo: "servicios", claves: ~w(14039 14051)})

    lv |> element("#elegir-14039") |> render_click()
    lv |> element("#tabla-servicios .tabla-acciones button", "Ocultar 1") |> render_click()
    refute has_element?(lv, "#matriz-14039")
    assert ultima_ruta(lv) =~ "ocultos=14039"
    refute_received {"/accesibilidad/zona", _}

    # Otros minutos consultan de nuevo y lo oculto se queda.
    lv |> form("#servicios_capa_form", servicios_capa: %{umbral: "30"}) |> render_submit()
    assert_receive {"/accesibilidad/zona", _}
    refute has_element?(lv, "#matriz-14039")

    lv |> element("#servicios_capa_form button[phx-click=quitar_servicios]") |> render_click()
    assert_push_event(lv, "municipios_tabla", %{activa: false})
  end

  test "un enlace con fijas las consulta al abrir; otro modo las suelta", %{conn: conn} do
    stub()

    {:ok, lv, _} =
      live(conn, "/mapa?zona=zm:14.1.01&stabla=matriz&fijas=mun:14061&ver=servicios")

    render_async(lv)
    assert has_element?(lv, "#matriz tr[id^=matriz-fija]", "Mezquitic")

    lv
    |> form("#servicios_capa_form",
      servicios_capa: %{servicio: "centro_salud", modo: "auto", umbral: "15"}
    )
    |> render_submit()

    assert_receive {"/accesibilidad/zona", %{"modo" => "auto"}}
    refute has_element?(lv, "#matriz tr[id^=matriz-fija]")
    assert render(lv) =~ "Su grupo a más de 15 minutos en auto"
  end

  test "abrir una tabla cierra la otra", %{conn: conn} do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14061&stabla=1&ver=servicios")
    assert has_element?(lv, "#tabla-servicios")

    render_click(lv, "tabla_riesgos", %{})
    refute has_element?(lv, "#tabla-servicios")
    assert has_element?(lv, "#tabla-riesgos")

    render_click(lv, "tabla_servicios", %{})
    refute has_element?(lv, "#tabla-riesgos")
    assert has_element?(lv, "#tabla-servicios")
  end

  test "cómo citar pone la fuente de los destinos, el censo, la red y el enlace", %{conn: conn} do
    stub()
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14061&stabla=lista&ver=servicios")

    lv |> element("#citar-centro_salud") |> render_click()
    html = render(lv)
    assert html =~ "Catálogo de Clave Única de Establecimientos de Salud (CLUES)"
    assert html =~ "Censo de Población y Vivienda 2020"
    assert html =~ "OpenStreetMap"
    assert html =~ "personas a más de 15 minutos a pie, Mezquitic"
    assert html =~ "stabla=lista"
  end

  describe "/accesibilidad lleva a la plantilla" do
    test "con sus parámetros traducidos", %{conn: conn} do
      for {de, a} <- [
            {"/accesibilidad", "/mapa?modo=pie&stabla=1&ver=servicios"},
            {"/accesibilidad?ent=14&mun=061&modo=auto&umbral=45&servicio=primaria_publica",
             "/mapa?zona=mun:14061&servicio=primaria_publica&modo=auto&umbral=45&stabla=1&ver=servicios"},
            {"/accesibilidad?zona=zm:14.1.01&modo=bici&umbral=x&vista=matriz&fijas=mun:14061",
             "/mapa?zona=zm:14.1.01&modo=pie&stabla=matriz&fijas=mun:14061&ver=servicios"},
            # La estación de transporte masivo solo va a pie.
            {"/accesibilidad?zona=mun:14061&modo=auto&servicio=transporte_masivo",
             "/mapa?zona=mun:14061&modo=auto&stabla=1&ver=servicios"}
          ] do
        assert redirected_to(get(conn, de)) == a, de
      end
    end

    test "y la abre con la zona puesta", %{conn: conn} do
      stub()

      {:ok, lv, _} =
        live(conn, redirected_to(get(conn, "/accesibilidad?ent=14&mun=061&modo=auto&umbral=45")))

      assert render(lv) =~ "a más de 45 minutos en auto"
      assert has_element?(lv, "#cinta-servicios:not([hidden]) #tabla-servicios")
    end
  end
end
