defmodule MapoWeb.BuscadorLive.CandidatasTest do
  # La tabla de zonas candidatas ligada al plano y lo que guarda el enlace
  # (docs/producto/tablas.md). Los criterios y la isócrona, en index_test.exs.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  setup :register_and_log_in_user

  @enlace "/buscador?zona=mun:14120&que=donde_poner&rubro=floreria"

  @catalogo %{
    "intenciones" => [
      %{"intencion" => "donde_poner", "nombre" => "Dónde poner", "huecos" => ["rubro"]}
    ],
    "sectores" => [
      %{
        "sector" => "comercio",
        "nombre" => "Comercio",
        "buscar" => "comercio",
        "rubros" => [%{"rubro" => "floreria", "nombre" => "Florería", "buscar" => "floreria"}]
      }
    ],
    "edades" => [],
    "indicadores_zonas" => [
      %{"indicador" => "pobtot", "nombre" => "Población total"},
      %{"indicador" => "p_60ymas", "nombre" => "Población de 60 años o más"}
    ]
  }

  defp clave(n), do: "141200001" <> String.pad_leading("#{n}", 4, "0")

  # 25 candidatas: se listan 20.
  defp zonas do
    filas =
      for n <- 1..25 do
        %{
          "cvegeo" => clave(n),
          "ageb" => String.pad_leading("#{n}", 4, "0"),
          "municipio" => "Zapopan",
          "lat" => 20.7,
          "lon" => -103.4,
          "valor" => 9000 - n,
          "minutos" => 7.2
        }
      end

    %{
      "indicador" => "pobtot",
      "etiqueta" => "Población total",
      "metodo" => "carretera_real",
      "criterios" => %{"minimo" => 2598, "minutos" => 2, "orden" => "indicador"},
      "total" => 540,
      "total_candidatas" => 25,
      "descartes" => %{"sin_dato" => 11, "por_indicador" => 264, "por_minutos" => 273},
      "filas" => filas,
      "avisos" => []
    }
  end

  defp resultado do
    %{
      "intencion" => "donde_poner",
      "capas" => %{},
      "cifras" => %{
        "que" => "Florería",
        "municipios" => [],
        "total_negocios" => 305
      },
      "avisos" => []
    }
  end

  defp abrir(conn, ruta \\ @enlace) do
    prueba = self()

    Req.Test.stub(Mapo.MapoCore, fn conn ->
      responder_zona(conn) || responder(conn, prueba)
    end)

    {:ok, view, _} = live(conn, ruta)
    render_async(view)
    render_async(view)
    view
  end

  defp responder(conn, prueba) do
    case conn.request_path do
      "/geo/" <> _ ->
        Req.Test.json(conn, %{"features" => []})

      "/buscador/catalogo" ->
        Req.Test.json(conn, @catalogo)

      "/buscador/resolver" ->
        Req.Test.json(conn, resultado())

      "/buscador/zonas" ->
        {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
        send(prueba, {:zonas, Jason.decode!(cuerpo)})
        Req.Test.json(conn, zonas())

      _ ->
        conn |> Plug.Conn.put_status(502) |> Req.Test.json(%{})
    end
  end

  defp elegir(view, n), do: view |> element("#elegir-#{clave(n)}") |> render_click()

  defp evento(view, nombre),
    do: view |> element(~s(.zonas [phx-click*="#{nombre}"])) |> render_click()

  test "elegir un renglón lo manda al plano, que va a su zona", %{conn: conn} do
    view = abrir(conn)
    elegir(view, 2)
    clave = clave(2)

    assert_push_event(view, "zonas_estado", %{elegidas: [^clave], enfocar: ^clave})
    assert has_element?(view, "#zona-#{clave}.elegida")
  end

  test "tocar en el plano una zona que no se lista trae su renglón", %{conn: conn} do
    view = abrir(conn)
    clave = clave(24)
    refute has_element?(view, "#zona-#{clave}")

    render_hook(view, "tabla_elegir", %{"clave" => clave, "plano" => true})

    assert has_element?(view, "#zona-#{clave}.elegida")
    id = "zona-#{clave}"
    assert_push_event(view, "a_la_vista", %{id: ^id})
    assert_push_event(view, "zonas_estado", %{enfocar: nil})
  end

  test "una clave que no es candidata no hace nada", %{conn: conn} do
    view = abrir(conn)
    render_hook(view, "tabla_elegir", %{"clave" => "nada", "plano" => true})
    refute has_element?(view, ".elegida")
  end

  test "ocultar varias: salen de la tabla, suben las siguientes y quedan en Oculto", %{
    conn: conn
  } do
    view = abrir(conn)
    elegir(view, 1)
    elegir(view, 2)
    html = evento(view, "tabla_ocultar")

    refute has_element?(view, "#zona-#{clave(1)}")
    assert has_element?(view, "#zona-#{clave(22)}")
    assert html =~ "cumplen los dos criterios, 2 ocultas"
    assert html =~ "Oculto (2)"
    ocultas = [clave(1), clave(2)]
    assert_push_event(view, "zonas_estado", %{ocultas: ^ocultas, tenues: false, elegidas: []})

    evento(view, "tabla_desplegar")
    assert_push_event(view, "zonas_estado", %{tenues: true})

    view
    |> element(~s(#zonas-ocultas [phx-value-clave="#{clave(1)}"]))
    |> render_click()

    assert has_element?(view, "#zona-#{clave(1)}")
    assert render(view) =~ "1 oculta."
  end

  test "lo oculto y los criterios van en el enlace y al abrirlo regresan", %{conn: conn} do
    view = abrir(conn)
    elegir(view, 3)
    evento(view, "tabla_ocultar")
    assert assert_patch(view) =~ "que=donde_poner"

    view
    |> form("#criterios_form", criterios: %{minimo: "4000", minutos: "5", sentido: "cerca"})
    |> render_change()

    ruta = ultima_ruta(view)
    assert ruta =~ "minimo=4000"
    assert ruta =~ "cerca=5"
    assert ruta =~ "ocultas=#{clave(3)}"

    # "Seguir en el mapa" lleva lo mismo al acetato de /mapa.
    assert [href] =
             view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#al-mapa")
             |> LazyHTML.attribute("href")

    assert href =~ "/mapa?zona=mun:14120&censo=pobtot&candidatas=rubro:floreria"
    assert href =~ "c_minimo=4000&c_cerca=5&c_ocultas=#{clave(3)}&ver=zonas"
    vaciar()

    otra = abrir(conn, ruta)
    assert_received {:zonas, %{"minimo" => 4000, "minutos" => 5, "sentido" => "cerca"}}
    refute has_element?(otra, "#zona-#{clave(3)}")
    assert render(otra) =~ "Oculto (1)"
  end

  test "el enlace solo acepta lo que reconoce", %{conn: conn} do
    view = abrir(conn, @enlace <> "&indicador=raro&minimo=-3&lejos=x&ocultas=<b>,#{clave(1)}")

    assert_received {:zonas, %{"indicador" => "pobtot", "minimo" => nil, "minutos" => nil}}
    assert render(view) =~ "Oculto (1)"
  end

  test "si lo oculto no cabe en el enlace, se dice", %{conn: conn} do
    view = abrir(conn)
    evento(view, "tabla_todas")
    evento(view, "tabla_ocultar")
    refute render(view) =~ "el enlace no lleva"
    for n <- 21..25, do: elegir(view, n)
    evento(view, "tabla_ocultar")
    assert render(view) =~ "Oculto (25)"
    refute render(view) =~ "el enlace no lleva"
    assert MapoWeb.BuscadorLive.Candidatas.en_enlace?(1..30)
    refute MapoWeb.BuscadorLive.Candidatas.en_enlace?(1..31)
  end

  test "guardar en mapa lleva criterios y todo lo oculto, y al abrirlo regresa", %{
    conn: conn,
    scope: scope
  } do
    ocultas = Enum.map_join(1..40, ",", &clave/1)

    {:ok, mapa} =
      Mapo.Mapas.crear(scope, %{
        "nombre" => "Florerías",
        "vista" => "buscador",
        "params" => %{
          "zona" => "mun:14120",
          "que" => "donde_poner",
          "rubro" => "floreria",
          "minimo" => "4000",
          "ocultas" => ocultas
        }
      })

    ruta = MapoWeb.GuardarMapa.ruta(mapa)
    assert ruta =~ "ocultas=mapa"

    view = abrir(conn, ruta)
    assert_received {:zonas, %{"minimo" => 4000}}
    assert render(view) =~ "Oculto (40)"
    assert has_element?(view, "#guardar-abierto", "guardado el")

    view |> element(~s(.ocultas [phx-click="tabla_desplegar"])) |> render_click()
    view |> element(~s(#zonas-ocultas [phx-value-clave="#{clave(1)}"])) |> render_click()
    assert has_element?(view, "#guardar-abierto", "con cambios sin guardar")
    assert render(view) =~ "guárdalo en un mapa"

    view |> element("#guardar-abierto button") |> render_click()
    guardado = Mapo.Mapas.obtener(scope, mapa.id)
    refute guardado.params["ocultas"] =~ clave(1)
    assert guardado.params["minimo"] == "4000"
    assert has_element?(view, "#guardar-abierto", "guardado el")
  end

  defp ultima_ruta(view, ruta \\ nil) do
    receive do
      {_ref, {:patch, _topic, %{to: to}}} -> ultima_ruta(view, to)
    after
      0 -> ruta
    end
  end

  defp vaciar do
    receive do
      {:zonas, _} -> vaciar()
    after
      0 -> :ok
    end
  end
end
