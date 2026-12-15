defmodule MapoWeb.MapaLive.TablaRiesgosTest do
  # "Ver como tabla" del acetato Riesgos: lo que era /riesgos, ahora plantilla de
  # /mapa (docs/producto/vista-riesgos.md).
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  defp gente(personas, total, corto) do
    %{
      "personas" => personas,
      "total" => total,
      "pct" => personas * 100 / total,
      "cuenta" => 1,
      "detalle" => "#{corto} en rojo",
      "corto" => corto,
      "sin_medicion" => false
    }
  end

  defp categoria(clave, texto) do
    %{
      "categoria" => clave,
      "texto" => texto,
      "severa" => 15,
      "cortes" => 119,
      "detalle" => "15 de 119 en D2+",
      "corto" => "15 de 119"
    }
  end

  defp grupos(pob),
    do: %{"POBTOT" => %{"etiqueta" => "personas", "valor" => pob, "reservados" => 0}}

  defp resultado(zona) do
    %{
      "zona" =>
        Map.merge(
          %{
            "geojson" => %{
              "type" => "Polygon",
              "coordinates" => [[[-104, 19], [-104, 20], [-103, 20], [-104, 19]]]
            },
            "km2" => 705.1,
            "limites" => %{"type" => "FeatureCollection", "features" => []},
            "municipios" => [
              %{"cvegeo" => "14015", "nombre" => "Autlán de Navarro", "poblacion" => 64_931}
            ]
          },
          zona
        ),
      "cerca_m" => 1000,
      "alrededor_km" => 50,
      "poblacion" => %{
        "agebs" => 33,
        "localidades" => 139,
        "grupos" => grupos(64_931),
        "urbanas_por_punto" => 0,
        "pob_urbanas_por_punto" => 0
      },
      "metodo_poblacion" => "AGEB urbanos y localidades del ITER.",
      "bloques" => [
        %{
          "clave" => "agua_superficial",
          "titulo" => "Calidad del agua superficial",
          "fuente" => "Conagua, RENAMECA",
          "fecha_dato" => "2012 a 2025",
          "nivel" => "punto (sitio de monitoreo)",
          "metodo" => "Semáforo de Conagua tal cual.",
          "hechos" => ["1 sitio dentro de la zona: 1 en rojo."],
          "poblacion_cerca" => nil,
          "capa" => %{
            "type" => "FeatureCollection",
            "features" => [
              %{
                "type" => "Feature",
                "geometry" => %{"type" => "Point", "coordinates" => [-104.3, 19.7]},
                "properties" => %{"semaforo" => "ROJO"}
              }
            ]
          },
          "medida" => %{
            "tipo" => "gente",
            "zona" => gente(1_575, 64_931, "1 de 1"),
            "municipios" => %{"14015" => gente(1_575, 64_931, "1 de 1")}
          }
        },
        %{
          "clave" => "sequia",
          "titulo" => "Sequía",
          "fuente" => "SMN, Monitor de Sequía",
          "fecha_dato" => "2003 a 2026-10-31",
          "nivel" => "municipio",
          "metodo" => "Categoría del Monitor.",
          "hechos" => ["Autlán de Navarro: anormalmente seco al 2026-10-31."],
          "poblacion_cerca" => nil,
          "capa" => nil,
          "medida" => %{
            "tipo" => "categoria",
            "zona" => categoria("D0", "anormalmente seco"),
            "municipios" => %{"14015" => categoria("D0", "anormalmente seco")}
          }
        }
      ]
    }
  end

  defp autlan, do: resultado(%{"tipo" => "municipios", "clave" => "mun:14015"})

  # Dos municipios: uno con sitios de la red y otro sin medición.
  defp metropoli do
    resultado(%{"tipo" => "metropoli", "clave" => "zm:14.1.01"})
    |> put_in(["zona", "municipios"], [
      %{"cvegeo" => "14039", "nombre" => "Guadalajara", "poblacion" => 1_385_629},
      %{"cvegeo" => "14051", "nombre" => "Juanacatlán", "poblacion" => 30_855}
    ])
    |> update_in(["bloques"], fn [agua, sequia] ->
      [
        put_in(agua, ["medida", "municipios"], %{
          "14039" => gente(554_252, 1_385_629, "1 de 2"),
          "14051" => %{"sin_medicion" => true, "pct" => 0.0, "total" => 30_855}
        }),
        put_in(sequia, ["medida", "municipios"], %{
          "14039" => categoria("sin", "sin anomalía"),
          "14051" => categoria("D2", "sequía severa")
        })
      ]
    end)
  end

  # mapo_core de mentiras: la consulta de la zona la contesta `zona`; las capas
  # del acetato, vacías. Cada pedido le llega a la prueba.
  defp stub(zona) do
    yo = self()

    stub_estados_y_municipio(fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      send(yo, {conn.request_path, conn.query_params})

      case conn.request_path do
        "/riesgos/zona" -> zona.(conn)
        "/riesgos/capas" -> Req.Test.json(conn, %{"capas" => []})
      end
    end)
  end

  defp por_zona(conn) do
    if conn.query_params["zona"] == "zm:14.1.01",
      do: Req.Test.json(conn, metropoli()),
      else: Req.Test.json(conn, autlan())
  end

  defp error(status, detalle) do
    fn conn -> conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"detail" => detalle}) end
  end

  # La URL que quedó al final: assert_patch da el primer patch pendiente.
  defp ultima_ruta(lv, ultima \\ nil) do
    ultima_ruta(lv, assert_patch(lv, 50))
  rescue
    ArgumentError -> ultima
  end

  test "Ver como tabla consulta la zona de /mapa con la cercanía del acetato", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&riesgos=fuego&cerca=500&ver=riesgos")
    assert_receive {"/riesgos/capas", _}
    refute_received {"/riesgos/zona", _}

    lv |> element("#ver-tabla-riesgos") |> render_click()
    assert_receive {"/riesgos/zona", %{"zona" => "mun:14015", "cerca_m" => "500"}}
    html = render_async(lv)

    assert html =~ "Riesgos de Autlán de Navarro"
    assert has_element?(lv, "#vista-lista[aria-pressed=true]")
    assert has_element?(lv, "#bloque-sequia .cotejo-ficha[data-color='D0']", "D0")
    assert ultima_ruta(lv) =~ "tabla=1"

    lv |> element("#ver-tabla-riesgos") |> render_click()
    refute has_element?(lv, "#tabla-riesgos")
    refute ultima_ruta(lv) =~ "tabla="
  end

  test "un peligro queda solo en el plano y elegirlo otra vez regresa los de antes", %{
    conn: conn
  } do
    stub(&por_zona/1)

    {:ok, lv, _} =
      live(conn, "/mapa?zona=mun:14015&riesgos=fuego,descargas&tabla=lista&ver=riesgos")

    assert_receive {"/riesgos/capas", %{"peligros" => "descargas,fuego"}}
    render_async(lv)

    lv |> element("#ver-agua_superficial") |> render_click()
    assert_receive {"/riesgos/capas", %{"peligros" => "agua_superficial"}}
    assert has_element?(lv, "#bloque-agua_superficial .procedencia", "Conagua, RENAMECA")
    ruta = ultima_ruta(lv)
    assert ruta =~ "peligro=agua_superficial"
    assert ruta =~ "riesgos=agua_superficial"

    lv |> element("#ver-agua_superficial") |> render_click()
    assert_receive {"/riesgos/capas", %{"peligros" => "descargas,fuego"}}
    refute ultima_ruta(lv) =~ "peligro="

    # Sin acetato puesto, soltar el peligro lo quita del plano.
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&tabla=lista&ver=riesgos")
    render_async(lv)
    lv |> element("#ver-agua_superficial") |> render_click()
    assert_push_event(lv, "capa_riesgos", %{activa: true})
    lv |> element("#ver-agua_superficial") |> render_click()
    assert_push_event(lv, "capa_riesgos", %{activa: false})

    # Una clave que no es de un bloque no hace nada.
    render_click(lv, "ver", %{"clave" => "inventada"})
    refute has_element?(lv, ".cotejo-renglon.abierto")
  end

  test "varios municipios abren en matriz; los mapas chicos se dibujan", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=zm:14.1.01&tabla=1&ver=riesgos")
    render_async(lv)

    assert has_element?(lv, "#vista-matriz[aria-pressed=true]")
    assert has_element?(lv, "#matriz-14039 td[data-clase='3']", "40 %")
    # Sin sitios de la red no hay medición: no es 0 %.
    assert has_element?(lv, "#matriz-14051 td[data-estado=rayada]", "sin red")
    assert_push_event(lv, "zona", %{capas: [%{clave: "agua_superficial"}], gente: gente})

    # La gente por peligro, para "Descargar": la zona y cada municipio.
    agua = Enum.filter(gente, &(&1["clave_peligro"] == "agua_superficial"))
    assert Enum.map(agua, & &1["cvegeo"]) == [nil, "14039", "14051"]

    assert %{"personas" => 554_252, "lugar" => "Guadalajara", "cerca_m" => 1000} =
             Enum.at(agua, 1)

    assert %{"sin_medicion" => true, "medida" => "gente"} = Enum.at(agua, 2)
    assert Enum.any?(gente, &(&1["clave_peligro"] == "sequia" and &1["categoria"] == "D2"))

    # Sin acetato puesto, "Descargar" lleva igual las fuentes de la tabla.
    render_hook(lv, "lamina", %{})
    assert_reply(lv, %{fuentes_por_capa: %{"riesgos" => fuentes}})
    assert "Conagua, RENAMECA" in fuentes and "SMN, Monitor de Sequía" in fuentes

    lv |> element("#vista-mapas") |> render_click()
    assert has_element?(lv, "#mapas-chicos:not([hidden]) canvas[data-clave=agua_superficial]")
    assert ultima_ruta(lv) =~ "tabla=mapas"

    lv |> element("#mapa-agua_superficial") |> render_click()
    assert has_element?(lv, "#mapa-agua_superficial.activa")
  end

  test "un municipio se elige, en la matriz o en el plano, y se oculta", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=zm:14.1.01&tabla=1&ver=riesgos")
    render_async(lv)
    assert_push_event(lv, "municipios_tabla", %{activa: true, claves: ~w(14039 14051)})
    # La zona entera no se elige.
    refute has_element?(lv, "#matriz-zona input")

    lv |> element("#elegir-14051") |> render_click()
    assert_push_event(lv, "municipios_tabla", %{elegidas: ["14051"], enfocar: "14051"})
    # Un toque que abrió la ficha de un punto no lo suelta.
    render_hook(lv, "muni_elegir", %{"clave" => "14051", "plano" => true, "solo" => true})
    assert has_element?(lv, "#matriz-14051.elegida")
    render_hook(lv, "muni_elegir", %{"clave" => "99999", "plano" => true})
    refute has_element?(lv, ".tabla-acciones button", "Ocultar 2")

    lv |> element("#tabla-riesgos .tabla-acciones button", "Ocultar 1") |> render_click()
    assert_push_event(lv, "municipios_tabla", %{ocultas: ["14051"], elegidas: []})
    refute has_element?(lv, "#matriz-14051")
    assert has_element?(lv, "#municipios-cuenta", "2 municipios, 1 oculto.")
    assert ultima_ruta(lv) =~ "ocultos=14051"

    # En lista no hay renglones que elegir, pero lo oculto se sigue diciendo.
    lv |> element("#vista-lista") |> render_click()
    assert_push_event(lv, "municipios_tabla", %{elegible: false, ocultas: ["14051"]})
    assert has_element?(lv, "#tabla-riesgos .ocultas-titulo", "Oculto (1)")
    refute has_element?(lv, "#tabla-riesgos .tabla-acciones")

    lv |> element("#ver-tabla-riesgos") |> render_click()
    assert_push_event(lv, "municipios_tabla", %{activa: false})
    refute ultima_ruta(lv) =~ "ocultos="
  end

  test "el enlace regresa los municipios ocultos; uno solo no se elige ni se oculta", %{
    conn: conn
  } do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=zm:14.1.01&tabla=1&ocultos=14039,14120,x&ver=riesgos")
    render_async(lv)
    refute has_element?(lv, "#matriz-14039")
    ruta = ultima_ruta(lv)
    assert ruta =~ "ocultos=14039"
    refute ruta =~ "14120"

    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&tabla=matriz&ver=riesgos")
    render_async(lv)
    refute has_element?(lv, "#tabla-riesgos .tabla-municipios")
    refute has_element?(lv, "#matriz input")
  end

  test "una zona se deja fija y se compara con la siguiente", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&tabla=matriz&ver=riesgos")
    render_async(lv)

    lv |> element("#fijar") |> render_click()
    assert has_element?(lv, "#fijar[disabled]")
    assert ultima_ruta(lv) =~ "fijas=mun:14015"

    elegir_zona(lv, "zm:14.1.01")
    assert_receive {"/riesgos/zona", %{"zona" => "zm:14.1.01"}}
    render_async(lv)
    assert has_element?(lv, "#matriz tr .cotejo-zona", "Autlán de Navarro")
    assert has_element?(lv, "#matriz-14039")

    lv |> element("#matriz .cotejo-quitar") |> render_click()
    refute has_element?(lv, "#matriz tr .cotejo-zona", "Autlán de Navarro")
  end

  test "un enlace con fijas las consulta al abrir; la que no resuelve se suelta", %{conn: conn} do
    stub(&por_zona/1)

    {:ok, lv, _} =
      live(conn, "/mapa?zona=zm:14.1.01&tabla=matriz&fijas=mun:14015~nada:1&ver=riesgos")

    render_async(lv)
    assert has_element?(lv, "#matriz tr .cotejo-zona", "Autlán de Navarro")
    refute render(lv) =~ "del enlace..."
  end

  test "otra cercanía en el acetato vuelve a consultar y suelta las fijas", %{conn: conn} do
    stub(fn conn ->
      Req.Test.json(
        conn,
        Map.put(autlan(), "cerca_m", String.to_integer(conn.query_params["cerca_m"]))
      )
    end)

    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&riesgos=fuego&tabla=matriz&ver=riesgos")
    assert_receive {"/riesgos/zona", %{"cerca_m" => "1000"}}
    render_async(lv)
    lv |> element("#fijar") |> render_click()

    lv
    |> form("#riesgos_capa_form", riesgos_capa: %{peligros: ["fuego"], cerca_m: "500"})
    |> render_submit()

    assert_receive {"/riesgos/zona", %{"cerca_m" => "500"}}
    render_async(lv)
    refute has_element?(lv, "#fijar[disabled]")
    refute has_element?(lv, "#matriz .cotejo-quitar")
  end

  test "el alrededor del acetato va a la consulta", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&riesgos=sismos&alrededor=100&tabla=1")
    assert_receive {"/riesgos/zona", %{"alrededor_km" => "100", "cerca_m" => "1000"}}
    assert render_async(lv) =~ "Riesgos de Autlán de Navarro"
  end

  test "cada bloque cita su fuente con el enlace de /mapa", %{conn: conn} do
    stub(&por_zona/1)
    {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&tabla=lista&peligro=sequia&ver=riesgos")
    render_async(lv)

    lv |> element("#citar-sequia") |> render_click()
    html = lv |> element("#cita-sequia") |> render()
    assert html =~ "SMN, Conagua. (s. f.). Monitor de Sequía de México"
    assert html =~ "Procesado por Mapo: Sequía, Autlán de Navarro, por municipio."
    assert html =~ "/mapa?"
    assert html =~ "peligro=sequia"

    lv |> element("#ver-poblacion") |> render_click()
    lv |> element("#citar-poblacion") |> render_click()
    assert has_element?(lv, "#cita-poblacion", "Censo de Población y Vivienda 2020")

    render_click(lv, "citar", %{"clave" => "inventada"})
    assert has_element?(lv, "#cita-poblacion")
  end

  test "los errores de mapo_core se dicen", %{conn: conn} do
    for {zona, texto} <- [
          {error(422, "la zona mide 78,601 km²"), "La zona no sirve: la zona mide 78,601 km²."},
          {error(404, "nada"), "Esa zona no toca nada cargado en Mapo."},
          {error(500, "boom"), "No se pudo consultar la zona"}
        ] do
      stub(zona)
      {:ok, lv, _} = live(conn, "/mapa?zona=mun:14015&tabla=1&ver=riesgos")
      assert render_async(lv) =~ texto
    end
  end

  test "sin zona la tabla lo pide y no consulta", %{conn: conn} do
    stub(fn _ -> raise "no debería consultar" end)
    {:ok, lv, _} = live(conn, "/mapa?ver=riesgos")
    lv |> element("#ver-tabla-riesgos") |> render_click()
    assert has_element?(lv, "#tabla-riesgos", "Elige una zona arriba")
  end

  describe "/riesgos lleva a la plantilla" do
    test "con sus parámetros traducidos", %{conn: conn} do
      for {de, a} <- [
            {"/riesgos",
             "/mapa?riesgos=agua_superficial,agua_subterranea,descargas,retc,fuego&tabla=1&ver=riesgos"},
            {"/riesgos?zona=mun:14039&cerca=500&vista=matriz",
             "/mapa?zona=mun:14039&riesgos=agua_superficial,agua_subterranea,descargas,retc,fuego&cerca=500&tabla=matriz&ver=riesgos"},
            {"/riesgos?zona=mun:14039&peligro=sequia&alrededor=100&fijas=mun:14015",
             "/mapa?zona=mun:14039&riesgos=sequia&alrededor=100&tabla=1&peligro=sequia&fijas=mun:14015&ver=riesgos"},
            {"/riesgos?modo=municipio&ent=14&mun=015&cerca=7",
             "/mapa?zona=mun:14015&riesgos=agua_superficial,agua_subterranea,descargas,retc,fuego&tabla=1&ver=riesgos"},
            {"/riesgos?modo=circulo&lat=19.7&lon=-104.3&radio=2.5&peligro=poblacion",
             "/mapa?zona=cir:-104.3,19.7,2500&riesgos=agua_superficial,agua_subterranea,descargas,retc,fuego&tabla=1&peligro=poblacion&ver=riesgos"},
            {"/riesgos?modo=circulo&lat=19.7&lon=-104.3&radio=900",
             "/mapa?riesgos=agua_superficial,agua_subterranea,descargas,retc,fuego&tabla=1&ver=riesgos"}
          ] do
        assert redirected_to(get(conn, de)) == a, de
      end
    end

    test "y la abre con la zona consultada", %{conn: conn} do
      stub(&por_zona/1)
      {:ok, lv, _} = live(conn, redirected_to(get(conn, "/riesgos?zona=mun:14015&vista=lista")))
      assert render_async(lv) =~ "Riesgos de Autlán de Navarro"
      assert has_element?(lv, "#cinta-riesgos:not([hidden]) #tabla-riesgos")
    end
  end
end
