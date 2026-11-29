defmodule MapoWeb.ExportarController do
  @moduledoc "Descarga de los datos de la cuenta en JSON (sesión 29j, Mapo.Accounts.Exportar)."

  use MapoWeb, :controller

  alias Mapo.Accounts.Exportar

  def show(conn, _params) do
    scope = conn.assigns.current_scope
    hoy = MapoWeb.Cita.hoy() |> Date.to_iso8601()

    send_download(conn, {:binary, Jason.encode_to_iodata!(Exportar.datos(scope), pretty: true)},
      filename: "mapo-mi-cuenta-#{hoy}.json",
      content_type: "application/json"
    )
  end
end
