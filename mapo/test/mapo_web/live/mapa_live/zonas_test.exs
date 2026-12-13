defmodule MapoWeb.MapaLive.ZonasTest do
  # El acetato "Zonas candidatas" de /mapa (docs/producto/buscador.md). La tabla
  # ligada y los criterios se prueban en buscador_live/candidatas_test.exs.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  @enlace "/mapa?zona=mun:14039&candidatas=rubro:floreria&ver=zonas"

  defp clave(n), do: "140390001" <> String.pad_leading("#{n}", 4, "0")

  defp responder(conn, prueba) do
    case conn.request_path do
      "/buscador/catalogo" ->
        Req.Test.json(conn, %{
          "sectores" => [
            %{
              "sector" => "comercio",
              "nombre" => "Comercio",
              "buscar" => "comercio",
              "rubros" => [
                %{"rubro" => "floreria", "nombre" => "Florerías", "buscar" => "floreria"}
              ]
            }
          ],
          "indicadores_zonas" => [
            %{"indicador" => "pobtot", "nombre" => "Población total"},
            %{"indicador" => "p_60ymas", "nombre" => "Población de 60 años o más"}
          ]
        })

      "/buscador/zonas" ->
        {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
        send(prueba, {:zonas, Jason.decode!(cuerpo)})

        Req.Test.json(conn, %{
          "indicador" => "pobtot",
          "etiqueta" => "Población total",
          "metodo" => "carretera_real",
          "criterios" => %{"minimo" => 2598, "minutos" => 2, "orden" => "indicador"},
          "total" => 10,
          "total_candidatas" => 2,
          "descartes" => %{"sin_dato" => 1, "por_indicador" => 4, "por_minutos" => 5},
          "filas" =>
            for(
              n <- 1..2,
              do: %{
                "cvegeo" => clave(n),
                "ageb" => "000#{n}",
                "municipio" => "Guadalajara",
                "lat" => 20.6,
                "lon" => -103.3,
                "valor" => 3000 + n,
                "minutos" => 4.5
              }
            ),
          "avisos" => []
        })

      "/censo/choropleth" ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" =>
            for(
              n <- 1..5,
              do: %{
                "type" => "Feature",
                "geometry" => %{"type" => "Point", "coordinates" => [-103.3, 20.6]},
                "properties" => %{"cvegeo" => clave(n), "valor_choropleth" => n}
              }
            )
        })

      _ ->
        conn |> Plug.Conn.put_status(502) |> Req.Test.json(%{})
    end
  end

  defp abrir(conn, ruta) do
    prueba = self()
    stub_estados_y_municipio(&responder(&1, prueba))
    {:ok, lv, _} = live(conn, ruta)
    render_async(lv)
    lv
  end

  defp ocultar(lv, n) do
    lv |> element("#elegir-#{clave(n)}") |> render_click()
    lv |> element(~s(.zonas [phx-click*="tabla_ocultar"])) |> render_click()
  end

  describe "con cuenta" do
    setup :register_and_log_in_user

    test "elegir un giro calcula las zonas y las manda con su geometría", %{conn: conn} do
      lv = abrir(conn, "/mapa?zona=mun:14039&ver=zonas")
      assert has_element?(lv, "#cinta-zonas button[popovertarget=menu-rubros-mapa]")

      render_hook(lv, "elegir_giro", %{"que" => "rubro:floreria"})
      assert assert_patch(lv) =~ "candidatas=rubro:floreria"
      render_async(lv)

      assert_received {:zonas,
                       %{
                         "cve_ent" => "14",
                         "minimo" => nil,
                         "plantilla" => %{
                           "intencion" => "donde_poner",
                           "rubro" => "floreria",
                           "municipios" => ["039"],
                           "solo_publicos" => false
                         }
                       }}

      assert has_element?(lv, "#cinta-zonas", "Florerías")
      assert has_element?(lv, "#zona-#{clave(1)}")
      # La isócrona por renglón es del buscador: aquí está "Alcance en auto".
      refute has_element?(lv, "[phx-click=ver_zona]")

      claves = [clave(1), clave(2)]

      assert_push_event(lv, "capa_zonas", %{
        activa: true,
        cvegeos: ^claves,
        etiqueta: "Población total",
        geojson: %{
          "features" => [%{"properties" => %{"valor" => 3001, "minutos" => 4.5}}, _]
        }
      })
    end

    test "los criterios y lo oculto van en el enlace sin chocar con Riesgos", %{conn: conn} do
      lv = abrir(conn, @enlace <> "&c_minimo=900&c_cerca=5&c_ocultas=#{clave(2)}")
      assert_received {:zonas, %{"minimo" => 900, "minutos" => 5, "sentido" => "cerca"}}
      assert has_element?(lv, "#cinta-zonas", "Oculto (1)")

      ocultar(lv, 1)
      ruta = assert_patch(lv)
      assert ruta =~ "c_cerca=5"
      assert ruta =~ "c_ocultas=#{clave(1)},#{clave(2)}"
      refute ruta =~ ~r/[?&]cerca=/
    end

    test "quitar las saca del plano y del enlace", %{conn: conn} do
      lv = abrir(conn, @enlace)
      lv |> element("#cinta-zonas [phx-click=quitar_zonas]") |> render_click()
      assert_push_event(lv, "capa_zonas", %{activa: false})
      refute assert_patch(lv) =~ "candidatas"
    end

    test "un giro que no existe se ignora; una zona de todo el estado lo dice", %{conn: conn} do
      lv = abrir(conn, "/mapa?zona=mun:14039&candidatas=rubro:raro&ver=zonas")
      refute_received {:zonas, _}
      refute has_element?(lv, "#cinta-zonas .zonas")

      lv = abrir(conn, "/mapa?zona=ent:14&candidatas=rubro:floreria")
      refute_received {:zonas, _}
      assert render(lv) =~ "elige uno o varios municipios"
    end

    test "un mapa guardado lleva todo lo oculto y la cita no lo menciona", %{
      conn: conn,
      scope: scope
    } do
      {:ok, mapa} =
        Mapo.Mapas.crear(scope, %{
          "nombre" => "Florerías",
          "vista" => "mapa",
          "params" => %{
            "zona" => "mun:14039",
            "candidatas" => "rubro:floreria",
            "c_ocultas" => Enum.map_join(1..40, ",", &clave/1)
          }
        })

      ruta = MapoWeb.GuardarMapa.ruta(mapa)
      assert ruta =~ "c_ocultas=mapa"

      lv = abrir(conn, ruta <> "&ver=zonas")
      assert has_element?(lv, "#cinta-zonas", "Oculto (40)")
      assert has_element?(lv, "#guardar-abierto", "guardado el")

      html = lv |> element("#citar-zonas") |> render_click()
      assert html =~ "zonas candidatas (AGEB) para"
      refute element(lv, "#cita-zonas") |> render() =~ "ocultas=mapa"
    end
  end

  test "sin cuenta, la cinta invita a entrar y el enlace no calcula nada", %{conn: conn} do
    lv = abrir(conn, @enlace)
    refute_received {:zonas, _}
    assert has_element?(lv, "#cinta-zonas", "piden cuenta")
  end

  describe "AlMapa.ruta/1" do
    alias MapoWeb.BuscadorLive.AlMapa

    @catalogo %{
      "sectores" => [
        %{
          "sector" => "comercio",
          "nombre" => "Comercio",
          "rubros" => [%{"rubro" => "floreria", "nombre" => "Florerías"}]
        }
      ]
    }

    defp al_mapa(intencion, plantilla, extra \\ %{}) do
      %{
        resultado: %{"intencion" => intencion},
        resuelta: plantilla,
        catalogo: @catalogo,
        zona: %{"clave" => "mun:14039"}
      }
      |> Map.merge(extra)
      |> AlMapa.ruta()
      |> URI.parse()
      |> Map.get(:query)
      |> URI.decode_query()
    end

    test "cada pregunta abre los acetatos que dicen lo mismo" do
      floreria = %{"rubro" => "floreria", "sector" => nil}

      assert al_mapa("cuantos", floreria) ==
               %{"zona" => "mun:14039", "negocios" => "Florerías", "ver" => "voronoi"}

      cerca = Map.merge(floreria, %{"lat" => 20.6, "lon" => -103.3, "minutos" => 10})

      assert %{"alcance" => "20.6,-103.3,10", "negocios" => "Florerías"} =
               al_mapa("cuantos_cerca", cerca)

      assert %{"censo" => "p_18a24"} = al_mapa("donde_contratar", %{"edad" => "p_18a24"})
      assert AlMapa.ruta(%{resultado: nil}) == nil
    end
  end
end
