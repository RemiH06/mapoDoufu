defmodule MapoWeb.InvitacionController do
  @moduledoc """
  Paso de la invitación a entrar o crear la cuenta (sesión 32). Guarda la
  invitación como el lugar al que se vuelve al entrar (`:user_return_to`, el que
  usa `MapoWeb.UserAuth.log_in_user/3`) y deja el correo invitado en el flash
  para que el formulario salga lleno. El correo no va en la URL: quedaría en el
  historial y en los registros.

  El regreso sirve también con el enlace del correo si se abre en el mismo
  navegador, porque la sesión es la misma.
  """
  use MapoWeb, :controller

  alias Mapo.Teams

  def entrar(conn, %{"token" => token} = params) do
    case Teams.get_invitacion_por_token(token) do
      %{estado: estado, email: email} when estado != :aceptada ->
        destino = if params["a"] == "crear", do: ~p"/users/register", else: ~p"/users/log-in"

        conn
        |> put_session(:user_return_to, ~p"/invitaciones/#{token}")
        |> put_flash(:email, email)
        |> redirect(to: destino)

      _ ->
        redirect(conn, to: ~p"/invitaciones/#{token}")
    end
  end
end
