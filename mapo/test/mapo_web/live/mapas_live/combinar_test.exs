defmodule MapoWeb.MapasLive.CombinarTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  alias Mapo.Mapas

  setup :register_and_log_in_user

  @catalogo %{
    "intenciones" => [],
    "edades" => [],
    "sectores" => [
      %{
        "sector" => "comercio",
        "nombre" => "Comercio",
        "rubros" => [%{"rubro" => "floreria", "nombre" => "Florería"}]
      }
    ],
    "indicadores_zonas" => [%{"indicador" => "pobtot", "nombre" => "Población total"}]
  }

  setup do
    stub_estados_y_municipio(fn conn ->
      case conn.request_path do
        "/buscador/catalogo" -> Req.Test.json(conn, @catalogo)
        _ -> Req.Test.json(conn, %{"cargada" => "2026-12-01"})
      end
    end)

    :ok
  end

  defp mapa(scope, nombre, params) do
    {:ok, m} = Mapas.crear(scope, %{"nombre" => nombre, "vista" => "mapa", "params" => params})
    m
  end

  defp abrir(conn, a, b) do
    {:ok, view, _} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{b.id}")
    view
  end

  @candidatas %{"zona" => "mun:14039", "candidatas" => "rubro:floreria", "c_minimo" => "4000"}
  @riesgos %{"zona" => "mun:14039", "riesgos" => "retc", "cerca" => "500", "censo" => "pobtot"}

  test "agregar hace uno nuevo que dice de cuáles salió", %{conn: conn, scope: scope} do
    a = mapa(scope, "Flores", @candidatas)
    b = mapa(scope, "Peligros", @riesgos)
    view = abrir(conn, a, b)

    view |> form("#combinar", %{"nombre" => "Juntos"}) |> render_submit()
    {ruta, _} = assert_redirect(view)

    nuevo = Enum.find(Mapas.listar(scope), &(&1.nombre == "Juntos"))
    assert ruta =~ "mapa=#{nuevo.id}"
    assert nuevo.params == Map.merge(@candidatas, @riesgos)
    assert Enum.map(nuevo.origenes, & &1["nombre"]) == ["Flores", "Peligros"]
    assert Mapas.obtener(scope, a.id).params == @candidatas
  end

  test "con un choque, no se crea hasta decidir", %{conn: conn, scope: scope} do
    a = mapa(scope, "A", @candidatas)
    b = mapa(scope, "B", %{@candidatas | "c_minimo" => "100"})
    view = abrir(conn, a, b)
    assert has_element?(view, "fieldset", "Zonas candidatas: los dos lo traen distinto")

    assert view |> form("#combinar", %{"nombre" => "X"}) |> render_submit() =~ "Falta decidir"
    assert length(Mapas.listar(scope)) == 2

    view |> form("#combinar", %{"elegido" => %{"zonas" => "b"}}) |> render_submit()
    assert_redirect(view)
    assert Enum.any?(Mapas.listar(scope), &(&1.params["c_minimo"] == "100" and &1.origenes != []))
  end

  test "cruzar junta los criterios y dice lo que no entra", %{conn: conn, scope: scope} do
    a = mapa(scope, "A", Map.put(@candidatas, "c_ocultas", "1403900010001"))
    b = mapa(scope, "B", @riesgos)
    view = abrir(conn, a, b)
    html = view |> form("#combinar", %{"modo" => "cruzar"}) |> render_change()

    assert html =~ "Población total: 4,000 o más"
    assert html =~ "No entran, porque solo se pintan: Censo por AGEB"
    assert html =~ "Lo que ocultaste"

    view |> form("#combinar", %{"lado" => %{"2" => "lejos"}}) |> render_submit()
    assert_redirect(view)
    nuevo = Enum.find(Mapas.listar(scope), &(&1.params["meta"] == "cruce"))
    assert nuevo.nombre == "A × B"

    assert nuevo.params["cruce"] ==
             "1~gente~pobtot~min~4000;1~giro~rubro:floreria~~min~;2~riesgo~retc~menos~500"
  end

  test "sin criterios de sí o no, no hay qué cruzar", %{conn: conn, scope: scope} do
    a = mapa(scope, "A", %{"zona" => "ent:14", "municipios" => "1"})
    b = mapa(scope, "B", %{"zona" => "ent:14", "censo" => "pobtot"})
    view = abrir(conn, a, b)
    view |> form("#combinar", %{"modo" => "cruzar"}) |> render_change()
    assert has_element?(view, "#sin-criterios")
    refute has_element?(view, "#combinar button")
  end

  test "un mapa ajeno no se puede combinar", %{conn: conn, scope: scope} do
    a = mapa(scope, "A", @candidatas)
    _b = mapa(scope, "B", @riesgos)
    ajeno = mapa(Mapo.AccountsFixtures.user_scope_fixture(), "Ajeno", @riesgos)
    view = abrir(conn, a, ajeno)
    refute has_element?(view, "#combinar-detalle")
    refute render(view) =~ "Ajeno"
  end
end
