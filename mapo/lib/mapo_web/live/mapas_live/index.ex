defmodule MapoWeb.MapasLive.Index do
  @moduledoc """
  Los mapas guardados (docs/producto/mapas-guardados.md): los propios y los que
  comparte alguien de los equipos. Abrir, renombrar, compartir, duplicar y borrar.
  """

  use MapoWeb, :live_view

  import MapoWeb.Cifras, only: [fecha: 1]

  alias Mapo.Mapas
  alias Mapo.Teams
  alias MapoWeb.GuardarMapa
  alias MapoWeb.Mapas.{Ligado, Seguir}

  @vistas %{
    "buscador" => "Buscador",
    "mapa" => "Mapa",
    "logistica" => "Logística",
    "logistica/juntos" => "Logística, planes juntos"
  }

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="guardados">
      <section class="doc pegado" aria-labelledby="t-guardados">
        <header class="doc-cab">
          <h1 id="t-guardados">Mapas guardados</h1>
          <span class="doc-tipo">{cuantos(length(@mios))}</span>
        </header>

        <div class="doc-seccion">
          <p :if={@mios == []} class="nota">
            Todavía no guardas ninguno. En el <.link navigate={~p"/buscador"}>Buscador</.link>
            en el <.link navigate={~p"/mapa"}>Mapa</.link>
            o en <.link navigate={~p"/logistica"}>Logística</.link>, usa "Guardar en mapa".
          </p>

          <p :if={length(@mios) + length(@ajenos) > 1} class="doc-botones">
            <.link navigate={~p"/mapas/combinar"} class="boton chico-doc">Combinar dos mapas</.link>
          </p>

          <ul :if={@mios != []} class="lista-doc" id="mapas-mios">
            <li :for={m <- @mios} class="lista-fila" id={"mapa-#{m.id}"}>
              <div>
                <.link navigate={GuardarMapa.ruta(m)} class="lista-enlace">{m.nombre}</.link>
                <div class="secundario">{detalle(m)}</div>
                <div :if={@nuevos[m.id]} class="secundario mapa-nuevo">{@nuevos[m.id]}</div>
              </div>

              <details class="mapa-opciones" phx-mounted={JS.ignore_attributes(["open"])}>
                <summary aria-label={"Opciones de #{m.nombre}"}>Opciones</summary>

                <form id={"editar-#{m.id}"} phx-submit="editar" class="mapa-editar">
                  <input type="hidden" name="mapa_id" value={m.id} />
                  <label>
                    <span class="etiqueta">Nombre</span>
                    <input
                      type="text"
                      name="nombre"
                      value={m.nombre}
                      maxlength="120"
                      required
                      autocomplete="off"
                      class="campo"
                    />
                  </label>
                  <label :if={@equipos != []}>
                    <span class="etiqueta">Quién lo ve</span>
                    <select name="team_id" class="campo">
                      {Phoenix.HTML.Form.options_for_select(
                        [{"Solo tú", ""} | Enum.map(@equipos, &{"También #{&1.name}", &1.id})],
                        m.team_id
                      )}
                    </select>
                  </label>
                  <div class="doc-botones">
                    <button class="boton chico-doc">Guardar cambios</button>
                    <button
                      type="button"
                      class="boton chico-doc"
                      phx-click="duplicar"
                      phx-value-id={m.id}
                    >
                      Duplicar
                    </button>
                    <.link
                      :if={Seguir.se_sigue?(m)}
                      navigate={~p"/mapas/#{m.id}/seguir"}
                      class="boton chico-doc"
                    >
                      Hacer uno que lo siga
                    </.link>
                    <button
                      type="button"
                      class="boton chico-doc borrar"
                      phx-click="borrar"
                      phx-value-id={m.id}
                      data-confirm={"¿Borrar \"#{m.nombre}\"? No se puede deshacer."}
                    >
                      Borrar
                    </button>
                  </div>
                </form>
              </details>
            </li>
          </ul>
        </div>

        <div :if={@ajenos != []} class="doc-seccion">
          <h2>De tus equipos</h2>

          <ul class="lista-doc" id="mapas-equipo">
            <li :for={m <- @ajenos} class="lista-fila" id={"mapa-#{m.id}"}>
              <div>
                <.link navigate={GuardarMapa.ruta(m)} class="lista-enlace">{m.nombre}</.link>
                <div class="secundario">{detalle(m)} · {m.user.email}</div>
              </div>
              <div class="doc-botones">
                <button type="button" class="boton chico-doc" phx-click="duplicar" phx-value-id={m.id}>
                  Copiar a los tuyos
                </button>
                <.link
                  :if={Seguir.se_sigue?(m)}
                  navigate={~p"/mapas/#{m.id}/seguir"}
                  class="boton chico-doc"
                >
                  Seguir
                </.link>
              </div>
            </li>
          </ul>
        </div>

        <div class="doc-seccion">
          <p class="secundario">
            Un mapa guarda lo que pusiste, no las cifras: al abrirlo se calcula con los datos del
            día, y si una fuente se recargó desde entonces se avisa.
          </p>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Mapas guardados",
       equipos: Teams.list_teams(socket.assigns.current_scope)
     )
     |> cargar()}
  end

  defp cargar(socket) do
    scope = socket.assigns.current_scope
    todos = Mapas.listar(scope)
    {mios, ajenos} = Enum.split_with(todos, &Mapas.mio?(scope, &1))
    assign(socket, mios: mios, ajenos: ajenos, nuevos: nuevos(mios, todos))
  end

  # Qué hay de nuevo en el original de cada mapa ligado. El original está en la lista
  # si se puede ver.
  defp nuevos(mios, todos) do
    por_id = Map.new(todos, &{&1.id, &1})
    for m <- mios, m.sigue, texto = nuevo(m, por_id[m.sigue_id]), into: %{}, do: {m.id, texto}
  end

  defp nuevo(_mapa, nil), do: "Ya no se puede ver el original: se queda con lo último que trajo"

  defp nuevo(mapa, original) do
    case mapa |> Seguir.estados(original) |> Seguir.cambios() do
      [] -> nil
      cambios -> "Cambió el original: #{Ligado.nombres(cambios)}"
    end
  end

  @impl true
  def handle_event("editar", %{"mapa_id" => id, "nombre" => nombre} = params, socket) do
    attrs = %{"nombre" => nombre, "team_id" => params["team_id"]}
    con_mapa(socket, id, "Guardado.", &Mapas.actualizar(&1, &2, attrs))
  end

  def handle_event("duplicar", %{"id" => id}, socket) do
    con_mapa(socket, id, "Copiado.", fn scope, mapa ->
      Mapas.duplicar(scope, mapa, String.slice(mapa.nombre, 0, 112) <> " (copia)")
    end)
  end

  def handle_event("borrar", %{"id" => id}, socket),
    do: con_mapa(socket, id, "Borrado.", &Mapas.borrar/2)

  defp con_mapa(socket, id, aviso, f) do
    scope = socket.assigns.current_scope

    case Mapas.obtener(scope, id) do
      nil ->
        {:noreply, socket |> put_flash(:error, "Ese mapa ya no existe.") |> cargar()}

      mapa ->
        case f.(scope, mapa) do
          {:ok, _} -> {:noreply, socket |> put_flash(:info, aviso) |> cargar()}
          {:error, m} when is_binary(m) -> {:noreply, put_flash(socket, :error, m)}
          {:error, _} -> {:noreply, socket |> put_flash(:error, "No se pudo.") |> cargar()}
        end
    end
  end

  defp detalle(m) do
    [
      @vistas[m.vista],
      m.team && "compartido con #{m.team.name}",
      "guardado el #{fecha(m.updated_at)}",
      if(m.sigue, do: "sigue a #{m.sigue["nombre"]}", else: origenes(m.origenes))
    ]
    |> Enum.filter(& &1)
    |> Enum.join(" · ")
  end

  defp origenes([]), do: nil
  defp origenes(lista), do: "salió de " <> Enum.map_join(lista, " y ", & &1["nombre"])

  defp cuantos(1), do: "1 mapa"
  defp cuantos(n), do: "#{n} mapas"
end
