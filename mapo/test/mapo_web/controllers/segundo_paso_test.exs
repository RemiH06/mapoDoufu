defmodule MapoWeb.SegundoPasoTest do
  use MapoWeb.ConnCase, async: true

  import Mapo.AccountsFixtures

  alias Mapo.Accounts
  alias Mapo.Accounts.{Scope, Seguridad}

  defp con_totp do
    user = user_fixture() |> set_password()
    secreto = Seguridad.nuevo_secreto()
    # Se activa con el código de hace un minuto: el de ahora queda libre para entrar.
    hace = System.os_time(:second) - 60

    {:ok, user, codigos} =
      Seguridad.activar_totp(
        Scope.for_user(user),
        secreto,
        NimbleTOTP.verification_code(secreto, time: hace),
        hace
      )

    %{user: user, secreto: secreto, codigos: codigos}
  end

  defp con_contrasena(conn, user, extra \\ %{}) do
    post(conn, ~p"/users/log-in", %{
      "user" => Map.merge(%{"email" => user.email, "password" => valid_user_password()}, extra)
    })
  end

  defp eventos(user), do: Seguridad.list_eventos(Scope.for_user(user)) |> Enum.map(& &1.tipo)

  test "sin segundo factor entra directo y guarda de dónde", %{conn: conn} do
    user = user_fixture() |> set_password()
    conn = conn |> put_req_header("user-agent", "Firefox/133.0 (Windows)") |> con_contrasena(user)

    assert get_session(conn, :user_token)

    assert [%{agente: "Firefox/133.0 (Windows)", ip: "127.0.0.1"}] =
             Seguridad.list_sesiones(Scope.for_user(user))

    assert "entrada" in eventos(user)
  end

  test "con contraseña equivocada queda en el registro de esa cuenta", %{conn: conn} do
    user = user_fixture() |> set_password()

    post(conn, ~p"/users/log-in", %{
      "user" => %{"email" => user.email, "password" => "otra cosa más"}
    })

    assert eventos(user) == ["entrada_fallida"]
  end

  test "con segundo factor pide el código antes de abrir la sesión", %{conn: conn} do
    %{user: user, secreto: secreto} = con_totp()

    conn = con_contrasena(conn, user, %{"remember_me" => "true", "volver" => "seguridad"})
    assert redirected_to(conn) == ~p"/users/segundo-paso"
    refute get_session(conn, :user_token)

    conn = get(recycle(conn), ~p"/users/segundo-paso")
    assert html_response(conn, 200) =~ "Segundo paso"

    conn =
      post(recycle(conn), ~p"/users/segundo-paso", %{
        "segundo" => %{"codigo" => NimbleTOTP.verification_code(secreto)}
      })

    assert redirected_to(conn) == ~p"/configuracion/seguridad"
    assert get_session(conn, :user_token)
    assert conn.resp_cookies["_mapo_web_user_remember_me"]

    assert [%{tipo: "entrada", detalle: %{"segundo" => "totp", "con" => "contrasena"}} | _] =
             Seguridad.list_eventos(Scope.for_user(user))
  end

  test "un código equivocado no entra y se anota", %{conn: conn} do
    %{user: user} = con_totp()

    conn = con_contrasena(conn, user)
    conn = post(recycle(conn), ~p"/users/segundo-paso", %{"segundo" => %{"codigo" => "000000"}})

    assert redirected_to(conn) == ~p"/users/segundo-paso"
    refute get_session(conn, :user_token)
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "no sirve"
    assert "segundo_paso_fallido" in eventos(user)
  end

  test "con un código de recuperación entra y dice cuántos quedan", %{conn: conn} do
    %{user: user, codigos: [c | _]} = con_totp()

    conn = con_contrasena(conn, user)
    conn = post(recycle(conn), ~p"/users/segundo-paso", %{"segundo" => %{"codigo" => c}})

    assert get_session(conn, :user_token)
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "te quedan 9"
    assert length(Accounts.get_user!(user.id).codigos_recuperacion) == 9
  end

  test "a los seis intentos se detiene", %{conn: conn} do
    %{user: user, secreto: secreto} = con_totp()
    conn = con_contrasena(conn, user)

    conn =
      Enum.reduce(1..5, conn, fn _, c ->
        post(recycle(c), ~p"/users/segundo-paso", %{"segundo" => %{"codigo" => "111111"}})
      end)

    conn =
      post(recycle(conn), ~p"/users/segundo-paso", %{
        "segundo" => %{"codigo" => NimbleTOTP.verification_code(secreto)}
      })

    refute get_session(conn, :user_token)
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Demasiados intentos"
  end

  test "sin primer paso, o vencido, regresa a entrar", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/users/segundo-paso")) == ~p"/users/log-in"

    %{user: user} = con_totp()
    conn = con_contrasena(conn, user)
    paso = get_session(conn, :segundo_paso)

    conn =
      conn
      |> recycle()
      |> init_test_session(%{segundo_paso: %{paso | "en" => paso["en"] - 301}})
      |> get(~p"/users/segundo-paso")

    assert redirected_to(conn) == ~p"/users/log-in"
  end
end
