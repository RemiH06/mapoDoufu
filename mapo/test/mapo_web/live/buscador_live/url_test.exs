defmodule MapoWeb.BuscadorLive.UrlTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  alias MapoWeb.BuscadorLive.Url

  @catalogo %{
    "intenciones" => [
      %{"intencion" => "donde_poner", "nombre" => "Dónde", "huecos" => ["rubro", "municipios"]},
      %{"intencion" => "cuantos", "nombre" => "Contar", "huecos" => ["rubro", "municipios"]}
    ],
    "sectores" => [
      %{
        "sector" => "otros",
        "nombre" => "Otros comercios",
        "buscar" => "otros",
        "rubros" => [%{"rubro" => "floreria", "nombre" => "Florería", "buscar" => "floreria"}]
      }
    ],
    "edades" => [%{"edad" => "p_18a24", "nombre" => "18 a 24 años"}],
    "indicadores_zonas" => [%{"indicador" => "pobtot", "nombre" => "Población total"}]
  }

  @vacia %{
    "intencion" => nil,
    "rubro" => nil,
    "sector" => nil,
    "municipios" => [],
    "minutos" => nil,
    "edad" => nil,
    "solo_publicos" => false,
    "lat" => nil,
    "lon" => nil
  }

  describe "leer/2" do
    test "toma lo que pasa el catálogo y los rangos" do
      params = %{
        "que" => "cuantos",
        "rubro" => "floreria",
        "minutos" => "15",
        "edad" => "p_18a24",
        "publicos" => "1",
        "punto" => "20.67,-103.35"
      }

      assert Url.leer(params, @catalogo) == %{
               "intencion" => "cuantos",
               "rubro" => "floreria",
               "sector" => nil,
               "minutos" => 15,
               "edad" => "p_18a24",
               "solo_publicos" => true,
               "lat" => 20.67,
               "lon" => -103.35
             }
    end

    test "lo de fuera se ignora; sin intención válida, nada" do
      raro = %{"que" => "cuantos", "minutos" => "999", "edad" => "x", "punto" => "50,-103"}
      assert Url.leer(raro, @catalogo) == %{"intencion" => "cuantos", "solo_publicos" => false}

      # Un rubro que no existe no tapa un sector que sí.
      con_sector = %{"que" => "cuantos", "rubro" => "x", "sector" => "otros"}
      assert %{"rubro" => nil, "sector" => "otros"} = Url.leer(con_sector, @catalogo)

      assert Url.leer(%{"que" => "borrar", "rubro" => "floreria"}, @catalogo) == %{}
      assert Url.leer(%{"q" => "florerías"}, @catalogo) == %{}
      assert Url.leer(%{"que" => "cuantos"}, nil) == %{}
    end
  end

  test "ruta/3 y leer/2 van y vuelven; misma?/2 no ve el orden" do
    plantilla =
      Map.merge(@vacia, %{
        "intencion" => "donde_poner",
        "rubro" => "floreria",
        "minutos" => 10,
        "lat" => 20.5,
        "lon" => -103.25
      })

    zona = %{"tipo" => "municipios", "clave" => "mun:14039,14120"}
    ruta = Url.ruta("florería en Guadalajara", zona, plantilla)

    assert ruta ==
             "/buscador?q=florer%C3%ADa%20en%20Guadalajara&zona=mun:14039,14120" <>
               "&que=donde_poner&rubro=floreria&minutos=10&punto=20.5,-103.25"

    params = ruta |> URI.parse() |> Map.get(:query) |> URI.decode_query()

    assert Map.take(Url.leer(params, @catalogo), ~w(intencion rubro minutos lat lon)) ==
             Map.take(plantilla, ~w(intencion rubro minutos lat lon))

    # Un estado entero no va en el enlace, ni una plantilla sin intención.
    assert Url.ruta("x", %{"tipo" => "estado", "clave" => "ent:14"}, @vacia) == "/buscador?q=x"

    assert Url.misma?("/buscador?a=1&b=2", "http://localhost/buscador?b=2&a=1")
    refute Url.misma?("/buscador?a=1", "http://localhost/buscador?a=2")
    refute Url.misma?(nil, "http://localhost/buscador?a=1")
  end

  test "citas/2 trae las fuentes de la intención y el IMSS si salió" do
    resultado = %{
      "intencion" => "cuantos",
      "cifras" => %{"que" => "Florería", "empleo_formal" => %{"periodo" => "2026-09-30"}}
    }

    [denue, imss] = Url.citas(resultado, "https://mapo.remlam.dev/buscador?q=x")
    assert denue.apa =~ "Directorio Estadístico Nacional de Unidades Económicas"
    assert denue.apa =~ "Procesado por Mapo: Florería."
    assert imss.apa =~ "Datos de septiembre de 2026."
    assert imss.apa =~ "https://mapo.remlam.dev/buscador?q=x"
  end

  describe "en la pantalla" do
    setup :register_and_log_in_user

    setup do
      prueba = self()

      Req.Test.stub(Mapo.MapoCore, fn conn ->
        responder_zona(conn) || responder(conn, prueba)
      end)

      :ok
    end

    defp responder(conn, prueba) do
      f = &%{"type" => "Feature", "properties" => &1, "geometry" => %{}}

      case conn.request_path do
        "/geo/estados" ->
          Req.Test.json(conn, %{"features" => [f.(%{"cvegeo" => "14", "nomgeo" => "Jalisco"})]})

        "/geo/municipios" ->
          Req.Test.json(conn, %{
            "features" => [
              f.(%{"cve_mun" => "120", "nomgeo" => "Zapopan"}),
              f.(%{"cve_mun" => "039", "nomgeo" => "Guadalajara"})
            ]
          })

        "/buscador/catalogo" ->
          Req.Test.json(conn, @catalogo)

        "/buscador/interpretar" ->
          # La pregunta dice otra cosa: manda lo que trae el enlace.
          Req.Test.json(conn, %{
            "plantilla" => Map.merge(@vacia, %{"intencion" => "cuantos"}),
            "faltan" => [],
            "avisos" => [],
            "reconocidos" => []
          })

        "/buscador/resolver" ->
          {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
          send(prueba, {:resolver, Jason.decode!(cuerpo)["plantilla"]})

          Req.Test.json(conn, %{
            "intencion" => "cuantos",
            "capas" => %{},
            "cifras" => %{"que" => "Florería", "total_negocios" => 305, "municipios" => []},
            "avisos" => []
          })

        "/buscador/patron" ->
          Plug.Conn.send_resp(conn, 502, "{}")
      end
    end

    test "el enlace da la plantilla, se reescribe al resolver y se cita con él", %{conn: conn} do
      {:ok, lv, _html} =
        live(conn, "/buscador?q=algo&zona=mun:14039,14120&que=cuantos&rubro=floreria")

      render_async(lv)

      assert_received {:resolver, p}
      assert p["intencion"] == "cuantos"
      assert p["rubro"] == "floreria"
      assert Enum.sort(p["municipios"]) == ["039", "120"]

      assert_patch(lv, "/buscador?q=algo&zona=mun:14039,14120&que=cuantos&rubro=floreria")
      # La ruta que escribió la pantalla no se vuelve a resolver.
      refute_received {:resolver, _}

      html = lv |> element("#citar-respuesta") |> render_click()
      assert html =~ "INEGI. (s. f.). Directorio Estadístico Nacional de Unidades Económicas"
      assert has_element?(lv, "#cita-respuesta-enlace", "que=cuantos&rubro=floreria")

      lv |> element("#citar-respuesta") |> render_click()
      refute has_element?(lv, "#cita-respuesta")
    end
  end
end
