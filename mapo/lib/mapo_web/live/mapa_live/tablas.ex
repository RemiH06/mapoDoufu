defmodule MapoWeb.MapaLive.Tablas do
  @moduledoc """
  Las plantillas de /mapa ("Ver como tabla" de Riesgos y de Servicios) comparten
  eventos (`vista`, `ver`, `fijar`, `soltar`, `citar`: `MapoWeb.Cotejo` los manda
  sin destino) e ids (`#matriz`, `#mapas-chicos`). Hay una tabla abierta a la vez,
  y aquí se manda cada evento y cada respuesta de mapo_core a la suya.
  """

  alias MapoWeb.MapaLive.TablaRiesgos
  alias MapoWeb.MapaLive.TablaServicios

  def evento("tabla_riesgos" = e, params, socket), do: TablaRiesgos.evento(e, params, socket)
  def evento("tabla_servicios" = e, params, socket), do: TablaServicios.evento(e, params, socket)

  def evento(e, params, %{assigns: %{servicios_tabla: %{}}} = socket),
    do: TablaServicios.evento(e, params, socket)

  def evento(e, params, socket), do: TablaRiesgos.evento(e, params, socket)

  @doc "Lo que contestó mapo_core a un `start_async` de una tabla."
  def recibir(%{assigns: %{riesgos_tabla: %{}}} = socket, :tabla_riesgos, que, r),
    do: TablaRiesgos.recibir(socket, que, r)

  def recibir(%{assigns: %{servicios_tabla: %{}}} = socket, :tabla_servicios, que, r),
    do: TablaServicios.recibir(socket, que, r)

  # La tabla se cerró antes de que llegara.
  def recibir(socket, _tabla, _que, _r), do: socket
end
