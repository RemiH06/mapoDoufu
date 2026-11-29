defmodule Mapo.Accounts.Evento do
  @moduledoc """
  Una entrada del registro de actividad de una cuenta (sesión 29j): entradas,
  cambios de acceso y del segundo factor, sesiones cerradas. Se borran a los 90
  días (Mapo.Limpieza). `ip` y `agente` son de la petición que lo hizo, cuando la hay.
  """

  use Ecto.Schema

  @tipos ~w(entrada entrada_fallida segundo_paso_fallido salida contrasena correo
            totp_activado totp_desactivado codigos_nuevos codigo_usado sesion_cerrada
            sesiones_cerradas baja_programada baja_cancelada passkey_agregada
            passkey_quitada)

  def tipos, do: @tipos

  schema "eventos_cuenta" do
    field :tipo, :string
    field :detalle, :map, default: %{}
    field :ip, :string
    field :agente, :string
    belongs_to :user, Mapo.Accounts.User

    timestamps(type: :utc_datetime, updated_at: false)
  end
end
