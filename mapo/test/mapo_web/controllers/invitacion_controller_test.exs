defmodule MapoWeb.InvitacionControllerTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures

  alias Mapo.Teams

  setup do
    owner = user_scope_fixture()
    team = team_fixture(owner)
    %{owner: owner, team: team}
  end

  test "entrar vuelve a la invitación, con el correo puesto", %{
    conn: conn,
    owner: owner,
    team: team
  } do
    invitado = set_password(user_fixture(%{email: "invitado@example.com"}))
    invitacion = invitacion_fixture(owner, team, %{email: invitado.email})
    vuelta = ~p"/invitaciones/#{invitacion.token_claro}"

    {:ok, _lv, html} = live(conn, vuelta)
    assert html =~ ~s(href="#{vuelta}/entrar")

    conn = get(conn, ~p"/invitaciones/#{invitacion.token_claro}/entrar")
    assert redirected_to(conn) == ~p"/users/log-in"
    assert get_session(conn, :user_return_to) == vuelta

    # El formulario de entrar sale con el correo de la invitación.
    {:ok, _lv, html} = live(recycle(conn), ~p"/users/log-in")
    assert html =~ ~s(value="invitado@example.com")

    conn =
      post(recycle(conn), ~p"/users/log-in", %{
        "user" => %{"email" => invitado.email, "password" => valid_user_password()}
      })

    assert redirected_to(conn) == vuelta
  end

  test "crear cuenta lleva al alta con el correo puesto", %{conn: conn, owner: owner, team: team} do
    invitacion = invitacion_fixture(owner, team, %{email: "nueva@example.com"})

    conn = get(conn, ~p"/invitaciones/#{invitacion.token_claro}/entrar?a=crear")
    assert redirected_to(conn) == ~p"/users/register"
    assert get_session(conn, :user_return_to) == ~p"/invitaciones/#{invitacion.token_claro}"

    {:ok, _lv, html} = live(recycle(conn), ~p"/users/register")
    assert html =~ ~s(value="nueva@example.com")
  end

  test "una invitación que no existe o ya se aceptó no guarda nada", %{
    conn: conn,
    owner: owner,
    team: team
  } do
    conn = get(conn, ~p"/invitaciones/no-existe/entrar")
    assert redirected_to(conn) == ~p"/invitaciones/no-existe"
    refute get_session(conn, :user_return_to)

    invitado = user_fixture(%{email: "ya@example.com"})
    invitacion = invitacion_fixture(owner, team, %{email: invitado.email})
    {:ok, _} = Teams.aceptar_invitacion(Mapo.Accounts.Scope.for_user(invitado), invitacion)

    conn = get(build_conn(), ~p"/invitaciones/#{invitacion.token_claro}/entrar")
    refute get_session(conn, :user_return_to)
  end
end
