defmodule MapoWeb.TeamLive.Show do
  use MapoWeb, :live_view

  alias Mapo.Teams
  alias Mapo.Sesiones

  @role_labels %{owner: "Titular", admin: "Admin", member: "Miembro"}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="equipos" amplio?={true}>
      <div class="equipo">
        <section class="doc pegado" aria-labelledby="t-equipo">
          <header class="doc-cab">
            <h1 id="t-equipo">{@team.name}</h1>
            <span class="doc-tipo">Tu rol: {@role_labels[@current_role]}</span>
          </header>

          <div class="doc-seccion">
            <h2>Miembros</h2>

            <ul class="lista-doc">
              <li :for={m <- @memberships} class="lista-fila">
                <span>{m.user.email}</span>
                <span class="lista-fin">
                  <form
                    :if={rol_editable?(@current_role, m, @owner_count)}
                    id={"rol-#{m.id}"}
                    phx-change="cambiar_rol"
                  >
                    <input type="hidden" name="membresia" value={m.id} />
                    <select name="rol" class="membrete-select" aria-label={"Rol de #{m.user.email}"}>
                      {Phoenix.HTML.Form.options_for_select(@opciones_rol, to_string(m.role))}
                    </select>
                  </form>
                  <span
                    :if={not rol_editable?(@current_role, m, @owner_count)}
                    class={["sello-rol", m.role == :owner && "dueno"]}
                  >
                    {@role_labels[m.role]}
                  </span>
                  <.button
                    :if={
                      Teams.puede_quitar?(@current_role, m, @current_scope) and
                        not (m.role == :owner and @owner_count <= 1)
                    }
                    phx-click="remove_member"
                    phx-value-id={m.id}
                    data-confirm="¿Quitar a esta persona del equipo?"
                    class="boton chico-doc borrar"
                  >
                    Quitar
                  </.button>
                </span>
              </li>
            </ul>
          </div>

          <div :if={@can_manage?} class="doc-seccion">
            <h2>Agregar a alguien</h2>

            <.form for={@add_form} id="add_member_form" phx-submit="add_member" class="agregar">
              <.input field={@add_form[:email]} type="email" label="Correo" required />
              <.input
                field={@add_form[:role]}
                type="select"
                label="Rol"
                options={[{"Miembro", "member"}, {"Admin", "admin"}]}
              /> <.button phx-disable-with="Agregando...">Agregar</.button>
            </.form>

            <p class="secundario">Si todavía no tiene cuenta, le llega una invitación al correo.</p>
          </div>

          <div :if={@can_manage? and @invitaciones_pendientes != []} class="doc-seccion">
            <h2>Invitaciones pendientes</h2>

            <ul class="lista-doc">
              <li :for={i <- @invitaciones_pendientes} class="lista-fila">
                <span>{i.email}</span>
                <span class="lista-fin">
                  <span class="sello-rol">{@role_labels[i.role]}</span>
                  <.button
                    phx-click="cancelar_invitacion"
                    phx-value-id={i.id}
                    data-confirm="¿Cancelar esta invitación?"
                    class="boton chico-doc borrar"
                  >
                    Cancelar
                  </.button>
                </span>
              </li>
            </ul>
          </div>
        </section>

        <section class="doc pegado" aria-labelledby="t-sesiones">
          <header class="doc-cab">
            <h2 id="t-sesiones">Sesiones</h2>
            <span class="doc-tipo">Mapas compartidos</span>
          </header>

          <div class="doc-seccion">
            <p :if={@sesiones == []} class="nota">
              Todavía no hay sesiones. En una sesión, lo que alguien marca en el mapa lo ven los demás al instante.
            </p>

            <ul :if={@sesiones != []} class="lista-doc">
              <li :for={s <- @sesiones} class="lista-fila">
                <.link navigate={~p"/sesiones/#{s}"} class="lista-enlace">{s.nombre}</.link>
              </li>
            </ul>

            <.form for={@sesion_form} id="sesion_form" phx-submit="crear_sesion" class="agregar">
              <.input field={@sesion_form[:nombre]} type="text" label="Sesión nueva" required />
              <.button variant="primary" phx-disable-with="Creando...">Crear sesión</.button>
            </.form>
          </div>
        </section>

        <section class="doc pegado" aria-labelledby="t-datos-propios">
          <header class="doc-cab">
            <h2 id="t-datos-propios">Datos propios</h2>
            <span class="doc-tipo">Acetatos del equipo</span>
          </header>

          <div class="doc-seccion">
            <p class="secundario">
              Una tabla con coordenadas o claves de INEGI, un archivo vectorial o un ráster se vuelve acetato en el mapa.
            </p>

            <p><.link navigate={~p"/teams/#{@team}/datos"}>Ver los datos del equipo</.link></p>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  # Solo un titular cambia roles; el único titular no se puede bajar
  # (`Teams.cambiar_rol/4`), así que su fila no ofrece el cambio.
  defp rol_editable?(:owner, m, owner_count), do: not (m.role == :owner and owner_count <= 1)
  defp rol_editable?(_rol, _m, _owner_count), do: false

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    scope = socket.assigns.current_scope
    team = Teams.get_team!(scope, id)

    {:ok,
     socket
     |> assign(
       team: team,
       add_form: to_form(%{"email" => "", "role" => "member"}, as: "member"),
       role_labels: @role_labels,
       opciones_rol: Enum.map(~w(owner admin member)a, &{@role_labels[&1], to_string(&1)}),
       invitaciones_pendientes: Teams.list_invitaciones_pendientes(scope, team),
       sesiones: Sesiones.list_sesiones(scope, team.id),
       sesion_form: to_form(%{"nombre" => ""}, as: "sesion")
     )
     |> recargar_miembros()}
  end

  # Miembros, cuántos titulares hay y el rol propio, que también puede cambiar.
  defp recargar_miembros(socket) do
    %{current_scope: scope, team: team} = socket.assigns
    memberships = Teams.list_team_memberships(team.id)
    role = Teams.role_in_team(scope, team.id)

    assign(socket,
      memberships: memberships,
      owner_count: Enum.count(memberships, &(&1.role == :owner)),
      current_role: role,
      can_manage?: role in [:owner, :admin]
    )
  end

  @impl true
  def handle_event("cambiar_rol", %{"membresia" => id, "rol" => rol}, socket)
      when rol in ~w(owner admin member) do
    %{current_scope: scope, team: team, memberships: memberships} = socket.assigns
    membership = Enum.find(memberships, &(to_string(&1.id) == id))

    case membership && Teams.cambiar_rol(scope, team, membership, String.to_existing_atom(rol)) do
      {:ok, cambiada} ->
        MapoWeb.UserAuth.reconectar_cuenta(cambiada.user_id)

        {:noreply,
         socket
         |> put_flash(:info, "#{membership.user.email} ahora es #{@role_labels[cambiada.role]}.")
         |> recargar_miembros()}

      {:error, :last_owner} ->
        {:noreply,
         socket
         |> put_flash(:error, "El equipo necesita al menos una persona titular.")
         |> recargar_miembros()}

      _ ->
        {:noreply, recargar_miembros(socket)}
    end
  end

  def handle_event("add_member", %{"member" => %{"email" => email, "role" => role}}, socket) do
    scope = socket.assigns.current_scope
    team = socket.assigns.team

    # Siempre por invitación, tenga o no cuenta: así nadie entra sin aceptar
    # y el mensaje no delata qué correos están registrados en Mapo. Que ya
    # sea miembro sí se dice: la lista de miembros ya lo muestra.
    ya_es_miembro? =
      Enum.any?(
        socket.assigns.memberships,
        &(String.downcase(&1.user.email) == String.downcase(email))
      )

    if ya_es_miembro? do
      {:noreply, put_flash(socket, :error, "Esa persona ya es miembro de este equipo.")}
    else
      case Teams.invitar_por_correo(
             scope,
             team,
             email,
             String.to_existing_atom(role),
             &url(~p"/invitaciones/#{&1}")
           ) do
        {:ok, _invitacion} ->
          {:noreply,
           socket
           |> put_flash(:info, "Se envió una invitación a #{email}.")
           |> assign(
             invitaciones_pendientes: Teams.list_invitaciones_pendientes(scope, team),
             add_form: to_form(%{"email" => "", "role" => "member"}, as: "member")
           )}

        {:error, %Ecto.Changeset{}} ->
          {:noreply, put_flash(socket, :error, "No se pudo enviar la invitación.")}
      end
    end
  end

  def handle_event("cancelar_invitacion", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope
    team = socket.assigns.team
    invitacion = Teams.get_invitacion!(id)

    {:ok, _invitacion} = Teams.cancelar_invitacion(scope, invitacion)

    {:noreply,
     socket
     |> put_flash(:info, "Invitación cancelada.")
     |> assign(invitaciones_pendientes: Teams.list_invitaciones_pendientes(scope, team))}
  end

  def handle_event("remove_member", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope
    team = socket.assigns.team
    membership = Teams.get_membership!(id)

    case Teams.remove_member(scope, team, membership) do
      {:ok, quitada} ->
        MapoWeb.UserAuth.reconectar_cuenta(quitada.user_id)

        {:noreply,
         socket |> put_flash(:info, "Miembro quitado del equipo.") |> recargar_miembros()}

      {:error, :last_owner} ->
        {:noreply, put_flash(socket, :error, "El equipo necesita al menos una persona titular.")}

      {:error, :sin_permiso} ->
        {:noreply,
         put_flash(socket, :error, "A esa persona solo la puede quitar alguien titular.")}
    end
  end

  def handle_event("crear_sesion", %{"sesion" => %{"nombre" => nombre}}, socket) do
    scope = socket.assigns.current_scope
    team = socket.assigns.team

    case Sesiones.create_sesion(scope, team.id, %{"nombre" => nombre}) do
      {:ok, sesion} ->
        {:noreply, push_navigate(socket, to: ~p"/sesiones/#{sesion}")}

      {:error, changeset} ->
        {:noreply, assign(socket, sesion_form: to_form(changeset, action: :insert, as: "sesion"))}
    end
  end
end
