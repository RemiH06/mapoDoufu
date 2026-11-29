defmodule Mapo.Limpieza do
  @moduledoc """
  Tareas de mantenimiento cada hora (sesión 29j): borra el registro de actividad
  de más de 90 días y las cuentas cuyo plazo de gracia para borrarse ya venció.
  La primera vuelta es a los 5 minutos de arrancar. En test no corre
  (`config :mapo, Mapo.Limpieza, activa: false`): las pruebas llaman a `limpiar/1`.
  """

  use GenServer
  require Logger

  @cada :timer.hours(1)
  @primera :timer.minutes(5)

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil) do
    if Application.get_env(:mapo, __MODULE__, [])[:activa] != false,
      do: Process.send_after(self(), :limpiar, @primera)

    {:ok, nil}
  end

  @impl true
  def handle_info(:limpiar, estado) do
    limpiar()
    Process.send_after(self(), :limpiar, @cada)
    {:noreply, estado}
  end

  @doc "Una vuelta. Regresa cuánto borró de cada cosa."
  def limpiar(ahora \\ DateTime.utc_now()) do
    resultado = %{
      eventos: Mapo.Accounts.Seguridad.purgar_eventos(ahora),
      cuentas: Mapo.Accounts.Baja.borrar_vencidas(ahora)
    }

    Logger.info("limpieza: #{inspect(resultado)}")
    resultado
  rescue
    e ->
      Logger.error("limpieza falló: #{Exception.message(e)}")
      %{}
  end
end
