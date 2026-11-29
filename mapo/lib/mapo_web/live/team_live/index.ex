defmodule MapoWeb.TeamLive.Index do
  @moduledoc """
  Los equipos de la cuenta (sesión 29j): cada uno se despliega con sus mapas
  compartidos (sesiones, con cuántas marcas tienen y su última actividad) y sus
  datos propios, para abrir cualquiera sin entrar primero al equipo. Si solo hay
  un equipo, va abierto.
  """

  use MapoWeb, :live_view

  import MapoWeb.Cifras, only: [cifra: 1, fecha: 1]

  alias Mapo.Capas
  alias Mapo.Sesiones
  alias Mapo.Teams

  @roles %{owner: "Titular", admin: "Admin", member: "Miembro"}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="equipos">
      <section class="doc pegado" aria-labelledby="t-equipos">
        <header class="doc-cab">
          <h1 id="t-equipos">Equipos</h1>
          <span class="doc-tipo">{length(@equipos)} {if length(@equipos) == 1,
            do: "equipo",
            else: "equipos"}</span>
        </header>

        <div class="doc-seccion">
          <p :if={@equipos == []} class="nota">
            Todavía no estás en ningún equipo. Crea uno o pide que te inviten.
          </p>

          <details
            :for={e <- @equipos}
            id={"equipo-#{e.team.id}"}
            class="equipo-desplegable"
            open={length(@equipos) == 1}
          >
            <summary>
              <span class="equipo-nombre">{e.team.name}</span>
              <span class="secundario">
                {@roles[e.rol]} · {personas(e.miembros)} · {mapas(e.sesiones)}
              </span>
            </summary>

            <div class="equipo-contenido">
              <h2>Mapas compartidos</h2>
              <p :if={e.sesiones == []} class="secundario">
                Sin sesiones todavía. <.link navigate={~p"/teams/#{e.team}"}>Abre una</.link>
                para marcar el mapa con tu equipo.
              </p>
              <ul :if={e.sesiones != []} class="lista-doc">
                <li :for={s <- e.sesiones} class="lista-fila">
                  <.link navigate={~p"/sesiones/#{s.sesion}"} class="lista-enlace">
                    {s.sesion.nombre}
                  </.link>
                  <span class="lista-fin secundario">
                    {marcas(s.marcas)} · {fecha(s.ultima)}
                  </span>
                </li>
              </ul>

              <h2>Datos propios</h2>
              <p :if={e.capas == []} class="secundario">
                Ninguno todavía. <.link navigate={~p"/teams/#{e.team}/datos"}>Sube un archivo</.link>
                y se vuelve un acetato en el mapa.
              </p>
              <ul :if={e.capas != []} class="lista-doc">
                <li :for={c <- e.capas} class="lista-fila">
                  <.link navigate={~p"/mapa?#{[capa: c.id]}"} class="lista-enlace">{c.nombre}</.link>
                  <span class="lista-fin secundario">{renglones(c)}</span>
                </li>
              </ul>

              <p class="equipo-pie">
                <.link navigate={~p"/teams/#{e.team}"}>Miembros e invitaciones</.link>
                <.link navigate={~p"/teams/#{e.team}/datos"}>Todos los datos del equipo</.link>
              </p>
            </div>
          </details>

          <div class="doc-botones">
            <.button variant="primary" navigate={~p"/teams/new"}>Crear equipo</.button>
          </div>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    sesiones = Enum.group_by(Sesiones.list_sesiones_con_marcas(scope), & &1.sesion.team_id)
    capas = Enum.group_by(Capas.list_capas_del_usuario(scope), & &1.team_id)

    equipos =
      for e <- Teams.list_teams_con_rol(scope) do
        Map.merge(e, %{
          sesiones: Map.get(sesiones, e.team.id, []),
          capas: Map.get(capas, e.team.id, [])
        })
      end

    {:ok, assign(socket, equipos: equipos, roles: @roles, page_title: "Equipos")}
  end

  defp personas(1), do: "1 persona"
  defp personas(n), do: "#{cifra(n)} personas"

  defp mapas([]), do: "sin mapas"
  defp mapas([_]), do: "1 mapa"
  defp mapas(l), do: "#{length(l)} mapas"

  defp marcas(1), do: "1 marca"
  defp marcas(n), do: "#{cifra(n)} marcas"

  defp renglones(%{tipo: "raster"}), do: "ráster"
  defp renglones(%{num_filas: n}) when is_integer(n), do: "#{cifra(n)} renglones"
  defp renglones(_), do: ""
end
