defmodule MapoWeb.PerfilLive.Ambiente do
  @moduledoc """
  El papel "Clima y ambiente" de `/perfil` llega aparte del perfil
  (`MapoCore.perfil_ambiente/1`), para no hacerlo esperar, y se pega a él como
  `perfil["ambiente"]` solo si sigue siendo la misma zona. Ver
  docs/producto/perfil.md.
  """

  import Phoenix.LiveView, only: [start_async: 3]
  import Phoenix.Component, only: [assign: 3]

  def pedir(socket, clave),
    do: start_async(socket, :ambiente, fn -> {clave, Mapo.MapoCore.perfil_ambiente(clave)} end)

  def recibir(%{assigns: %{consultada: clave}} = socket, {:ok, {clave, respuesta}}) do
    case respuesta do
      {:ok, a} -> pegar(socket, a)
      _ -> pegar(socket, %{"error" => true})
    end
  end

  def recibir(socket, {:exit, _}), do: pegar(socket, %{"error" => true})
  # De una zona que ya no es la consultada.
  def recibir(socket, _otra), do: socket

  defp pegar(%{assigns: %{perfil: %{} = p}} = socket, a),
    do: assign(socket, :perfil, Map.put(p, "ambiente", a))

  defp pegar(socket, _a), do: socket
end
