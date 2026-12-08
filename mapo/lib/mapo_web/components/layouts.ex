defmodule MapoWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use MapoWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :full_width?, :boolean,
    default: false,
    doc: """
    Para las vistas de mapo con plano a pantalla completa (ej. /mapa): el
    contenido ocupa toda la ventana y el membrete flota encima, pegado al
    plano. El propio contenido trae su parte "de relleno" (el mapa) con
    `flex-1 min-h-0`.
    """

  attr :amplio?, :boolean,
    default: false,
    doc: "Para las vistas con varios documentos sobre la mesa (ej. /perfil): ancho de 80rem."

  attr :seccion, :string,
    default: nil,
    doc:
      "la sección del membrete que va marcada: \"buscador\", \"mapa\", \"perfil\", \"logistica\", \"riesgos\", \"accesibilidad\", \"datos\" o \"equipos\""

  slot :inner_block, required: true

  slot :membrete,
    doc: """
    Segunda fila del membrete, propia de cada vista (ej. la ubicación en
    /mapa). Si no viene, va el correo de la cuenta, anotado a mano.
    """

  def app(assigns) do
    ~H"""
    <header
      id="cabecera"
      class={["cabecera", @full_width? && "cabecera-flotante", @current_scope && "con-menu"]}
    >
      <div class="membrete pegado">
        <.link navigate={~p"/"} class="marca">
          <img src={~p"/images/mapo-logo.svg"} alt="" /> <span>MAPO</span>
        </.link>

        <div :if={@current_scope || @membrete != []} class="membrete-datos">
          <%!-- Solo en celular: las secciones y la esquina se pliegan detrás
               de este botón, que dice dónde está la persona. --%>
          <button
            :if={@current_scope}
            type="button"
            class="menu-boton"
            aria-expanded="false"
            aria-controls="cabecera"
            phx-click={
              JS.toggle_class("abierta", to: "#cabecera")
              |> JS.toggle_attribute({"aria-expanded", "true", "false"})
            }
          >
            {nombre_seccion(@seccion)} <span aria-hidden="true">▾</span>
          </button>

          <nav :if={@current_scope} class="secciones" aria-label="Secciones">
            <.link
              :for={{clave, texto, ruta} <- secciones()}
              navigate={ruta}
              aria-current={@seccion == clave && "page"}
            >
              {texto}
            </.link>
          </nav>

          <div class="membrete-fila">
            <%= if @membrete != [] do %>
              {render_slot(@membrete)}
            <% else %>
              <span :if={@current_scope} class="mano">{@current_scope.user.email}</span>
            <% end %>
          </div>
        </div>
      </div>

      <div class="esquina">
        <%!-- El texto lo pone el script de root.html.heex; ignore evita que un
             parche de LiveView lo regrese a "Modo". --%>
        <button
          id="modo"
          type="button"
          class="modo"
          data-modo
          phx-update="ignore"
          phx-click={JS.dispatch("mapo:modo")}
        >
          Modo
        </button>

        <%= if @current_scope do %>
          <details
            class="cuenta-menu"
            phx-mounted={JS.ignore_attributes(["open"])}
            phx-click-away={JS.remove_attribute("open")}
          >
            <summary class="esquina-enlace">Cuenta <span aria-hidden="true">▾</span></summary>

            <div class="cuenta-opciones pegado">
              <span class="mano cuenta-correo">{@current_scope.user.email}</span>
              <.link navigate={~p"/configuracion/cuenta"}>Configuración</.link>
              <.link :if={Mapo.Reportes.administra?(@current_scope)} navigate={~p"/reportes"}>
                Reportes de datos
              </.link>
              <.link href={~p"/users/log-out"} method="delete">Salir</.link>
            </div>
          </details>
        <% else %>
          <.link navigate={~p"/users/log-in"} class="esquina-enlace">Entrar</.link>
        <% end %>
      </div>
    </header>

    <p :if={@current_scope && @current_scope.user.eliminar_en} class="aviso-baja" role="status">
      Tu cuenta se borrará el {MapoWeb.Cifras.fecha(@current_scope.user.eliminar_en)}.
      <.link navigate={~p"/configuracion/datos"}>Cancelar</.link>
    </p>

    <main class={[
      if(@full_width?, do: "fixed inset-0 flex flex-col", else: "px-4 sm:px-6 lg:px-8 pt-4 pb-16")
    ]}>
      <div class={[
        cond do
          @full_width? -> "flex-1 flex flex-col min-h-0"
          @amplio? -> "mx-auto max-w-7xl"
          true -> "mx-auto max-w-2xl"
        end,
        "space-y-4"
      ]}>
        {render_slot(@inner_block)}
      </div>
    </main>
    <.flash_group flash={@flash} />
    """
  end

  defp secciones do
    [
      {"buscador", "Buscador", ~p"/buscador"},
      {"mapa", "Mapa", ~p"/mapa"},
      {"perfil", "Perfil", ~p"/perfil"},
      {"logistica", "Logística", ~p"/logistica"},
      {"riesgos", "Riesgos", ~p"/riesgos"},
      {"accesibilidad", "Servicios", ~p"/accesibilidad"},
      {"datos", "Datos", ~p"/datos"},
      {"equipos", "Equipos", ~p"/teams"}
    ]
  end

  defp nombre_seccion(seccion) do
    Enum.find_value(secciones(), "Menú", fn {clave, texto, _} -> clave == seccion && texto end)
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} /> <.flash kind={:error} flash={@flash} />
      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
