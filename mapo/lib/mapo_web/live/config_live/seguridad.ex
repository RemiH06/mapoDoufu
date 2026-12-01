defmodule MapoWeb.ConfigLive.Seguridad do
  @moduledoc """
  Lo que pinta el apartado "Seguridad" de la configuración además de la
  contraseña: segundo factor, sesiones abiertas y registro de actividad (29j).
  Los eventos los atiende MapoWeb.ConfigLive.Index.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras, only: [fecha: 1, fecha_hora: 1]

  alias Mapo.Accounts.{Passkeys, Seguridad}
  alias MapoWeb.Agente

  attr :user, :map, required: true
  attr :sudo?, :boolean, required: true
  attr :totp_nuevo, :any, required: true
  attr :codigos, :any, required: true

  def segundo_factor(assigns) do
    assigns = assign(assigns, :activo?, Seguridad.totp_activo?(assigns.user))

    ~H"""
    <div class="doc-seccion" id="segundo-factor">
      <h2>Segundo factor</h2>

      <%= cond do %>
        <% @codigos -> %>
          <p>
            <b>Códigos de recuperación.</b>
            Guárdalos fuera del teléfono (impresos o en tu gestor de contraseñas): cada uno
            sirve una vez para entrar si pierdes la app. Es la única vez que se muestran.
          </p>
          <ol class="config-codigos" id="codigos-recuperacion">
            <li :for={c <- @codigos}>{c}</li>
          </ol>
          <div class="doc-botones">
            <.button phx-click="ocultar_codigos">Ya los guardé</.button>
          </div>
        <% @activo? -> %>
          <p>
            Activo desde el {fecha(@user.totp_desde)}: al entrar, además de la contraseña o el
            enlace, se pide el código de tu app. Te quedan <b>{length(@user.codigos_recuperacion)}</b>
            códigos de recuperación.
          </p>
          <p :if={!@sudo?} class="nota">
            Para cambiarlo hay que confirmar que eres tú.
            <.link href={~p"/users/log-in?#{[volver: "seguridad"]}"}>Volver a entrar</.link>
          </p>
          <div :if={@sudo?} class="grid gap-3">
            <div class="doc-botones">
              <.button
                phx-click="codigos_nuevos"
                data-confirm="Los códigos que tienes dejarán de servir. ¿Generar otros diez?"
              >
                Generar códigos nuevos
              </.button>
            </div>
            <.form
              for={%{}}
              as={:totp}
              id="totp_desactivar"
              phx-submit="totp_desactivar"
              class="agregar"
            >
              <.input
                name="totp[codigo]"
                value=""
                label="Código de la app o de recuperación"
                autocomplete="one-time-code"
                required
              />
              <.button class="boton borrar">Desactivar</.button>
            </.form>
          </div>
        <% @totp_nuevo -> %>
          <ol class="config-pasos">
            <li>
              Abre una app de autenticación (Aegis, FreeOTP, 2FAS, Google Authenticator o la de
              tu gestor de contraseñas) y escanea el código:
              <div class="config-qr">{Phoenix.HTML.raw(qr(@user, @totp_nuevo))}</div>
              O escribe la clave a mano:
              <code class="config-clave">{Seguridad.secreto_legible(@totp_nuevo)}</code>
            </li>
            <li>
              <.form for={%{}} as={:totp} id="totp_activar" phx-submit="totp_activar" class="agregar">
                <.input
                  name="totp[codigo]"
                  value=""
                  label="Escribe el código de 6 cifras que muestra"
                  inputmode="numeric"
                  autocomplete="one-time-code"
                  required
                />
                <.button variant="primary">Activar</.button>
              </.form>
            </li>
          </ol>
          <.button phx-click="totp_cancelar" class="boton chico-doc">Cancelar</.button>
        <% true -> %>
          <p>
            Además de la contraseña o el enlace al correo, pide un código de una app del
            teléfono al entrar. Si alguien consigue tu contraseña o entra a tu correo, no le basta.
          </p>
          <p :if={!@sudo?} class="nota">
            Para activarlo hay que confirmar que eres tú.
            <.link href={~p"/users/log-in?#{[volver: "seguridad"]}"}>Volver a entrar</.link>
          </p>
          <div :if={@sudo?} class="doc-botones">
            <.button phx-click="totp_empezar" variant="primary">Activar segundo factor</.button>
          </div>
      <% end %>
    </div>
    """
  end

  # El SVG lo arma EQRCode con la dirección otpauth: no lleva nada del usuario
  # que no sea su correo, ya escapado en la dirección.
  defp qr(user, secreto), do: user |> Seguridad.uri(secreto) |> Seguridad.qr_svg()

  attr :user, :map, required: true
  attr :sudo?, :boolean, required: true
  attr :passkeys, :list, required: true
  attr :editando, :any, required: true

  def passkeys(assigns) do
    assigns =
      assign(assigns,
        max: Passkeys.max(),
        rp_id: Passkeys.rp_id(),
        totp?: Seguridad.totp_activo?(assigns.user)
      )

    ~H"""
    <div class="doc-seccion" id="passkeys" phx-hook="PasskeyNueva">
      <h2>Passkeys</h2>
      <p>
        Entra con la huella, la cara o el PIN de tu dispositivo, sin escribir el correo ni la
        contraseña. Tu dispositivo guarda la llave secreta; Mapo solo guarda una llave pública
        que sirve para comprobar firmas, no para hacerlas. Sirven en <b>{@rp_id}</b>; la
        contraseña y el enlace al correo siguen sirviendo.
      </p>
      <p :if={@totp? and @passkeys != []} class="secundario">
        Al entrar con passkey no se pide el código de la app: la passkey ya comprueba tu
        dispositivo y a ti.
      </p>

      <ul :if={@passkeys != []} class="lista-doc" id="lista-passkeys">
        <li :for={pk <- @passkeys} id={"passkey-#{pk.id}"} class="lista-fila">
          <%= if @editando == pk.id do %>
            <.form
              for={%{"nombre" => pk.nombre}}
              as={:passkey}
              id={"passkey-nombre-#{pk.id}"}
              phx-submit="passkey_renombrar"
              class="agregar"
            >
              <input type="hidden" name="passkey[id]" value={pk.id} />
              <.input
                name="passkey[nombre]"
                value={pk.nombre}
                label="Nombre"
                maxlength="60"
                required
              />
              <.button variant="primary">Guardar</.button>
            </.form>
          <% else %>
            <span>
              {pk.nombre}
              <span class="secundario">
                · agregada el {fecha(pk.inserted_at)} · {if pk.usada_en,
                  do: "usada el #{fecha_hora(pk.usada_en)}",
                  else: "sin usar"}
              </span>
            </span>
            <span class="lista-fin">
              <.button phx-click="passkey_editar" phx-value-id={pk.id} class="boton chico-doc">
                Renombrar
              </.button>
              <.button
                :if={@sudo?}
                phx-click="passkey_quitar"
                phx-value-id={pk.id}
                data-confirm={"¿Quitar la passkey #{pk.nombre}? Desde ese dispositivo ya no se podrá entrar con ella."}
                class="boton chico-doc borrar"
              >
                Quitar
              </.button>
            </span>
          <% end %>
        </li>
      </ul>

      <p :if={!@sudo?} class="nota">
        Para agregar o quitar una hay que confirmar que eres tú.
        <.link href={~p"/users/log-in?#{[volver: "seguridad"]}"}>Volver a entrar</.link>
      </p>
      <div :if={@sudo? and length(@passkeys) < @max} class="doc-botones">
        <.button type="button" variant="primary" data-passkey-agregar>Agregar passkey</.button>
      </div>
      <p :if={length(@passkeys) >= @max} class="secundario">
        Ya tienes {@max}, el máximo. Quita una para agregar otra.
      </p>
      <p data-passkey-sin-soporte class="nota" hidden>
        Este navegador no maneja passkeys.
      </p>
    </div>
    """
  end

  attr :sesiones, :list, required: true
  attr :token_actual, :any, required: true

  def sesiones(assigns) do
    ~H"""
    <div class="doc-seccion" id="sesiones-abiertas">
      <h2>Sesiones abiertas</h2>
      <p class="secundario">
        Cada navegador donde entraste en los últimos 14 días. La IP es aproximada y el
        navegador lo dice él mismo: sirven para reconocer una sesión, no para probar quién fue.
      </p>

      <ul class="lista-doc">
        <li :for={t <- @sesiones} class="lista-fila">
          <span>
            {Agente.resumir(t.agente)}
            <span class="secundario">
              · {t.ip || "IP sin registrar"} · desde el {fecha_hora(t.inserted_at)}
            </span>
          </span>
          <span class="lista-fin">
            <span :if={t.token == @token_actual} class="sello-rol dueno">Esta</span>
            <.button
              :if={t.token != @token_actual}
              phx-click="cerrar_sesion"
              phx-value-id={t.id}
              class="boton chico-doc borrar"
            >
              Cerrar
            </.button>
          </span>
        </li>
      </ul>

      <div :if={length(@sesiones) > 1} class="doc-botones">
        <.button phx-click="cerrar_demas" data-confirm="¿Cerrar todas las sesiones menos esta?">
          Cerrar las demás
        </.button>
      </div>
    </div>
    """
  end

  attr :eventos, :list, required: true

  def registro(assigns) do
    ~H"""
    <div class="doc-seccion" id="registro-actividad">
      <h2>Registro de actividad</h2>
      <p class="secundario">
        Los últimos 50 movimientos de la cuenta. Se borran a los {Seguridad.dias_eventos()} días.
      </p>

      <p :if={@eventos == []} class="secundario">Todavía no hay nada.</p>

      <ul :if={@eventos != []} class="lista-doc config-registro">
        <li :for={e <- @eventos} class={["lista-fila", alerta?(e) && "alerta"]}>
          <span>
            {texto(e)}
            <span :if={e.ip || e.agente} class="secundario">
              · {Agente.resumir(e.agente)}{if e.ip, do: ", #{e.ip}"}
            </span>
          </span>
          <span class="lista-fin secundario">{fecha_hora(e.inserted_at)}</span>
        </li>
      </ul>
    </div>
    """
  end

  defp alerta?(%{tipo: t}), do: t in ~w(entrada_fallida segundo_paso_fallido)

  @doc "Qué pasó, en una línea."
  def texto(%{tipo: "entrada", detalle: d}) do
    con =
      case d["con"] do
        "enlace" -> "con enlace al correo"
        "passkey" -> "con passkey (#{d["passkey"]})"
        _ -> "con contraseña"
      end

    segundo =
      case d["segundo"] do
        "totp" -> " y código de la app"
        "recuperacion" -> " y código de recuperación"
        "passkey" -> " y passkey (#{d["passkey"]})"
        _ -> ""
      end

    "Entró #{con}#{segundo}"
  end

  def texto(%{tipo: "codigo_usado", detalle: d}),
    do: "Usó un código de recuperación (quedan #{d["quedan"]})"

  def texto(%{tipo: "sesiones_cerradas", detalle: d}),
    do: "Cerró las demás sesiones (#{d["cuantas"]})"

  def texto(%{tipo: "entrada_fallida"}), do: "Intento de entrar con contraseña equivocada"
  def texto(%{tipo: "segundo_paso_fallido"}), do: "Código equivocado en el segundo paso"
  def texto(%{tipo: "salida"}), do: "Salió"
  def texto(%{tipo: "contrasena"}), do: "Cambió la contraseña"
  def texto(%{tipo: "correo"}), do: "Cambió el correo"
  def texto(%{tipo: "totp_activado"}), do: "Activó el segundo factor"
  def texto(%{tipo: "totp_desactivado"}), do: "Desactivó el segundo factor"
  def texto(%{tipo: "codigos_nuevos"}), do: "Generó códigos de recuperación nuevos"
  def texto(%{tipo: "sesion_cerrada"}), do: "Cerró otra sesión"
  def texto(%{tipo: "passkey_agregada", detalle: d}), do: "Agregó una passkey (#{d["nombre"]})"
  def texto(%{tipo: "passkey_quitada", detalle: d}), do: "Quitó una passkey (#{d["nombre"]})"
  def texto(%{tipo: "baja_programada"}), do: "Pidió borrar la cuenta"
  def texto(%{tipo: "baja_cancelada"}), do: "Canceló el borrado de la cuenta"
  def texto(%{tipo: t}), do: t

  # Lo que pinta el apartado: passkeys, sesiones abiertas y registro.
  def cargar_seguridad(socket) do
    scope = socket.assigns.current_scope

    assign(socket,
      passkeys: Passkeys.list(scope),
      sesiones: Seguridad.list_sesiones(scope),
      eventos: Seguridad.list_eventos(scope)
    )
  end
end
