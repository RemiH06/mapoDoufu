defmodule MapoWeb.ConfigLive.Index do
  @moduledoc """
  Configuración de la cuenta (sesión 29j, docs/producto/configuracion.md): una
  barra lateral con apartados, cada uno en `/configuracion/:apartado`.

  La página no pide haber entrado hace poco: solo lo que cambia el acceso
  (correo, contraseña, segundo factor, borrar la cuenta) pide confirmar que es la
  persona (modo sudo, 10 minutos desde la última entrada), y eso se revisa otra
  vez al guardar.
  """

  use MapoWeb, :live_view

  import MapoWeb.Cifras, only: [cifra: 2, fecha: 1]

  alias Mapo.Accounts
  alias Mapo.MapoCore
  alias MapoWeb.ConfigLive.Ayuda
  alias MapoWeb.Preferencias
  alias MapoWeb.ZonaSelector

  @apartados [
    {"cuenta", "Cuenta"},
    {"seguridad", "Seguridad"},
    {"apariencia", "Apariencia"},
    {"formato", "Cifras y fechas"},
    {"ayuda", "Ayuda y fuentes"}
  ]
  @claves Enum.map(@apartados, &elem(&1, 0))

  # Minutos desde la última entrada para cambiar lo que da acceso a la cuenta.
  @sudo_minutos -10

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} amplio?={true}>
      <div class="config">
        <nav class="config-barra pegado" aria-label="Apartados de la configuración">
          <p class="config-barra-titulo">Configuración</p>
          <ul>
            <li :for={{clave, texto} <- @apartados}>
              <.link patch={~p"/configuracion/#{clave}"} aria-current={@apartado == clave && "page"}>
                {texto}
              </.link>
            </li>
          </ul>
        </nav>

        <section class="doc pegado config-hoja" aria-labelledby="t-apartado">
          <header class="doc-cab">
            <h1 id="t-apartado">{titulo(@apartado)}</h1>
            <span class="doc-tipo mano">{@current_scope.user.email}</span>
          </header>

          {apartado(assigns)}
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp apartado(%{apartado: "cuenta"} = assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Correo</h2>

      <.pedir_sudo :if={!@sudo?} que="cambiar el correo" apartado="cuenta" />

      <.form
        :if={@sudo?}
        for={@email_form}
        id="email_form"
        phx-submit="update_email"
        phx-change="validate_email"
        class="grid gap-3"
      >
        <.input
          field={@email_form[:email]}
          type="email"
          label="Correo electrónico"
          autocomplete="username"
          spellcheck="false"
          required
        />
        <p class="secundario">
          El cambio vale hasta que abras el enlace que llega al correo nuevo.
        </p>

        <div class="doc-botones">
          <.button phx-disable-with="Mandando...">Cambiar correo</.button>
        </div>
      </.form>
    </div>

    <div class="doc-seccion">
      <h2>Zona en la que opero</h2>
      <p class="secundario">
        Las vistas la abren cuando el enlace no trae otra. También se guarda con
        "Guardar como mi zona" en el selector de cualquier vista.
      </p>

      <.live_component
        module={ZonaSelector}
        id="zona-cuenta"
        zona={@zona}
        scope={@current_scope}
        dibujar?={false}
        etiqueta="Mi zona"
      />
    </div>
    """
  end

  defp apartado(%{apartado: "seguridad"} = assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Contraseña</h2>

      <.pedir_sudo :if={!@sudo?} que="cambiar la contraseña" apartado="seguridad" />

      <.form
        :if={@sudo?}
        for={@password_form}
        id="password_form"
        action={~p"/users/update-password"}
        method="post"
        phx-change="validate_password"
        phx-submit="update_password"
        phx-trigger-action={@trigger_submit}
        class="grid gap-3"
      >
        <input
          name={@password_form[:email].name}
          type="hidden"
          id="hidden_user_email"
          spellcheck="false"
          value={@current_scope.user.email}
        />
        <.input
          field={@password_form[:password]}
          type="password"
          label="Contraseña nueva"
          autocomplete="new-password"
          spellcheck="false"
          required
        />
        <.input
          field={@password_form[:password_confirmation]}
          type="password"
          label="Otra vez, para confirmar"
          autocomplete="new-password"
          spellcheck="false"
        />
        <p class="secundario">
          De 12 a 72 caracteres. Al guardarla se cierran las demás sesiones abiertas de esta cuenta.
        </p>

        <div class="doc-botones">
          <.button phx-disable-with="Guardando...">Guardar contraseña</.button>
        </div>
      </.form>
    </div>
    """
  end

  defp apartado(%{apartado: "apariencia"} = assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Tema</h2>
      <p class="secundario">
        Se guarda en este dispositivo, no en la cuenta: el botón de la esquina cambia lo mismo.
      </p>

      <div id="tema-opciones" class="config-opciones" phx-update="ignore" role="group" aria-label="Tema">
        <button
          :for={{valor, texto} <- [{"sistema", "Como el sistema"}, {"light", "Claro"}, {"dark", "Oscuro"}]}
          type="button"
          class="boton"
          data-tema-opcion={valor}
          aria-pressed="false"
          phx-click={JS.dispatch("mapo:tema-fijar", detail: %{tema: valor})}
        >
          {texto}
        </button>
      </div>
    </div>

    <.form for={@pref_form} id="pref_accesibilidad" phx-change="preferencias" class="doc-seccion grid gap-4">
      <h2>Accesibilidad</h2>
      <p class="secundario">Estas sí van con la cuenta: valen en cualquier dispositivo donde entres.</p>

      <fieldset class="config-campo">
        <legend>Movimiento</legend>
        <.radio
          field={@pref_form[:movimiento]}
          opciones={[
            {"sistema", "Como lo pida el sistema"},
            {"reducido", "Menos movimiento: sin animaciones ni desplazamientos suaves del plano"}
          ]}
        />
      </fieldset>

      <fieldset class="config-campo">
        <legend>Contraste</legend>
        <.radio
          field={@pref_form[:contraste]}
          opciones={[
            {"normal", "El de cada piel (texto 7:1, secundario 4.5:1)"},
            {"alto", "Alto: el texto secundario y las líneas, del color del texto"}
          ]}
        />
      </fieldset>

      <fieldset class="config-campo">
        <legend>Colores de categoría</legend>
        <.radio
          field={@pref_form[:daltonismo]}
          opciones={[
            {"false", "Los de cada piel"},
            {"true", "Para daltonismo: rutas, peligros y semáforo con la paleta de Okabe-Ito"}
          ]}
        />
        <p class="secundario">
          Las escalas por clases del mapa (viridis, cividis y las de ColorBrewer) ya son aptas para daltonismo.
        </p>
      </fieldset>

      <div class="config-muestra" aria-label="Muestra de colores de categoría">
        <span :for={v <- ~w(--f-movilidad --f-urbanismo --f-demografia --f-comercio --f-seguridad)} style={"--v: var(#{v})"}></span>
      </div>
    </.form>
    """
  end

  defp apartado(%{apartado: "formato"} = assigns) do
    ~H"""
    <.form for={@pref_form} id="pref_formato" phx-change="preferencias" class="doc-seccion grid gap-4">
      <fieldset class="config-campo">
        <legend>Cifras</legend>
        <.radio
          field={@pref_form[:cifras]}
          opciones={[
            {"coma", {"1,385,629.5", "como en México"}},
            {"punto", {"1.385.629,5", nil}},
            {"espacio", {"1 385 629,5", nil}}
          ]}
        />
      </fieldset>

      <fieldset class="config-campo">
        <legend>Fechas</legend>
        <.radio
          field={@pref_form[:fechas]}
          opciones={[
            {"larga", {"29 de noviembre de 2026", nil}},
            {"iso", {"2026-11-29", nil}},
            {"corta", {"29/11/2026", nil}}
          ]}
        />
      </fieldset>

      <p class="nota" id="formato-muestra">
        Así se ve: {muestra(@current_scope)}.
      </p>
      <p class="secundario">
        Valen para las pantallas. Los archivos que se descargan (CSV, GeoJSON) siempre van
        con punto decimal y sin separador de miles, para que los lea cualquier programa.
      </p>
    </.form>
    """
  end

  defp apartado(%{apartado: "ayuda"} = assigns) do
    ~H"""
    <Ayuda.preguntas />
    <Ayuda.cortes cortes={@cortes} />
    <Ayuda.licencia />
    """
  end

  attr :que, :string, required: true
  attr :apartado, :string, required: true

  defp pedir_sudo(assigns) do
    ~H"""
    <p class="nota">
      Para {@que} hay que confirmar que eres tú (entraste hace más de 10 minutos).
      <.link href={~p"/users/log-in?#{[volver: @apartado]}"}>Volver a entrar</.link>
    </p>
    """
  end

  attr :field, Phoenix.HTML.FormField, required: true
  attr :opciones, :list, required: true

  defp radio(assigns) do
    ~H"""
    <label :for={{valor, texto} <- @opciones} class="config-radio">
      <input
        type="radio"
        name={@field.name}
        value={valor}
        checked={to_string(@field.value) == valor}
      />
      <span :if={is_binary(texto)}>{texto}</span>
      <span :if={is_tuple(texto)}>
        <span class="muestra">{elem(texto, 0)}</span>
        <span :if={elem(texto, 1)} class="ml-1">({elem(texto, 1)})</span>
      </span>
    </label>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    socket =
      case Accounts.update_user_email(socket.assigns.current_scope.user, token) do
        {:ok, _user} ->
          put_flash(socket, :info, "Correo cambiado con éxito.")

        {:error, _} ->
          put_flash(socket, :error, "El enlace para cambiar de correo no es válido o ya expiró.")
      end

    {:ok, push_navigate(socket, to: ~p"/configuracion/cuenta")}
  end

  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    {:ok,
     socket
     |> assign(
       apartados: @apartados,
       apartado: "cuenta",
       sudo?: Accounts.sudo_mode?(user, @sudo_minutos),
       email_form: to_form(Accounts.change_user_email(user, %{}, validate_unique: false)),
       password_form: to_form(Accounts.change_user_password(user, %{}, hash_password: false)),
       trigger_submit: false,
       zona: nil,
       zona_cargada?: false,
       cortes: nil
     )
     |> assign_pref_form()}
  end

  @impl true
  def handle_params(%{"apartado" => apartado}, _uri, socket) when apartado in @claves do
    {:noreply,
     socket
     |> assign(apartado: apartado, page_title: titulo(apartado))
     |> cargar(apartado)}
  end

  # Sin apartado, o uno que no existe: Cuenta.
  def handle_params(_params, uri, socket),
    do: handle_params(%{"apartado" => "cuenta"}, uri, socket)

  # La zona guardada se resuelve con mapo_core y las fechas de carga también:
  # solo cuando se abre su apartado, y una vez.
  defp cargar(%{assigns: %{zona_cargada?: false}} = socket, "cuenta") do
    scope = socket.assigns.current_scope

    socket
    |> assign(zona_cargada?: true)
    |> start_async(:zona, fn -> ZonaSelector.zona_inicial(scope) end)
  end

  defp cargar(%{assigns: %{cortes: nil}} = socket, "ayuda") do
    socket
    |> assign(cortes: :cargando)
    |> start_async(:cortes, fn -> Ayuda.cargar_cortes(&MapoCore.carga/1) end)
  end

  defp cargar(socket, _apartado), do: socket

  @impl true
  def handle_async(:zona, {:ok, zona}, socket), do: {:noreply, assign(socket, zona: zona)}
  def handle_async(:zona, _salida, socket), do: {:noreply, socket}

  def handle_async(:cortes, {:ok, cortes}, socket), do: {:noreply, assign(socket, cortes: cortes)}
  def handle_async(:cortes, _salida, socket), do: {:noreply, assign(socket, cortes: [])}

  @impl true
  def handle_info({:zona_elegida, zona}, socket), do: {:noreply, assign(socket, zona: zona)}

  # El adaptador de correo de pruebas le avisa al proceso que lo mandó.
  def handle_info({:email, _correo}, socket), do: {:noreply, socket}

  @impl true
  def handle_event("preferencias", %{"preferencias" => params}, socket) do
    case Accounts.update_preferencias(socket.assigns.current_scope, params) do
      {:ok, user} ->
        scope = %{socket.assigns.current_scope | user: user}
        Preferencias.usar(scope)

        {:noreply,
         socket
         |> assign(current_scope: scope)
         |> assign_pref_form()
         |> push_event("mapo:preferencias", Preferencias.evento(user.preferencias))}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "No se pudo guardar esa preferencia.")}
    end
  end

  def handle_event("validate_email", %{"user" => user_params}, socket) do
    email_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_email(user_params, validate_unique: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, email_form: email_form)}
  end

  def handle_event("update_email", %{"user" => user_params}, socket) do
    user = socket.assigns.current_scope.user

    with true <- sudo(socket),
         %{valid?: true} = changeset <- Accounts.change_user_email(user, user_params) do
      Accounts.deliver_user_update_email_instructions(
        Ecto.Changeset.apply_action!(changeset, :insert),
        user.email,
        &url(~p"/users/settings/confirm-email/#{&1}")
      )

      {:noreply,
       put_flash(socket, :info, "Se envió un enlace de confirmación a la nueva dirección de correo.")}
    else
      false -> {:noreply, sin_sudo(socket)}
      changeset -> {:noreply, assign(socket, :email_form, to_form(changeset, action: :insert))}
    end
  end

  def handle_event("validate_password", %{"user" => user_params}, socket) do
    password_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_password(user_params, hash_password: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, password_form: password_form)}
  end

  def handle_event("update_password", %{"user" => user_params}, socket) do
    user = socket.assigns.current_scope.user

    with true <- sudo(socket),
         %{valid?: true} = changeset <- Accounts.change_user_password(user, user_params) do
      {:noreply, assign(socket, trigger_submit: true, password_form: to_form(changeset))}
    else
      false -> {:noreply, sin_sudo(socket)}
      changeset -> {:noreply, assign(socket, password_form: to_form(changeset, action: :insert))}
    end
  end

  # El modo sudo se vence con la página abierta: se revisa otra vez al guardar.
  defp sudo(socket), do: Accounts.sudo_mode?(socket.assigns.current_scope.user, @sudo_minutos)

  defp sin_sudo(socket) do
    socket
    |> assign(sudo?: false)
    |> put_flash(:error, "Pasaron más de 10 minutos desde que entraste: vuelve a entrar para cambiarlo.")
  end

  defp assign_pref_form(socket) do
    p = socket.assigns.current_scope.user.preferencias

    form =
      to_form(
        %{
          "movimiento" => p.movimiento,
          "contraste" => p.contraste,
          "daltonismo" => to_string(p.daltonismo),
          "cifras" => p.cifras,
          "fechas" => p.fechas
        },
        as: "preferencias"
      )

    assign(socket, pref_form: form)
  end

  # Depende de la cuenta para que se vuelva a pintar al cambiar la preferencia.
  defp muestra(scope) do
    Preferencias.usar(scope)
    "#{cifra(1_385_629.5, 1)} habitantes, cargada el #{fecha(Date.utc_today())}"
  end

  defp titulo(clave), do: Enum.find_value(@apartados, "Configuración", fn {c, t} -> c == clave && t end)
end
