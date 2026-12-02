defmodule MapoWeb.ReportesLive.Index do
  @moduledoc """
  Los reportes de datos para quien administra la instalación (sesión 32,
  docs/producto/configuracion.md, "Reportar un dato"): qué fuente, en qué zona,
  qué se ve mal y quién lo mandó, y su estado. Quien reportó ve el estado en
  "Datos y cuenta". Para cualquier otra cuenta la ruta no existe (404).
  """
  use MapoWeb, :live_view

  import MapoWeb.Cifras, only: [fecha: 1]

  alias Mapo.Reportes
  alias Mapo.Reportes.Reporte

  @nombres %{
    "nuevo" => "Nuevo",
    "revisando" => "En revisión",
    "corregido" => "Corregido",
    "descartado" => "Descartado"
  }

  @doc "Cómo se lee un estado (también en \"Mis reportes\")."
  def nombre_estado(estado), do: Map.get(@nombres, estado, estado)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="doc pegado" aria-labelledby="t-reportes">
        <header class="doc-cab">
          <h1 id="t-reportes">Reportes de datos</h1>
          <span class="doc-tipo">Administración</span>
        </header>

        <nav class="doc-seccion doc-botones" aria-label="Filtrar por estado">
          <.link
            :for={{clave, nombre} <- [{nil, "Todos"} | Enum.map(@estados, &{&1, nombre_estado(&1)})]}
            patch={if clave, do: ~p"/reportes?estado=#{clave}", else: ~p"/reportes"}
            aria-current={if @estado == clave, do: "page"}
            class="boton chico-doc"
          >
            {nombre} ({if clave, do: @cuentas[clave] || 0, else: Enum.sum(Map.values(@cuentas))})
          </.link>
        </nav>

        <div class="doc-seccion">
          <p :if={@reportes == []} class="nota">No hay reportes aquí.</p>

          <article :for={r <- @reportes} id={"reporte-#{r.id}"} class="reporte">
            <header class="lista-fila">
              <strong>{r.fuente}<span :if={r.zona} class="secundario"> · {r.zona}</span></strong>
              <span class="lista-fin secundario">{fecha(r.inserted_at)}</span>
            </header>
            <p class="reporte-texto">{r.descripcion}</p>
            <form id={"estado-#{r.id}"} phx-change="estado" class="lista-fila">
              <span class="secundario">
                {if r.user, do: r.user.email, else: "Cuenta borrada"}
              </span>
              <input type="hidden" name="reporte" value={r.id} />
              <select name="estado" class="membrete-select lista-fin" aria-label="Estado del reporte">
                {Phoenix.HTML.Form.options_for_select(
                  Enum.map(@estados, &{nombre_estado(&1), &1}),
                  r.estado
                )}
              </select>
            </form>
          </article>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    unless Reportes.administra?(socket.assigns.current_scope),
      do: raise(Ecto.NoResultsError, queryable: Reporte)

    {:ok, assign(socket, page_title: "Reportes de datos", estados: Reporte.estados())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    estado = if params["estado"] in Reporte.estados(), do: params["estado"]
    {:noreply, socket |> assign(estado: estado) |> cargar()}
  end

  @impl true
  def handle_event("estado", %{"reporte" => id, "estado" => estado}, socket) do
    case Reportes.cambiar_estado(socket.assigns.current_scope, id, estado) do
      {:ok, r} ->
        {:noreply,
         socket |> put_flash(:info, "Reporte marcado: #{nombre_estado(r.estado)}.") |> cargar()}

      _ ->
        {:noreply, socket |> put_flash(:error, "No se pudo cambiar el estado.") |> cargar()}
    end
  end

  defp cargar(socket) do
    scope = socket.assigns.current_scope

    assign(socket,
      reportes: Reportes.list_todos(scope, socket.assigns.estado),
      cuentas: Reportes.contar_por_estado(scope)
    )
  end
end
