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
  alias Mapo.Accounts.Seguridad, as: Seg
  alias Mapo.Accounts.{Baja, Exportar, Foto, Passkeys}
  alias Mapo.Reportes
  alias MapoWeb.ConfigLive.Ayuda
  alias MapoWeb.ConfigLive.Cuenta
  alias MapoWeb.ConfigLive.Seguridad
  alias MapoWeb.Agente
  alias MapoWeb.UserAuth
  alias MapoWeb.Preferencias
  alias MapoWeb.ZonaSelector

  @apartados [
    {"cuenta", "Cuenta"},
    {"seguridad", "Seguridad"},
    {"apariencia", "Apariencia"},
    {"formato", "Cifras y fechas"},
    {"avisos", "Avisos"},
    {"uso", "Cuota y uso"},
    {"datos", "Datos y cuenta"},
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
      <h2>Foto</h2>
      <p class="secundario">
        Para que tu equipo vea quién está conectado a una sesión. Solo la ve quien comparte
        equipo contigo. Se recorta cuadrada y se reduce en tu navegador antes de subir, sin
        los datos de la foto original (como el lugar donde se tomó).
      </p>

      <div class="foto-perfil">
        <MapoWeb.Presentes.cara
          id={@current_scope.user.id}
          email={@current_scope.user.email}
          lapiz={1}
          foto={@foto}
          tamano="grande"
        />
        <div class="foto-acciones">
          <div id="foto-elegir" phx-hook="FotoPerfil" data-upload="foto">
            <label class="boton">
              {if @foto, do: "Cambiar foto", else: "Poner foto"}
              <input type="file" accept="image/*" class="sr-only" data-foto />
            </label>
          </div>
          <.button :if={@foto} type="button" phx-click="quitar_foto" class="boton">
            Quitar
          </.button>
        </div>
      </div>

      <form id="foto_form" phx-change="foto_validar" phx-submit="foto_validar">
        <.live_file_input upload={@uploads.foto} class="sr-only" tabindex="-1" />
      </form>
      <p :for={e <- errores_foto(@uploads.foto)} class="aviso">{error_foto(e)}</p>
    </div>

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

    <Seguridad.segundo_factor
      user={@current_scope.user}
      sudo?={@sudo?}
      totp_nuevo={@totp_nuevo}
      codigos={@codigos}
    />
    <Seguridad.passkeys
      user={@current_scope.user}
      sudo?={@sudo?}
      passkeys={@passkeys}
      editando={@passkey_editando}
    />
    <Seguridad.sesiones sesiones={@sesiones} token_actual={@token_actual} />
    <Seguridad.registro eventos={@eventos} />
    """
  end

  defp apartado(%{apartado: "apariencia"} = assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Tema</h2>
      <p class="secundario">
        Se guarda en este dispositivo, no en la cuenta: el botón de la esquina cambia lo mismo.
      </p>

      <div
        id="tema-opciones"
        class="config-opciones"
        phx-update="ignore"
        role="group"
        aria-label="Tema"
      >
        <button
          :for={
            {valor, texto} <- [{"sistema", "Como el sistema"}, {"light", "Claro"}, {"dark", "Oscuro"}]
          }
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

    <.form
      for={@pref_form}
      id="pref_accesibilidad"
      phx-change="preferencias"
      class="doc-seccion grid gap-4"
    >
      <h2>Accesibilidad</h2>
      <p class="secundario">
        Estas sí van con la cuenta: valen en cualquier dispositivo donde entres.
      </p>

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
        <span
          :for={v <- ~w(--f-movilidad --f-urbanismo --f-demografia --f-comercio --f-seguridad)}
          style={"--v: var(#{v})"}
        ></span>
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

  defp apartado(%{apartado: "avisos"} = assigns) do
    ~H"""
    <Cuenta.avisos form={@pref_form} />
    """
  end

  defp apartado(%{apartado: "uso"} = assigns) do
    ~H"""
    <Cuenta.uso resumen={@resumen} />
    """
  end

  defp apartado(%{apartado: "datos"} = assigns) do
    ~H"""
    <Cuenta.datos
      user={@current_scope.user}
      sudo?={@sudo?}
      que_pasa={@que_pasa}
      reportes={@reportes}
    />
    """
  end

  defp apartado(%{apartado: "ayuda"} = assigns) do
    ~H"""
    <Ayuda.preguntas />
    <Cuenta.reportar form={@reporte_form} fuentes={Ayuda.nombres_fuentes()} />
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
    antes = socket.assigns.current_scope.user.email

    socket =
      case Accounts.update_user_email(socket.assigns.current_scope.user, token) do
        {:ok, user} ->
          Seg.registrar(user, "correo", UserAuth.meta(socket), %{"antes" => antes})
          put_flash(socket, :info, "Correo cambiado con éxito.")

        {:error, _} ->
          put_flash(socket, :error, "El enlace para cambiar de correo no es válido o ya expiró.")
      end

    {:ok, push_navigate(socket, to: ~p"/configuracion/cuenta")}
  end

  def mount(_params, session, socket) do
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
       cortes: nil,
       meta: UserAuth.meta(socket),
       token_actual: session["user_token"],
       totp_nuevo: nil,
       codigos: nil,
       passkeys: [],
       passkey_reto: nil,
       passkey_editando: nil,
       sesiones: [],
       eventos: [],
       resumen: nil,
       que_pasa: nil,
       reportes: [],
       reporte_form: to_form(Reportes.change(), as: "reporte"),
       foto: Foto.versiones([user.id])[user.id]
     )
     |> allow_upload(:foto,
       accept: ~w(.jpg .jpeg),
       max_entries: 1,
       max_file_size: Foto.max_bytes(),
       auto_upload: true,
       progress: &foto_subida/3
     )
     |> assign_pref_form()}
  end

  # La foto la sube el hook FotoPerfil ya recortada y en JPEG; al terminar se
  # guarda y se avisa en el registro de la cuenta.
  defp foto_subida(:foto, entrada, socket) do
    if entrada.done? do
      user = socket.assigns.current_scope.user

      imagen =
        consume_uploaded_entry(socket, entrada, fn %{path: ruta} -> {:ok, File.read!(ruta)} end)

      case Foto.guardar(user.id, imagen) do
        {:ok, _} ->
          {:noreply,
           socket
           |> assign(foto: Foto.versiones([user.id])[user.id])
           |> put_flash(:info, "Foto guardada.")}

        {:error, motivo} when is_binary(motivo) ->
          {:noreply, put_flash(socket, :error, motivo)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "No se pudo guardar la foto.")}
      end
    else
      {:noreply, socket}
    end
  end

  defp errores_foto(subida) do
    Enum.uniq(upload_errors(subida) ++ Enum.flat_map(subida.entries, &upload_errors(subida, &1)))
  end

  defp error_foto(:too_large), do: "La foto pesa demasiado aun reducida; prueba con otra."
  defp error_foto(:not_accepted), do: "La foto tiene que ser una imagen."
  defp error_foto(:too_many_files), do: "Una sola foto."
  defp error_foto(_), do: "No se pudo subir la foto."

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

  defp cargar(socket, "seguridad"), do: cargar_seguridad(socket)

  defp cargar(socket, "uso"),
    do: assign(socket, resumen: Exportar.resumen(socket.assigns.current_scope))

  defp cargar(socket, "datos") do
    scope = socket.assigns.current_scope
    assign(socket, que_pasa: Baja.que_pasa(scope), reportes: Reportes.list_del_usuario(scope))
  end

  defp cargar(socket, _apartado), do: socket

  defp cargar_seguridad(socket) do
    scope = socket.assigns.current_scope

    assign(socket,
      passkeys: Passkeys.list(scope),
      sesiones: Seg.list_sesiones(scope),
      eventos: Seg.list_eventos(scope)
    )
  end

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
  def handle_event("foto_validar", _params, socket), do: {:noreply, socket}

  def handle_event("foto_ilegible", _params, socket),
    do:
      {:noreply,
       put_flash(
         socket,
         :error,
         "Tu navegador no pudo abrir esa imagen. Prueba con una JPEG o PNG."
       )}

  def handle_event("quitar_foto", _params, socket) do
    Foto.quitar(socket.assigns.current_scope.user.id)
    {:noreply, socket |> assign(foto: nil) |> put_flash(:info, "Foto quitada.")}
  end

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

  def handle_event("totp_empezar", _params, socket) do
    if sudo(socket),
      do: {:noreply, assign(socket, totp_nuevo: Seg.nuevo_secreto(), codigos: nil)},
      else: {:noreply, sin_sudo(socket)}
  end

  def handle_event("totp_cancelar", _params, socket),
    do: {:noreply, assign(socket, totp_nuevo: nil)}

  def handle_event("totp_activar", %{"totp" => %{"codigo" => codigo}}, socket) do
    with true <- sudo(socket),
         secreto when is_binary(secreto) <- socket.assigns.totp_nuevo,
         {:ok, user, codigos} <- Seg.activar_totp(socket.assigns.current_scope, secreto, codigo) do
      Seg.registrar(user, "totp_activado", socket.assigns.meta)

      {:noreply,
       socket
       |> con_usuario(user)
       |> assign(totp_nuevo: nil, codigos: codigos)
       |> cargar_seguridad()
       |> put_flash(:info, "Segundo factor activado. Guarda los códigos de recuperación.")}
    else
      false ->
        {:noreply, sin_sudo(socket)}

      nil ->
        {:noreply, socket}

      {:error, :codigo} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Ese código no coincide. Revisa la hora del teléfono e inténtalo con el siguiente."
         )}
    end
  end

  def handle_event("totp_desactivar", %{"totp" => %{"codigo" => codigo}}, socket) do
    with true <- sudo(socket),
         {:ok, user} <- Seg.desactivar_totp(socket.assigns.current_scope, codigo) do
      Seg.registrar(user, "totp_desactivado", socket.assigns.meta)

      {:noreply,
       socket
       |> con_usuario(user)
       |> assign(codigos: nil)
       |> cargar_seguridad()
       |> put_flash(:info, "Segundo factor desactivado.")}
    else
      false -> {:noreply, sin_sudo(socket)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Ese código no sirve.")}
    end
  end

  def handle_event("codigos_nuevos", _params, socket) do
    with true <- sudo(socket),
         true <- Seg.totp_activo?(socket.assigns.current_scope.user),
         {:ok, user, codigos} <- Seg.regenerar_codigos(socket.assigns.current_scope) do
      Seg.registrar(user, "codigos_nuevos", socket.assigns.meta)
      {:noreply, socket |> con_usuario(user) |> assign(codigos: codigos) |> cargar_seguridad()}
    else
      false -> {:noreply, sin_sudo(socket)}
      _ -> {:noreply, put_flash(socket, :error, "No se pudieron generar.")}
    end
  end

  def handle_event("ocultar_codigos", _params, socket),
    do: {:noreply, assign(socket, codigos: nil)}

  # Passkeys: el JS pide el reto (con respuesta), crea la llave en el dispositivo
  # y manda lo que regresó. El reto se queda aquí, en el proceso.
  def handle_event("passkey_empezar", _params, socket) do
    if sudo(socket) do
      {reto, user, opciones} = Passkeys.reto_registro(socket.assigns.current_scope)

      {:reply, %{opciones: opciones}, socket |> con_usuario(user) |> assign(passkey_reto: reto)}
    else
      {:reply, %{}, sin_sudo(socket)}
    end
  end

  def handle_event("passkey_crear", params, socket) do
    user = socket.assigns.current_scope.user
    nombre = Agente.resumir(socket.assigns.meta[:agente])

    with true <- sudo(socket),
         %Wax.Challenge{} = reto <- socket.assigns.passkey_reto,
         {:ok, pk} <- Passkeys.registrar(user, reto, params, nombre) do
      Seg.registrar(user, "passkey_agregada", socket.assigns.meta, %{"nombre" => pk.nombre})

      {:noreply,
       socket
       |> assign(passkey_reto: nil, passkey_editando: pk.id)
       |> cargar_seguridad()
       |> put_flash(:info, "Passkey agregada. Ponle un nombre que la distinga.")}
    else
      false ->
        {:noreply, sin_sudo(socket)}

      error ->
        {:noreply, socket |> assign(passkey_reto: nil) |> put_flash(:error, error_passkey(error))}
    end
  end

  def handle_event("passkey_fallo", %{"motivo" => motivo}, socket) do
    {:noreply,
     socket
     |> assign(passkey_reto: nil)
     |> put_flash(:error, error_passkey({:navegador, motivo}))}
  end

  def handle_event("passkey_editar", %{"id" => id}, socket) do
    case Integer.parse(to_string(id)) do
      {n, ""} -> {:noreply, assign(socket, passkey_editando: n)}
      _ -> {:noreply, socket}
    end
  end

  def handle_event("passkey_renombrar", %{"passkey" => %{"id" => id, "nombre" => nombre}}, socket) do
    case Passkeys.renombrar(socket.assigns.current_scope, id, nombre) do
      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "El nombre va de 1 a 60 caracteres.")}

      _ ->
        {:noreply, socket |> assign(passkey_editando: nil) |> cargar_seguridad()}
    end
  end

  def handle_event("passkey_quitar", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope

    with true <- sudo(socket),
         {:ok, pk} <- Passkeys.quitar(scope, id) do
      Seg.registrar(scope.user, "passkey_quitada", socket.assigns.meta, %{"nombre" => pk.nombre})
      {:noreply, socket |> cargar_seguridad() |> put_flash(:info, "Passkey quitada.")}
    else
      false -> {:noreply, sin_sudo(socket)}
      _ -> {:noreply, cargar_seguridad(socket)}
    end
  end

  def handle_event("cerrar_sesion", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope
    actual = Enum.find(socket.assigns.sesiones, &(&1.token == socket.assigns.token_actual))

    with {id, ""} <- Integer.parse(id),
         false <- actual && actual.id == id,
         [_ | _] = tokens <- Seg.cerrar_sesion(scope, id) do
      UserAuth.disconnect_sessions(tokens)
      Seg.registrar(scope.user, "sesion_cerrada", socket.assigns.meta)
      {:noreply, socket |> cargar_seguridad() |> put_flash(:info, "Sesión cerrada.")}
    else
      _ -> {:noreply, cargar_seguridad(socket)}
    end
  end

  def handle_event("cerrar_demas", _params, socket) do
    scope = socket.assigns.current_scope

    case socket.assigns.token_actual && Seg.cerrar_demas(scope, socket.assigns.token_actual) do
      [_ | _] = tokens ->
        UserAuth.disconnect_sessions(tokens)

        Seg.registrar(scope.user, "sesiones_cerradas", socket.assigns.meta, %{
          "cuantas" => length(tokens)
        })

        {:noreply,
         socket |> cargar_seguridad() |> put_flash(:info, "Se cerraron las demás sesiones.")}

      _ ->
        {:noreply, cargar_seguridad(socket)}
    end
  end

  def handle_event("reportar", %{"reporte" => params}, socket) do
    case Reportes.crear(socket.assigns.current_scope, params) do
      {:ok, _reporte} ->
        {:noreply,
         socket
         |> assign(reporte_form: to_form(Reportes.change(), as: "reporte"))
         |> put_flash(:info, "Gracias: el reporte quedó guardado. Lo ves en Datos y cuenta.")}

      {:error, :limite} ->
        {:noreply,
         put_flash(socket, :error, "Ya van diez reportes hoy. Mañana se pueden mandar más.")}

      {:error, changeset} ->
        {:noreply, assign(socket, reporte_form: to_form(changeset, as: "reporte"))}
    end
  end

  def handle_event("baja_programar", %{"baja" => %{"correo" => correo}}, socket) do
    scope = socket.assigns.current_scope

    cond do
      not sudo(socket) ->
        {:noreply, sin_sudo(socket)}

      String.downcase(String.trim(correo)) != String.downcase(scope.user.email) ->
        {:noreply, put_flash(socket, :error, "El correo no coincide con el de tu cuenta.")}

      true ->
        {:ok, user} = Baja.programar(scope)
        Seg.registrar(user, "baja_programada", socket.assigns.meta)

        {:noreply,
         socket
         |> con_usuario(user)
         |> put_flash(
           :info,
           "Tu cuenta se borrará en #{Baja.dias()} días. Puedes cancelarlo aquí mismo."
         )}
    end
  end

  def handle_event("baja_cancelar", _params, socket) do
    {:ok, user} = Baja.cancelar(socket.assigns.current_scope)
    Seg.registrar(user, "baja_cancelada", socket.assigns.meta)

    {:noreply,
     socket
     |> con_usuario(user)
     |> cargar("datos")
     |> put_flash(:info, "Listo: tu cuenta ya no se borrará.")}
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
       put_flash(
         socket,
         :info,
         "Se envió un enlace de confirmación a la nueva dirección de correo."
       )}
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

  defp error_passkey({:error, :limite}),
    do: "Ya tienes #{Passkeys.max()} passkeys, el máximo. Quita una para agregar otra."

  defp error_passkey({:error, :repetida}), do: "Esa passkey ya estaba agregada."
  defp error_passkey({:navegador, "NotAllowedError"}), do: "Se canceló o pasó el tiempo."

  defp error_passkey({:navegador, "InvalidStateError"}),
    do: "Este dispositivo ya tiene una passkey de tu cuenta."

  defp error_passkey({:navegador, "SecurityError"}),
    do: "Las passkeys solo sirven en #{Passkeys.rp_id()}."

  defp error_passkey(_), do: "No se pudo agregar la passkey. Vuelve a intentarlo."

  # El modo sudo se vence con la página abierta: se revisa otra vez al guardar.
  defp sudo(socket), do: Accounts.sudo_mode?(socket.assigns.current_scope.user, @sudo_minutos)

  defp sin_sudo(socket) do
    socket
    |> assign(sudo?: false)
    |> put_flash(
      :error,
      "Pasaron más de 10 minutos desde que entraste: vuelve a entrar para cambiarlo."
    )
  end

  defp con_usuario(socket, user) do
    scope = socket.assigns.current_scope
    # Lo virtual (authenticated_at, para el modo sudo) viene de la sesión, no de la base.
    assign(socket,
      current_scope: %{scope | user: %{user | authenticated_at: scope.user.authenticated_at}}
    )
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
          "fechas" => p.fechas,
          "aviso_entrada" => to_string(p.aviso_entrada),
          "aviso_sesiones" => to_string(p.aviso_sesiones)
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

  defp titulo(clave),
    do: Enum.find_value(@apartados, "Configuración", fn {c, t} -> c == clave && t end)
end
