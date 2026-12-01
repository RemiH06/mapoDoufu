defmodule MapoWeb.FotoController do
  @moduledoc """
  La foto de perfil de una cuenta (sesión 29, `Mapo.Accounts.Foto`). Solo para
  quien comparte equipo con ella; a los demás, 404 (sin decir si hay foto).
  """

  use MapoWeb, :controller

  alias Mapo.Accounts.Foto

  def show(conn, %{"id" => id}) do
    quien = conn.assigns.current_scope.user.id

    with de when is_integer(de) <- Mapo.Id.entero(id),
         true <- Foto.visible?(quien, de),
         %Foto{imagen: imagen} <- Foto.obtener(de) do
      conn
      |> put_resp_content_type("image/jpeg", nil)
      |> put_resp_header("x-content-type-options", "nosniff")
      # La URL lleva la versión (`?v=`): mientras no cambie, sirve la misma.
      |> put_resp_header("cache-control", "private, max-age=604800")
      |> send_resp(200, imagen)
    else
      _ -> send_resp(conn, 404, "")
    end
  end
end
