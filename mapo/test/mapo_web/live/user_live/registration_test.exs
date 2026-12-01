defmodule MapoWeb.UserLive.RegistrationTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures

  describe "Registration page" do
    test "renders registration page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/users/register")

      assert html =~ "Solicitud de alta"
      assert html =~ "Entra"
    end

    test "redirects if already logged in", %{conn: conn} do
      result =
        conn
        |> log_in_user(user_fixture())
        |> live(~p"/users/register")
        |> follow_redirect(conn, ~p"/")

      assert {:ok, _conn} = result
    end

    test "renders errors for invalid data", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      result =
        lv
        |> element("#registration_form")
        |> render_change(user: %{"email" => "with spaces"})

      assert result =~ "Solicitud de alta"
      assert result =~ "debe tener un signo @ y sin espacios"
    end
  end

  describe "register user" do
    test "creates account but does not log in", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      email = unique_user_email()
      form = form(lv, "#registration_form", user: valid_user_attributes(email: email))

      {:ok, _lv, html} =
        render_submit(form)
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~
               ~r/Se envió un correo a .*, revísalo para confirmar tu cuenta/
    end

    test "un correo que ya tiene cuenta responde igual y le manda un enlace para entrar",
         %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")
      user = user_fixture(%{email: "test@email.com"})

      {:ok, _lv, html} =
        lv
        |> form("#registration_form", user: %{"email" => String.upcase(user.email)})
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ ~r/Se envió un correo a .*, revísalo para confirmar tu cuenta/
      refute html =~ "ya está en uso"
      assert Mapo.Repo.get_by!(Mapo.Accounts.UserToken, user_id: user.id).context == "login"
    end
  end

  describe "registration navigation" do
    test "redirects to login page when the Log in button is clicked", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      {:ok, _login_live, login_html} =
        lv
        |> element("main a", "Entra")
        |> render_click()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert login_html =~ "Ficha de acceso"
    end
  end
end
