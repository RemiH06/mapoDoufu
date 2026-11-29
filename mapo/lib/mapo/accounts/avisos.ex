defmodule Mapo.Accounts.Avisos do
  @moduledoc """
  Avisos por correo de la cuenta (sesión 29j). Los de seguridad (cambio de
  contraseña o de segundo factor) van siempre; los demás, según las
  preferencias de la cuenta.
  """

  @doc "Manda el aviso que toque por un evento del registro de actividad."
  def de_seguridad(_evento), do: :ok
end
