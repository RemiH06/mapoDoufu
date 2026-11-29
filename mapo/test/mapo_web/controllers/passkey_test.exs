defmodule MapoWeb.PasskeyTest do
  use MapoWeb.ConnCase, async: true

  import Mapo.AccountsFixtures

  alias Mapo.Accounts.{Passkeys, Scope, Seguridad}
  alias Mapo.AutenticadorFalso, as: Falso

  defp con_passkey(user) do
    {reto, user, opciones} = Passkeys.reto_registro(Scope.for_user(user))
    {a, params} = Falso.crear(Falso.nuevo(), opciones)
    {:ok, _} = Passkeys.registrar(user, reto, params, "Mi laptop")
    a
  end

  defp con_totp(user) do
    secreto = Seguridad.nuevo_secreto()
    hace = System.os_time(:second) - 60

    {:ok, user, _} =
      Seguridad.activar_totp(
        Scope.for_user(user),
        secreto,
        NimbleTOTP.verification_code(secreto, time: hace),
        hace
      )

    user
  end

  defp reto(conn, para \\ nil) do
    conn = get(conn, ~p"/users/passkey/reto", if(para, do: %{"para" => para}, else: %{}))
    {conn, json_response(conn, 200)}
  end

  defp eventos(user), do: Seguridad.list_eventos(Scope.for_user(user))

  test "entra con passkey y no pide el segundo paso aunque haya app", %{conn: conn} do
    user = user_fixture() |> con_totp()
    a = con_passkey(user)

    {conn, publicas} = reto(conn)
    assert publicas["rpId"] == "localhost"
    assert publicas["allowCredentials"] == []

    conn =
      conn
      |> recycle()
      |> post(~p"/users/passkey", %{"passkey" => Falso.firmar(a, publicas["challenge"])})

    assert redirected_to(conn) == ~p"/"
    assert get_session(conn, :user_token)
    refute get_session(conn, :reto_passkey)

    assert [%{tipo: "entrada", detalle: %{"con" => "passkey", "passkey" => "Mi laptop"}}] =
             eventos(user)
  end

  test "la misma firma no sirve dos veces", %{conn: conn} do
    a = con_passkey(user_fixture())
    {conn, publicas} = reto(conn)
    firma = Falso.firmar(a, publicas["challenge"])

    conn = conn |> recycle() |> post(~p"/users/passkey", %{"passkey" => firma})
    assert get_session(conn, :user_token)

    otra = build_conn() |> post(~p"/users/passkey", %{"passkey" => firma})
    assert redirected_to(otra) == ~p"/users/log-in"
    refute get_session(otra, :user_token)
  end

  test "una passkey que no está en Mapo lo explica", %{conn: conn} do
    {conn, publicas} = reto(conn)

    conn =
      conn
      |> recycle()
      |> post(~p"/users/passkey", %{
        "passkey" => Falso.firmar(Falso.nuevo(), publicas["challenge"])
      })

    assert redirected_to(conn) == ~p"/users/log-in"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "no es de ninguna cuenta"
  end

  test "regresa al apartado de la configuración del que venía", %{conn: conn} do
    a = con_passkey(user_fixture())
    {conn, publicas} = reto(conn)
    firma = Map.put(Falso.firmar(a, publicas["challenge"]), "volver", "seguridad")

    conn = conn |> recycle() |> post(~p"/users/passkey", %{"passkey" => firma})
    assert redirected_to(conn) == ~p"/configuracion/seguridad"
  end

  describe "en el segundo paso" do
    setup do
      user = user_fixture() |> set_password() |> con_totp()
      %{user: user, a: con_passkey(user)}
    end

    defp contrasena(conn, user) do
      post(conn, ~p"/users/log-in", %{
        "user" => %{"email" => user.email, "password" => valid_user_password()}
      })
    end

    test "la ofrece y entra con ella", %{conn: conn, user: user, a: a} do
      conn = contrasena(conn, user)
      assert redirected_to(conn) == ~p"/users/segundo-paso"

      conn = conn |> recycle() |> get(~p"/users/segundo-paso")
      assert html_response(conn, 200) =~ "Usar una passkey"

      {conn, publicas} = conn |> recycle() |> reto("segundo")
      assert [%{"type" => "public-key"}] = publicas["allowCredentials"]

      conn =
        conn
        |> recycle()
        |> post(~p"/users/passkey", %{"passkey" => Falso.firmar(a, publicas["challenge"])})

      assert get_session(conn, :user_token)
      refute get_session(conn, :segundo_paso)

      assert %{"con" => "contrasena", "segundo" => "passkey"} =
               Enum.find(eventos(user), &(&1.tipo == "entrada")).detalle
    end

    test "no acepta la passkey de otra cuenta", %{conn: conn, user: user} do
      ajena = con_passkey(user_fixture())

      conn = contrasena(conn, user)
      {conn, publicas} = conn |> recycle() |> reto("segundo")

      conn =
        conn
        |> recycle()
        |> post(~p"/users/passkey", %{"passkey" => Falso.firmar(ajena, publicas["challenge"])})

      assert redirected_to(conn) == ~p"/users/segundo-paso"
      refute get_session(conn, :user_token)
    end

    test "sin passkeys no la ofrece", %{conn: conn} do
      otra = user_fixture() |> set_password() |> con_totp()
      conn = conn |> contrasena(otra) |> recycle() |> get(~p"/users/segundo-paso")
      refute html_response(conn, 200) =~ "Usar una passkey"
    end
  end
end
