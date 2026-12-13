defmodule MapoWeb.MapasLive.IndexTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures
  import MapoWeb.MapaHelpers

  alias Mapo.Mapas

  setup :register_and_log_in_user

  defp guardar(scope, cambios \\ %{}) do
    {:ok, mapa} =
      Mapas.crear(
        scope,
        Map.merge(
          %{"nombre" => "Mi mapa", "vista" => "mapa", "params" => %{"zona" => "ent:14"}},
          cambios
        )
      )

    mapa
  end

  test "sin ninguno dice dónde se guardan", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/mapas")
    assert html =~ "Todavía no guardas ninguno"
  end

  test "renombrar, duplicar y borrar", %{conn: conn, scope: scope} do
    mapa = guardar(scope)
    {:ok, view, _} = live(conn, ~p"/mapas")
    assert has_element?(view, ~s(#mapa-#{mapa.id} a[href="/mapa?zona=ent:14&mapa=#{mapa.id}"]))

    view |> form("#editar-#{mapa.id}", nombre: "Otro") |> render_submit()
    assert has_element?(view, "#mapa-#{mapa.id}", "Otro")

    view |> element("#mapa-#{mapa.id} [phx-click=duplicar]") |> render_click()
    assert render(view) =~ "Otro (copia)"
    assert render(view) =~ "salió de Otro"

    view |> element("#mapa-#{mapa.id} [phx-click=borrar]") |> render_click()
    refute has_element?(view, "#mapa-#{mapa.id}")
    assert [%{nombre: "Otro (copia)"}] = Mapas.listar(scope)
  end

  test "los del equipo van aparte y solo se copian", %{conn: conn, scope: scope} do
    otra = user_scope_fixture()
    team = team_fixture(otra)
    membership_fixture(%{team_id: team.id, user_id: scope.user.id})
    mapa = guardar(otra, %{"team_id" => team.id})

    {:ok, view, _} = live(conn, ~p"/mapas")
    assert has_element?(view, "#mapas-equipo #mapa-#{mapa.id}")
    render_hook(view, "borrar", %{"id" => to_string(mapa.id)})
    assert Mapas.obtener(otra, mapa.id)
  end

  describe "guardar desde /mapa" do
    setup do
      stub_estados_y_municipio(fn conn ->
        Req.Test.json(conn, %{"cargada" => "2026-12-01", "type" => "x", "features" => []})
      end)

      :ok
    end

    test "guarda lo puesto, el enlace lo lleva y se reescribe", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/mapa?zona=ent:14")
      view |> form("#guardar_mapa_form", mapa: %{nombre: "Jalisco"}) |> render_submit()

      assert [mapa] = Mapas.listar(scope)
      assert mapa.params == %{"zona" => "ent:14"}
      assert assert_patch(view) =~ "mapa=#{mapa.id}"
      assert has_element?(view, "#guardar-abierto", "guardado el")
    end

    test "abrir uno que no es suyo avisa y no lo abre", %{conn: conn} do
      ajeno = guardar(user_scope_fixture())
      {:ok, view, _} = live(conn, ~p"/mapa?zona=ent:14&mapa=#{ajeno.id}")
      assert render(view) =~ "ya no existe o no es de tus equipos"
      refute has_element?(view, "#guardar-abierto")
    end

    test "con una fuente recargada, avisa al abrir", %{conn: conn, scope: scope} do
      mapa =
        guardar(scope, %{
          "params" => %{"zona" => "ent:14", "municipios" => "1"},
          "versiones" => %{"municipios" => "2026-01-01"}
        })

      {:ok, view, _} = live(conn, MapoWeb.GuardarMapa.ruta(mapa))
      assert render_async(view) =~ "Marco Geoestadístico (2026-01-01 → 2026-12-01)"
    end

    test "sin cuenta no se guarda", %{} do
      {:ok, view, _} = live(build_conn(), ~p"/mapa?zona=ent:14&mapa=1")
      refute has_element?(view, "#guardar-mapa")
    end
  end
end
