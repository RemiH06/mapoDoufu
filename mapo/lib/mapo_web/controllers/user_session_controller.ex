defmodule MapoWeb.UserSessionController do
  use MapoWeb, :controller

  alias Mapo.Accounts
  alias Mapo.Limite
  alias MapoWeb.UserAuth

  # Por correo, exista o no la cuenta, para no revelar cuáles existen.
  @max_contrasena 10
  @ventana_contrasena 15 * 60

  def create(conn, %{"_action" => "confirmed"} = params) do
    create(conn, params, "Cuenta confirmada con éxito.")
  end

  def create(conn, params) do
    create(conn, params, "De vuelta en la mesa.")
  end

  # magic link login
  defp create(conn, %{"user" => %{"token" => token} = user_params}, info) do
    case Accounts.login_user_by_magic_link(token) do
      {:ok, {user, tokens_to_disconnect}} ->
        UserAuth.disconnect_sessions(tokens_to_disconnect)

        conn
        |> put_flash(:info, info)
        |> UserAuth.log_in_user(user, user_params)

      _ ->
        conn
        |> put_flash(:error, "El enlace no es válido o ya expiró.")
        |> redirect(to: ~p"/users/log-in")
    end
  end

  # email + password login
  defp create(conn, %{"user" => user_params}, info) do
    %{"email" => email, "password" => password} = user_params

    clave = {:contrasena, email |> String.trim() |> String.downcase()}

    cond do
      not Limite.permitir?(clave, @max_contrasena, @ventana_contrasena) ->
        conn
        |> put_flash(:error, "Demasiados intentos con ese correo. Espera 15 minutos.")
        |> put_flash(:email, String.slice(email, 0, 160))
        |> redirect(to: ~p"/users/log-in")

      user = Accounts.get_user_by_email_and_password(email, password) ->
        conn
        |> volver_a(user_params)
        |> put_flash(:info, info)
        |> UserAuth.log_in_user(user, user_params)

      true ->
        # In order to prevent user enumeration attacks, don't disclose whether the email is registered.
        conn
        |> put_flash(:error, "Correo o contraseña inválidos")
        |> put_flash(:email, String.slice(email, 0, 160))
        |> redirect(to: ~p"/users/log-in")
    end
  end

  # Quien vuelve a entrar desde la configuración (modo sudo) regresa al apartado
  # del que venía. Solo apartados conocidos: nada de rutas arbitrarias.
  @apartados ~w(cuenta seguridad apariencia formato avisos uso datos ayuda)

  defp volver_a(conn, %{"volver" => apartado}) when apartado in @apartados,
    do: put_session(conn, :user_return_to, "/configuracion/" <> apartado)

  defp volver_a(conn, _params), do: conn

  def update_password(conn, %{"user" => user_params} = params) do
    user = conn.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)
    {:ok, {_user, expired_tokens}} = Accounts.update_user_password(user, user_params)

    # disconnect all existing LiveViews with old sessions
    UserAuth.disconnect_sessions(expired_tokens)

    conn
    |> put_session(:user_return_to, ~p"/configuracion/seguridad")
    |> create(params, "¡Contraseña actualizada con éxito!")
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "Sesión cerrada con éxito.")
    |> UserAuth.log_out_user()
  end
end
