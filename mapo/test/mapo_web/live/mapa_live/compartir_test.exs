defmodule MapoWeb.MapaLive.CompartirTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers
  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures
  import Mapo.SesionesFixtures

  alias Mapo.Accounts.Scope
  alias Mapo.Sesiones
  alias Mapo.Teams

  setup :register_and_log_in_user

  setup %{scope: scope} do
    team = team_fixture(scope, %{name: "Planeación"})
    sesion = sesion_fixture(scope, team, %{"nombre" => "Recorrido"})
    otra = user_fixture(%{email: "otra@example.com"})
    {:ok, _} = Teams.create_membership(%{team_id: team.id, user_id: otra.id, role: :member})
    stub_estados_y_municipio(fn _ -> raise "no debería llamarse" end)
    %{sesion: sesion, otra: otra}
  end

  test "compartir la vista le ofrece a la otra persona abrirla, sin cambiarle nada", %{
    conn: conn,
    sesion: sesion,
    otra: otra
  } do
    {:ok, yo, _html} = live(conn, ~p"/mapa?sesion=#{sesion.id}")
    {:ok, ella, _html} = live(log_in_user(build_conn(), otra), ~p"/mapa?sesion=#{sesion.id}")
    {:ok, en_sesion, _html} = live(log_in_user(build_conn(), otra), ~p"/sesiones/#{sesion.id}")

    html = yo |> element("#compartir-vista") |> render_click()
    assert html =~ "Tu vista le llegó"
    refute has_element?(yo, "#vista-ofrecida"), "la propia no se ofrece"

    for lv <- [ella, en_sesion] do
      assert has_element?(lv, "#vista-ofrecida", "compartió su vista del mapa")

      # La ruta es la de quien comparte (MapaLive.Url, probada aparte) más la sesión.
      assert has_element?(
               lv,
               "#vista-ofrecida a[href^='/mapa'][href$='sesion=#{sesion.id}']",
               "Verla"
             )
    end

    ella |> element("#vista-ofrecida button", "Ahora no") |> render_click()
    refute has_element?(ella, "#vista-ofrecida")
  end

  test "solo un miembro del equipo comparte, y solo rutas de /mapa", %{sesion: sesion} do
    ajeno = Scope.for_user(user_fixture())
    assert {:error, :sin_permiso} = Sesiones.compartir_vista(ajeno, sesion, "/mapa")

    assert_raise FunctionClauseError, fn ->
      Sesiones.compartir_vista(ajeno, sesion, "https://otro.sitio")
    end
  end
end
