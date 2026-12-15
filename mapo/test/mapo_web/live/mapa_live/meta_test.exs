defmodule MapoWeb.MapaLive.MetaTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  alias MapoWeb.Metas

  setup :register_and_log_in_user

  describe "plantillas" do
    test "vacío en el censo es lo de la zona; fuera de rango se dice" do
      p = Metas.plantilla("transporte")
      valores = Metas.valores_iniciales(p)
      assert valores == %{"densos" => "", "frecuente" => "10", "sin_auto" => ""}

      assert {:ok, %{valores: %{"densos" => nil, "frecuente" => 10}}} =
               Metas.normalizar(p, valores, nil, nil)

      assert {:error, motivo} = Metas.normalizar(p, %{valores | "frecuente" => "500"}, nil, nil)
      assert motivo =~ "de 1 a 120 minutos"

      assert {:error, _} = Metas.normalizar(p, %{valores | "sin_auto" => "120"}, nil, nil)
    end

    test "el punto requerido falta y el opcional quita su criterio" do
      r = Metas.plantilla("restaurante")
      assert {:error, motivo} = Metas.normalizar(r, Metas.valores_iniciales(r), nil, nil)
      assert motivo =~ "el restaurante"

      s = Metas.plantilla("sucursal")
      assert {:error, _} = Metas.normalizar(s, Metas.valores_iniciales(s), "  ", nil)
      {:ok, estado} = Metas.normalizar(s, Metas.valores_iniciales(s), "cafetería", nil)
      assert Enum.map(Metas.criterios(estado), & &1.id) == ~w(gente competencia ocupada)

      {:ok, con_punto} =
        Metas.normalizar(s, Metas.valores_iniciales(s), "cafetería", {20.67, -103.35})

      assert %{tipo: "alcance", op: ">", lat: 20.67, punto: "de tu sucursal actual"} =
               Enum.find(Metas.criterios(con_punto), &(&1.id == "lejos"))
    end

    test "cada plantilla trae valores que pasan y su clave no se repite" do
      claves = Enum.map(Metas.plantillas(), & &1.clave)
      assert claves == Enum.uniq(claves)

      for p <- Metas.plantillas() do
        assert {:ok, estado} =
                 Metas.normalizar(p, Metas.valores_iniciales(p), "farmacia", {20.67, -103.35})

        assert Enum.map(Metas.criterios(estado), & &1.id) == Enum.map(p.criterios, & &1.id)
      end
    end

    test "el criterio de calle: vacío es lo de la zona, y cada uno con su rango" do
      p = Metas.plantilla("arboles")
      valores = %{Metas.valores_iniciales(p) | "calor" => "42.5"}
      {:ok, estado} = Metas.normalizar(p, valores, nil, nil)

      assert [
               %{tipo: "calle", indicador: "dosel", op: "<=", valor: nil},
               %{tipo: "calle", indicador: "temperatura", op: ">=", valor: 42.5} | _
             ] = Metas.criterios(estado)

      assert {:error, motivo} = Metas.normalizar(p, %{valores | "calor" => "90"}, nil, nil)
      assert motivo =~ "de 0 a 80"
    end

    test "la guardería trae su giro puesto: no se pide" do
      p = Metas.plantilla("guarderia")
      {:ok, estado} = Metas.normalizar(p, Metas.valores_iniciales(p), nil, nil)

      assert %{giro: "guardería", valor: 2} =
               Enum.find(Metas.criterios(estado), &(&1.id == "competencia"))
    end

    test "la lista va por grupos y no deja ninguna fuera" do
      opciones = Metas.opciones()
      assert Enum.map(opciones, &elem(&1, 0)) |> Enum.uniq() |> length() == length(opciones)

      assert Enum.flat_map(opciones, fn {_grupo, metas} -> Enum.map(metas, &elem(&1, 1)) end) ==
               Enum.map(Metas.plantillas(), & &1.clave)
    end

    test "rentar pide lo contrario de protección civil: lejos del peligro" do
      for {clave, op} <- [{"rentar", "<"}, {"proteccion_civil", ">="}] do
        p = Metas.plantilla(clave)
        {:ok, estado} = Metas.normalizar(p, Metas.valores_iniciales(p), nil, nil)
        assert %{op: ^op} = Enum.find(Metas.criterios(estado), &(&1.tipo == "riesgo"))
      end
    end

    test "la URL ida y vuelta, con lo raro ignorado" do
      p = Metas.plantilla("restaurante")

      {:ok, estado} =
        Metas.normalizar(
          p,
          %{Metas.valores_iniciales(p) | "jovenes" => "15"},
          nil,
          {20.67361, -103.39274}
        )

      params =
        estado
        |> Metas.a_url(["sin_auto"])
        |> Enum.reject(fn {_k, v} -> v in [nil, false] end)
        |> Map.new(fn {k, v} -> {Atom.to_string(k), v} end)

      assert params["meta_val"] =~ "jovenes:15"
      assert params["meta_punto"] == "20.67361,-103.39274"
      assert {:ok, ^estado, ["sin_auto"]} = Metas.de_url(params)

      assert {:ok, _, []} = Metas.de_url(%{params | "meta_fuera" => "nada,otra"})
      assert :error = Metas.de_url(%{params | "meta_punto" => "40,-103"})
      assert :error = Metas.de_url(%{params | "meta_val" => "cerca:999"})
      assert :error = Metas.de_url(%{"meta" => "puntaje"})
    end

    test "la intersección cuenta aparte a quien le falta un dato" do
      lugares = [
        {100, %{"a" => true, "b" => true}},
        {50, %{"a" => true, "b" => nil}},
        {30, %{"a" => false, "b" => nil}},
        {nil, %{"a" => true, "b" => true}}
      ]

      assert Metas.interseccion(lugares, ["a", "b"]) == %{
               todos: %{lugares: 2, personas: 100},
               falta: %{lugares: 1, personas: 50}
             }

      assert Metas.interseccion(lugares, ["b"]).falta == %{lugares: 2, personas: 80}
      assert Metas.interseccion(lugares, []).todos == %{lugares: 0, personas: 0}
    end
  end

  defp respuesta_meta(criterios) do
    resumen = fn si, no, sin ->
      %{
        "si" => %{"lugares" => si, "personas" => si * 1000, "reservados" => 0},
        "no" => %{"lugares" => no, "personas" => no * 1000, "reservados" => 0},
        "sin_dato" => %{"lugares" => sin, "personas" => sin * 1000, "reservados" => 0}
      }
    end

    textos = %{
      "densos" =>
        {"8,500 o más personas por km² en su AGEB (la de los AGEB de la zona juntos)", "censo"},
      "frecuente" => {"Parada con paso cada 15 minutos o menos: más de 10 min a pie", "gtfs"},
      "sin_auto" =>
        {"40.0 % o más de las viviendas habitadas no tiene automóvil (lo de la zona entera)",
         "censo"}
    }

    %{
      "zona" => %{"clave" => "mun:14039", "nombre" => "Guadalajara"},
      "total" => %{"lugares" => 3, "personas" => 3000, "reservados" => 0},
      "agebs" => 3,
      "municipios" => %{"14039" => "Guadalajara"},
      "criterios" =>
        for c <- criterios do
          {texto, fuente} = Map.get(textos, c["id"], {"Un criterio del cruce", "censo"})

          cita =
            if fuente == "gtfs",
              do: %{
                "fuente" => "gtfs",
                "feeds" => [
                  %{
                    "feed" => "jal-setran",
                    "titulo" => "GTFS de la ZMG",
                    "productor" => "SETRAN Jalisco",
                    "pagina" => "https://example.org",
                    "licencia" => nil,
                    "fecha_ref" => "2025-09-01"
                  }
                ],
                "red" => "OSM a pie",
                "calculado" => "2026-11-25"
              },
              else: %{"fuente" => fuente}

          Map.merge(
            %{
              "id" => c["id"],
              "tipo" => c["tipo"],
              "op" => c["op"],
              "corto" => "Corto de #{c["id"]}",
              "texto" => texto,
              "metodo" => "Así se mide.",
              "cita" => cita,
              "aviso" => nil,
              "grupo_etiqueta" => nil
            },
            resumen.(2, 1, 0)
          )
        end,
      "plano" => %{
        "type" => "FeatureCollection",
        "features" =>
          for {clave, k} <- [
                {"1403900010001", %{"densos" => true, "frecuente" => true, "sin_auto" => true}},
                {"1403900010002", %{"densos" => true, "frecuente" => nil, "sin_auto" => true}},
                {"1403900010003", %{"densos" => false, "frecuente" => true, "sin_auto" => false}}
              ] do
            %{
              "type" => "Feature",
              "geometry" => %{"type" => "Point", "coordinates" => [-103.3, 20.6]},
              "properties" => %{
                "c" => clave,
                "t" => "ageb",
                "p" => 1000,
                "k" => k,
                "v" => %{"sin_auto" => String.to_integer(String.last(clave)) * 10.0}
              }
            }
          end
      }
    }
  end

  # mapo_core: la zona, la meta y, para los acetatos de apoyo, que no hay nada.
  defp stub_meta(test_pid) do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      responder_zona(conn) ||
        case conn.request_path do
          "/buscador/catalogo" ->
            Req.Test.json(conn, %{
              "intenciones" => [],
              "sectores" => [
                %{
                  "sector" => "salud",
                  "nombre" => "Salud",
                  "buscar" => "salud",
                  "rubros" => [
                    %{
                      "rubro" => "farmacia",
                      "nombre" => "Farmacia",
                      "buscar" => "farmacia botica"
                    }
                  ]
                }
              ]
            })

          "/metas/evaluar" ->
            {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
            pedido = Jason.decode!(cuerpo)
            send(test_pid, {:meta, pedido})
            Req.Test.json(conn, respuesta_meta(pedido["criterios"]))

          _ ->
            Plug.Conn.send_resp(conn, 404, Jason.encode!(%{"detail" => "nada"}))
        end
    end)
  end

  test "elegir una plantilla, calcular y apagar un criterio", %{conn: conn} do
    stub_meta(self())
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&ver=meta")

    lv |> form("#meta_form", meta: %{plantilla: "transporte"}) |> render_change()
    assert has_element?(lv, "#cinta-meta", "sin un camión que pase seguido")

    lv
    |> form("#meta_form",
      meta: %{plantilla: "transporte", valores: %{densos: "", frecuente: "12", sin_auto: "40"}}
    )
    |> render_submit()

    assert_receive {:meta, %{"zona" => "mun:14039", "criterios" => criterios}}
    assert Enum.map(criterios, & &1["id"]) == ~w(densos frecuente sin_auto)
    assert %{"valor" => nil} = Enum.find(criterios, &(&1["id"] == "densos"))
    assert %{"valor" => 12, "op" => ">"} = Enum.find(criterios, &(&1["id"] == "frecuente"))

    assert_push_event(lv, "capa_meta", %{activa: true, activos: ~w(densos frecuente sin_auto)})
    assert has_element?(lv, ".meta-suma", "Cumplen los 3 criterios prendidos: 1 de 3")
    assert has_element?(lv, ".meta-suma", "En 1 más (1,000 personas) no se sabe")
    assert has_element?(lv, "#pestana-meta[aria-pressed=true]")
    assert has_element?(lv, ".rotulo dd", "INEGI, GTFS")

    lv |> element(".meta-prender[phx-value-id=frecuente]") |> render_click()
    assert_push_event(lv, "meta_estado", %{activos: ~w(densos sin_auto)})
    assert has_element?(lv, ".meta-suma", "Cumplen los 2 criterios prendidos: 2 de 3")
    assert_patch(lv) =~ "meta_fuera=frecuente"

    lv |> element("#citar-meta") |> render_click()
    # El GTFS ya no se cita: su criterio está apagado.
    assert has_element?(lv, "#cita-meta", "INEGI")
    refute has_element?(lv, "#cita-meta", "SETRAN")

    lv |> element("#cinta-meta button[phx-click=quitar_meta]") |> render_click()
    assert_push_event(lv, "capa_meta", %{activa: false})
  end

  describe "la tabla de lugares" do
    @enlace "/mapa?zona=mun:14039&meta=transporte&meta_val=densos:,frecuente:10,sin_auto:&ver=meta"

    test "lista los que cumplen, con su cifra o su sí en cada criterio", %{conn: conn} do
      stub_meta(self())
      {:ok, lv, _html} = live(conn, @enlace)

      assert has_element?(lv, "#lugares-cuenta", "1 lugar cumple")
      assert has_element?(lv, "#lugar-1403900010001", "Guadalajara · 0001")
      assert has_element?(lv, "#lugar-1403900010001 td.num", "10.0")
      assert has_element?(lv, "#lugar-1403900010001 td.num", "sí")
      refute has_element?(lv, "#lugar-1403900010002")

      # Apagado el criterio que le faltaba, entra; y su columna sigue ahí, tenue.
      lv |> element(".meta-prender[phx-value-id=frecuente]") |> render_click()
      assert has_element?(lv, "#lugar-1403900010002 td.apagada", "sin dato")
      refute has_element?(lv, "#lugar-1403900010003")
    end

    test "ordenar por un criterio va en el enlace", %{conn: conn} do
      stub_meta(self())
      {:ok, lv, _html} = live(conn, @enlace <> "&meta_fuera=frecuente")

      renglones = fn ->
        Regex.scan(~r/id="lugar-\d+(\d)"/, render(lv)) |> Enum.map(&List.last/1)
      end

      assert renglones.() == ["1", "2"]

      # sin_auto es "o más": primero el que más se pasa.
      lv |> element("#orden-sin_auto") |> render_click()
      assert renglones.() == ["2", "1"]
      assert assert_patch(lv) =~ "meta_orden=sin_auto"
    end

    test "elegir y ocultar: sale de la tabla y del plano, y va en el enlace", %{conn: conn} do
      stub_meta(self())
      {:ok, lv, _html} = live(conn, @enlace)

      # Desde el plano: el que no cumple no tiene renglón que elegir.
      render_hook(lv, "meta_tabla_elegir", %{"clave" => "1403900010003", "plano" => true})
      refute has_element?(lv, "tr.elegida")
      render_hook(lv, "meta_tabla_elegir", %{"clave" => "1403900010001", "plano" => true})
      assert_push_event(lv, "meta_estado", %{elegidas: ["1403900010001"], enfocar: nil})
      assert_push_event(lv, "a_la_vista", %{id: "lugar-1403900010001"})

      lv |> element("#cinta-meta .tabla-acciones button", "Ocultar 1") |> render_click()
      assert_push_event(lv, "meta_estado", %{elegidas: [], ocultas: ["1403900010001"]})
      assert assert_patch(lv) =~ "meta_ocultas=1403900010001"
      assert has_element?(lv, "#lugares-cuenta", "1 lugar cumple, 1 oculto.")
      # La suma de la meta no cambia: ocultar no es dejar de cumplir.
      assert has_element?(lv, ".meta-suma", "Cumplen los 3 criterios prendidos: 1 de 3")

      lv |> element("#cinta-meta .ocultas-titulo") |> render_click()
      lv |> element("#lugares-ocultas [phx-value-clave='1403900010001']") |> render_click()
      assert has_element?(lv, "#lugar-1403900010001")
    end

    test "el enlace regresa lo oculto de la zona y olvida lo ajeno; quitar la meta lo borra", %{
      conn: conn
    } do
      stub_meta(self())
      {:ok, lv, _html} = live(conn, @enlace <> "&meta_ocultas=1403900010001,1412000010001,x")
      assert_push_event(lv, "capa_meta", %{ocultas: ["1403900010001"]})
      assert has_element?(lv, "#cinta-meta .ocultas-titulo", "Oculto (1)")

      lv |> element("#cinta-meta .meta-form button[phx-click=quitar_meta]") |> render_click()
      refute assert_patch(lv) =~ "meta_ocultas"
    end
  end

  test "sin el punto del restaurante no calcula; con el clic sí", %{conn: conn} do
    stub_meta(self())
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&ver=meta")
    lv |> form("#meta_form", meta: %{plantilla: "restaurante"}) |> render_change()

    html = lv |> form("#meta_form", meta: %{plantilla: "restaurante"}) |> render_submit()
    assert html =~ "Elige en el plano dónde está el restaurante."
    refute_received {:meta, _}

    lv |> element("button", "Elegir en el plano") |> render_click()
    assert_push_event(lv, "modo_isocrona", %{activo: true})
    render_hook(lv, "click_mapa", %{"lat" => 20.67, "lon" => -103.35})
    assert has_element?(lv, ".meta-punto", "20.67")
  end

  test "un enlace con la meta la reconstruye con sus criterios apagados", %{conn: conn} do
    stub_meta(self())

    {:ok, lv, _html} =
      live(
        conn,
        "/mapa?zona=mun:14039&meta=transporte&meta_val=densos:,frecuente:10,sin_auto:&meta_fuera=sin_auto&ver=meta"
      )

    assert_receive {:meta, %{"criterios" => [_, _, _]}}
    assert_push_event(lv, "capa_meta", %{activos: ~w(densos frecuente)})
    assert has_element?(lv, ".meta-prender[phx-value-id=sin_auto][aria-pressed=false]")
  end

  test "un cruce se abre del enlace, dice de quién es cada criterio y no se edita", %{conn: conn} do
    stub_meta(self())
    cruce = "1~gente~pobtot~min~4000;2~servicio~centro_salud~pie~max~15"
    {:ok, lv, _html} = live(conn, "/mapa?zona=mun:14039&meta=cruce&cruce=#{cruce}&ver=meta")

    assert_receive {:meta, %{"criterios" => [gente, servicio]}}
    assert %{"id" => "c_a", "tipo" => "gente", "indicador" => "pobtot", "valor" => 4000} = gente
    assert %{"id" => "c_b", "servicio" => "centro_salud", "op" => "<="} = servicio
    assert has_element?(lv, ".meta-origen", "De el primer mapa")
    refute has_element?(lv, "#meta_form")

    # No es una meta de la lista: por el formulario no se puede pedir.
    render_hook(lv, "meta_calcular", %{"meta" => %{"plantilla" => "cruce"}})
    refute_receive {:meta, _}

    lv |> element(".meta-quitar") |> render_click()
    assert has_element?(lv, "#meta_form")
  end

  test "el giro se elige del menú de rubros, en el área por negocio y en la meta", %{conn: conn} do
    stub_meta(self())
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&ver=voronoi")

    assert has_element?(lv, "#cinta-voronoi button[popovertarget=menu-rubros-mapa]")
    lv |> element("#menu-rubros-mapa button[phx-value-que='rubro:farmacia']") |> render_click()
    assert has_element?(lv, "#voronoi_capa_form input[value=Farmacia]")

    lv |> element("#anadir-meta") |> render_click()
    lv |> form("#meta_form", meta: %{plantilla: "sucursal"}) |> render_change()
    lv |> element("#menu-rubros-mapa button[phx-value-que='sector:salud']") |> render_click()
    assert has_element?(lv, "#meta_form input[name='meta[giro]'][value=Salud]")
  end
end
