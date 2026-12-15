defmodule MapoWeb.MapasLive.SeguirTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures
  import MapoWeb.MapaHelpers

  alias Mapo.Mapas
  alias MapoWeb.GuardarMapa
  alias MapoWeb.Mapas.Seguir

  setup :register_and_log_in_user

  setup %{scope: scope} do
    stub_estados_y_municipio(fn conn ->
      Req.Test.json(conn, %{"cargada" => "2026-12-01", "type" => "x", "features" => []})
    end)

    {:ok, original} =
      Mapas.crear(scope, %{
        "nombre" => "Base",
        "vista" => "mapa",
        "params" => %{"zona" => "ent:14"}
      })

    %{original: original}
  end

  test "se liga desde la lista", %{conn: conn, scope: scope, original: original} do
    {:ok, view, _} = live(conn, ~p"/mapas")
    ruta = ~p"/mapas/#{original.id}/seguir"
    assert has_element?(view, ~s(#mapa-#{original.id} a[href="#{ruta}"]))

    {:ok, view, _} = live(conn, ruta)
    html = view |> form("#seguir", nombre: "", partes: [""]) |> render_submit()
    assert html =~ "Sigue al menos una parte"

    view |> form("#seguir", nombre: "Mío", partes: ["", "zona"]) |> render_submit()
    {a_donde, _} = assert_redirect(view)
    x = Enum.find(Mapas.listar(scope), &(&1.nombre == "Mío"))
    assert a_donde == GuardarMapa.ruta(x)
    assert x.sigue_id == original.id
  end

  test "uno ajeno no se puede seguir", %{conn: conn} do
    {:ok, ajeno} =
      Mapas.crear(user_scope_fixture(), %{
        "nombre" => "Ajeno",
        "vista" => "mapa",
        "params" => %{"zona" => "ent:14"}
      })

    assert {:error, {:live_redirect, %{to: "/mapas"}}} = live(conn, ~p"/mapas/#{ajeno.id}/seguir")
  end

  test "avisa al abrirlo y trae los cambios", %{conn: conn, scope: scope, original: original} do
    {:ok, x} = Seguir.crear(scope, original.id, "Mío", [])
    {:ok, view, _} = live(conn, GuardarMapa.ruta(x))
    assert has_element?(view, "#ligado", "No hay nada nuevo")
    refute has_element?(view, "#ligado-cambios")

    nuevos = %{"zona" => "ent:14", "municipios" => "1"}
    {:ok, _} = Mapas.actualizar(scope, original, %{"params" => nuevos})

    {:ok, lista, _} = live(conn, ~p"/mapas")
    assert has_element?(lista, "#mapa-#{x.id}", "Cambió el original")

    {:ok, view, _} = live(conn, GuardarMapa.ruta(x))
    assert render(view) =~ "Cambió «Base»"
    view |> element("#ligado-cambios button") |> render_click()
    {a_donde, _} = assert_redirect(view)
    assert a_donde =~ "municipios=1"
    assert Mapas.obtener(scope, x.id).params == nuevos
  end

  test "dejar de seguirlo, y el original que ya no está", %{
    conn: conn,
    scope: scope,
    original: original
  } do
    {:ok, x} = Seguir.crear(scope, original.id, "Mío", [])
    {:ok, _} = Mapas.borrar(scope, original)

    {:ok, view, _} = live(conn, GuardarMapa.ruta(x))
    assert has_element?(view, "#ligado", "ya no se puede ver")
    view |> element("#ligado [phx-click=dejar_de_seguir]") |> render_click()
    refute has_element?(view, "#ligado")
    assert Mapas.obtener(scope, x.id).sigue == nil
  end
end
