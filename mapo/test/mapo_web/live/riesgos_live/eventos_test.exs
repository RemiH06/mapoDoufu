defmodule MapoWeb.RiesgosLive.EventosTest do
  # Lo que ha pasado cerca en /riesgos (sesión 32): el grupo, el alrededor en la
  # consulta y en la URL, la matriz sin sismos, volcanes ni ciclones, y las citas.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  setup :register_and_log_in_user

  defp bloque(clave, titulo, extra) do
    Map.merge(
      %{
        "clave" => clave,
        "titulo" => titulo,
        "fuente" => "INEGI",
        "fecha_dato" => "1900 a 2026",
        "nivel" => "punto",
        "metodo" => "Método de #{clave}.",
        "hechos" => ["Hecho de #{clave}."],
        "poblacion_cerca" => nil,
        "capa" => nil,
        "medida" => nil
      },
      extra
    )
  end

  defp conteo(n, e, d),
    do: %{
      "cuenta" => n,
      "emergencias" => e,
      "desastres" => d,
      "detalle" => "#{e} emergencias y #{d} desastres"
    }

  defp gente(pct),
    do: %{
      "personas" => 10,
      "total" => 1000,
      "pct" => pct,
      "cuenta" => 1,
      "detalle" => "1",
      "corto" => "1"
    }

  defp resultado(alrededor) do
    municipios = [
      %{"cvegeo" => "14039", "nombre" => "Guadalajara", "poblacion" => 1_385_629},
      %{"cvegeo" => "14120", "nombre" => "Zapopan", "poblacion" => 1_476_491}
    ]

    %{
      "zona" => %{
        "tipo" => "municipios",
        "clave" => "mun:14039,14120",
        "geojson" => %{
          "type" => "Polygon",
          "coordinates" => [[[-105, 20], [-105, 21], [-104, 21], [-105, 20]]]
        },
        "km2" => 2_500.0,
        "limites" => %{"type" => "FeatureCollection", "features" => []},
        "municipios" => municipios
      },
      "cerca_m" => 1000,
      "alrededor_km" => alrededor,
      "poblacion" => %{
        "agebs" => 1,
        "localidades" => 1,
        "grupos" => %{
          "POBTOT" => %{"etiqueta" => "personas", "valor" => 301_868, "reservados" => 0}
        },
        "urbanas_por_punto" => 0,
        "pob_urbanas_por_punto" => 0
      },
      "metodo_poblacion" => "Censo.",
      "bloques" => [
        bloque("sismos", "Sismos", %{
          "alrededor_km" => alrededor,
          "resumen" => "M 7.3 la mayor",
          "hechos" => ["USGS: 51 sismos.", "Los dos catálogos no se suman."]
        }),
        bloque("masa", "Movimientos en masa", %{
          "medida" => %{
            "tipo" => "gente",
            "zona" => gente(0.0),
            "municipios" => %{"14039" => gente(0.0), "14120" => gente(12.0)}
          }
        }),
        bloque("ciclones", "Ciclones tropicales", %{
          "alrededor_km" => alrededor,
          "resumen" => "40 ciclones"
        }),
        bloque("declaratorias", "Declaratorias de emergencia y de desastre", %{
          "medida" => %{
            "tipo" => "conteo",
            "zona" => conteo(3, 2, 1),
            "municipios" => %{"14039" => conteo(3, 2, 1), "14120" => conteo(0, 0, 0)}
          },
          "lista" => [
            %{
              "texto" =>
                "2019, emergencia por fenómeno hidrometeorológico: Narda. Empate aproximado de «Puerta Vallarta».",
              "url" => "https://www.dof.gob.mx/nota_detalle.php?codigo=5575905",
              "fecha" => nil
            }
          ]
        })
      ]
    }
  end

  defp stub(fun) do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      responder_zona(conn) ||
        case conn.request_path do
          "/riesgos/zona" -> fun.(Plug.Conn.fetch_query_params(conn))
        end
    end)
  end

  defp responde(test_pid) do
    stub(fn conn ->
      send(test_pid, {:consulta, conn.query_params})
      Req.Test.json(conn, resultado(String.to_integer(conn.query_params["alrededor_km"])))
    end)
  end

  test "el alrededor va a mapo_core y solo se escribe en la URL si no es el de omisión", %{
    conn: conn
  } do
    responde(self())
    {:ok, lv, _} = live(conn, "/riesgos?zona=mun:14039,14120&cerca=1000")
    render_async(lv)
    assert_receive {:consulta, %{"alrededor_km" => "50", "cerca_m" => "1000"}}

    # Otro alrededor vuelve a consultar sola, como la cercanía.
    lv |> form("#riesgos_form", riesgos: %{"alrededor_km" => "100"}) |> render_change()
    render_async(lv)
    assert_receive {:consulta, %{"alrededor_km" => "100"}}
    assert_patch(lv) =~ "alrededor=100"
    assert has_element?(lv, "#abrir-mapa[href*='alrededor=100']")

    # Un alrededor inventado en la URL no consulta.
    {:ok, lv, _} = live(conn, "/riesgos?zona=mun:14039&alrededor=75")
    assert render(lv) =~ "Elige hasta dónde buscar"
  end

  test "la lista lleva el grupo con el resumen de lo de alrededor y la lista del DOF", %{
    conn: conn
  } do
    responde(self())
    {:ok, lv, _} = live(conn, "/riesgos?zona=mun:14039,14120&vista=lista")
    html = render_async(lv)

    assert html =~ "Lo que ha pasado cerca"
    assert has_element?(lv, "#bloque-sismos .cotejo-ficha", "M 7.3 la mayor")
    # Sin celda de clase: no es una parte de la gente.
    refute has_element?(lv, "#bloque-sismos [data-estado=rayada]")
    assert has_element?(lv, "#bloque-declaratorias .cotejo-ficha[data-estado=conteo]", "3")

    lv |> element("#ver-sismos") |> render_click()
    assert has_element?(lv, "#bloque-sismos .procedencia", "a menos de 50 km")
    assert_push_event(lv, "solo", %{clave: "sismos"})

    lv |> element("#ver-declaratorias") |> render_click()
    assert has_element?(lv, "#lista-declaratorias a[href^='https://www.dof.gob.mx']", "DOF")
    assert has_element?(lv, "#lista-declaratorias li", "Empate aproximado de «Puerta Vallarta»")
  end

  test "la matriz deja fuera sismos y ciclones; las declaratorias son un conteo", %{conn: conn} do
    responde(self())
    {:ok, lv, _} = live(conn, "/riesgos?zona=mun:14039,14120")
    render_async(lv)

    assert has_element?(lv, "#vista-matriz[aria-pressed=true]")
    assert has_element?(lv, "#matriz th button[phx-value-clave=masa]")
    assert has_element?(lv, "#matriz th button[phx-value-clave=declaratorias]")
    refute has_element?(lv, "#matriz th button[phx-value-clave=sismos]")
    refute has_element?(lv, "#matriz th button[phx-value-clave=ciclones]")
    assert has_element?(lv, "#matriz-14120 td[data-clase='2']", "12 %")
    assert has_element?(lv, "#matriz-14039 td[data-estado=conteo]", "2 y 1")
    # Los mapas chicos sí llevan los de alrededor.
    assert has_element?(lv, "#mapa-ciclones")
  end

  test "sismos se citan con sus dos catálogos", %{conn: conn} do
    responde(self())
    {:ok, lv, _} = live(conn, "/riesgos?zona=mun:14039,14120&vista=lista&peligro=sismos")
    render_async(lv)

    html = lv |> element("#citar-sismos") |> render_click()
    assert html =~ "Inventario Nacional de Fenómenos Geológicos"
    assert html =~ "Earthquake Catalog (ComCat)"
  end

  test "lo de alrededor se dibuja y entra al acetato de /mapa" do
    assert MapoWeb.Cotejo.dibujable?("ciclones")

    assert {"declaratorias", "Declaratorias de emergencia y desastre"} in MapoWeb.Cotejo.dibujables()

    assert MapoWeb.Cotejo.tinta("sismos") == "--e-sismo"
    assert MapoWeb.Eventos.en_url(50) == nil and MapoWeb.Eventos.en_url("200") == "200"
  end
end
