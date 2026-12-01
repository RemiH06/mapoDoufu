defmodule MapoWeb.ConfigLive.Sudo do
  @moduledoc """
  El modo sudo de /configuracion (docs/producto/configuracion.md): lo que da
  acceso a la cuenta solo se cambia hasta 10 minutos después de entrar, y se
  revisa otra vez al guardar porque se vence con la página abierta.
  """

  use MapoWeb, :html

  import Phoenix.LiveView, only: [put_flash: 3]

  alias Mapo.Accounts

  # Minutos desde la última entrada para cambiar lo que da acceso a la cuenta.
  @sudo_minutos -10

  attr :que, :string, required: true
  attr :apartado, :string, required: true

  def pedir_sudo(assigns) do
    ~H"""
    <p class="nota">
      Para {@que} hay que confirmar que eres tú (entraste hace más de 10 minutos).
      <.link href={~p"/users/log-in?#{[volver: @apartado]}"}>Volver a entrar</.link>
    </p>
    """
  end

  # El modo sudo se vence con la página abierta: se revisa otra vez al guardar.
  def sudo(socket), do: Accounts.sudo_mode?(socket.assigns.current_scope.user, @sudo_minutos)

  def sin_sudo(socket) do
    socket
    |> assign(sudo?: false)
    |> put_flash(
      :error,
      "Pasaron más de 10 minutos desde que entraste: vuelve a entrar para cambiarlo."
    )
  end

  def con_usuario(socket, user) do
    scope = socket.assigns.current_scope
    # Lo virtual (authenticated_at, para el modo sudo) viene de la sesión, no de la base.
    assign(socket,
      current_scope: %{scope | user: %{user | authenticated_at: scope.user.authenticated_at}}
    )
  end
end
