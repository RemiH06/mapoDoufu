defmodule MapoWeb.ConfigLive.Cuenta do
  @moduledoc """
  Los apartados "Avisos", "Cuota y uso" y "Datos y cuenta" de la configuración
  (sesión 29j). Los eventos los atiende MapoWeb.ConfigLive.Index.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras, only: [cifra: 1, cifra: 2, fecha: 1, fecha_hora: 1]

  alias Mapo.Accounts.Baja
  alias Mapo.Capas

  attr :form, Phoenix.HTML.Form, required: true

  def avisos(assigns) do
    ~H"""
    <.form for={@form} id="pref_avisos" phx-change="preferencias" class="doc-seccion grid gap-4">
      <p>
        Siempre llega un correo cuando cambia la contraseña o el correo, cuando se activa o
        se desactiva el segundo factor, cuando se generan códigos de recuperación y cuando se
        pide o se cancela borrar la cuenta. Esos no se apagan: son para que te enteres si no fuiste tú.
      </p>

      <fieldset class="config-campo">
        <legend>Entradas desde un navegador nuevo</legend>
        <.casilla
          field={@form[:aviso_entrada]}
          texto="Avísame cuando se entre a mi cuenta desde un navegador que no se había usado en 90 días"
        />
      </fieldset>

      <fieldset class="config-campo">
        <legend>Equipos</legend>
        <.casilla
          field={@form[:aviso_sesiones]}
          texto="Avísame cuando alguien abra una sesión en uno de mis equipos"
        />
      </fieldset>

      <p class="secundario">
        Las invitaciones a un equipo llegan siempre al correo invitado, tenga cuenta o no.
      </p>
    </.form>
    """
  end

  attr :field, Phoenix.HTML.FormField, required: true
  attr :texto, :string, required: true

  defp casilla(assigns) do
    ~H"""
    <input type="hidden" name={@field.name} value="false" />
    <label class="config-radio">
      <input
        type="checkbox"
        name={@field.name}
        value="true"
        checked={to_string(@field.value) == "true"}
      />
      <span>{@texto}</span>
    </label>
    """
  end

  attr :resumen, :any, required: true

  def uso(assigns) do
    assigns =
      assign(assigns,
        max_equipo: Capas.max_bytes_equipo(),
        max_archivo: Capas.max_bytes_archivo()
      )

    ~H"""
    <div :if={@resumen} class="doc-seccion">
      <h2>Datos propios</h2>
      <p class="secundario">
        La cuota es por equipo: {megas(@max_equipo)} entre todos sus archivos, y {megas(@max_archivo)} por archivo.
      </p>

      <p :if={@resumen.equipos == []} class="secundario">Todavía no estás en ningún equipo.</p>

      <ul :if={@resumen.equipos != []} class="lista-doc">
        <li :for={e <- @resumen.equipos} class="lista-fila config-uso">
          <span>{e.nombre}</span>
          <span class="lista-fin">
            <span class="config-barra-uso" aria-hidden="true">
              <span style={"width: #{min(100, e.bytes * 100 / @max_equipo)}%"}></span>
            </span>
            <span class="num">{megas(e.bytes)} de {megas(@max_equipo)}</span>
          </span>
        </li>
      </ul>
    </div>

    <div :if={@resumen} class="doc-seccion">
      <h2>Lo tuyo</h2>
      <ul class="lista-doc">
        <li class="lista-fila">
          <span>Marcas que pusiste</span><span class="lista-fin num">{cifra(@resumen.marcas)}</span>
        </li>
        <li class="lista-fila">
          <span>Notas de perfil</span><span class="lista-fin num">{cifra(@resumen.notas)}</span>
        </li>
        <li class="lista-fila">
          <span>Capas que subiste</span><span class="lista-fin num">{cifra(@resumen.capas)}</span>
        </li>
        <li class="lista-fila">
          <span>Mapas guardados</span><span class="lista-fin num">{cifra(@resumen.mapas)}</span>
        </li>
      </ul>
    </div>

    <div class="doc-seccion">
      <h2>Topes por hora</h2>
      <p class="secundario">
        Las consultas pesadas (perfil, riesgos, servicios, lectura de archivos, cruces y
        distancias) tienen un tope por hora por cuenta, para que una sola no deje sin
        servicio a las demás. Si lo alcanzas, la vista lo dice; basta con esperar.
      </p>
    </div>
    """
  end

  defp megas(bytes), do: "#{cifra(bytes / 1_048_576, 1)} MB"

  attr :user, :map, required: true
  attr :sudo?, :boolean, required: true
  attr :que_pasa, :any, required: true
  attr :reportes, :list, required: true

  def datos(assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Descargar mis datos</h2>
      <p>
        Un archivo JSON con lo que Mapo guarda de tu cuenta: correo, preferencias, equipos y
        rol, tus marcas (con su geometría) y notas, las capas que subiste (sin sus renglones),
        tus mapas guardados, tus sesiones abiertas, el registro de actividad y tus reportes de datos. No lleva la
        contraseña ni el segundo factor.
      </p>
      <div class="doc-botones">
        <.button href={~p"/configuracion/exportar"} download>Descargar JSON</.button>
      </div>
    </div>

    <div :if={@reportes != []} class="doc-seccion">
      <h2>Mis reportes de datos</h2>
      <ul class="lista-doc">
        <li :for={r <- @reportes} class="lista-fila">
          <span>{r.fuente}<span :if={r.zona} class="secundario"> · {r.zona}</span></span>
          <span class="lista-fin secundario">
            {MapoWeb.ReportesLive.Index.nombre_estado(r.estado)} · {fecha(r.inserted_at)}
          </span>
        </li>
      </ul>
    </div>

    <div class="doc-seccion" id="borrar-cuenta">
      <h2>Borrar la cuenta</h2>

      <%= if @user.eliminar_en do %>
        <p class="nota">Tu cuenta se borrará el {fecha_hora(@user.eliminar_en)}.</p>
        <p>Hasta entonces todo funciona igual. Si cambias de opinión:</p>
        <div class="doc-botones">
          <.button phx-click="baja_cancelar" variant="primary">No borrar mi cuenta</.button>
        </div>
      <% else %>
        <p>
          Se borra {Baja.dias()} días después de pedirlo; mientras tanto puedes cancelarlo. Al
          borrarse se van tu cuenta, tus marcas, tus notas, tus mapas guardados, tu registro y tu lugar en cada
          equipo. Las capas que subiste se quedan con su equipo. Antes de pedirlo puedes
          descargar tus datos.
        </p>

        <div :if={@que_pasa} class="grid gap-2">
          <p :for={nombre <- @que_pasa.se_borran} class="aviso">
            El equipo <b>{nombre}</b>
            se borrará completo, con sus sesiones y datos: eres la única persona en él.
          </p>
          <p :for={{nombre, correo} <- @que_pasa.cambian}>
            En <b>{nombre}</b> quedará como titular <b>{correo}</b>.
          </p>
        </div>

        <p :if={!@sudo?} class="nota">
          Para pedirlo hay que confirmar que eres tú.
          <.link href={~p"/users/log-in?#{[volver: "datos"]}"}>Volver a entrar</.link>
        </p>

        <.form
          :if={@sudo?}
          for={%{}}
          as={:baja}
          id="baja_form"
          phx-submit="baja_programar"
          class="grid gap-3"
        >
          <.input
            name="baja[correo]"
            value=""
            type="email"
            label={"Escribe tu correo (#{@user.email}) para confirmar"}
            autocomplete="off"
            required
          />
          <div class="doc-botones">
            <.button class="boton borrar">Borrar mi cuenta en {Baja.dias()} días</.button>
          </div>
        </.form>
      <% end %>
    </div>
    """
  end

  attr :form, Phoenix.HTML.Form, required: true
  attr :fuentes, :list, required: true

  def reportar(assigns) do
    ~H"""
    <div class="doc-seccion" id="reportar">
      <h2>Reportar un dato que no cuadra</h2>
      <p class="secundario">
        Antes, revisa el documento de la fuente (abajo): varios errores conocidos ya están
        ahí, con lo que hace Mapo con ellos. El reporte le llega a quien administra Mapo.
      </p>

      <.form for={@form} id="reporte_form" phx-submit="reportar" class="grid gap-3">
        <.input
          field={@form[:fuente]}
          type="select"
          label="Fuente"
          options={@fuentes ++ ["Otra o no sé"]}
          prompt="Elige una"
          required
        />
        <.input
          field={@form[:zona]}
          type="text"
          label="Zona (municipio, AGEB, CP o enlace a la vista)"
        />
        <.input
          field={@form[:descripcion]}
          type="textarea"
          label="Qué dice Mapo y qué debería decir, y de dónde lo sabes"
          required
        />
        <div class="doc-botones">
          <.button phx-disable-with="Mandando...">Mandar reporte</.button>
        </div>
      </.form>
    </div>
    """
  end
end
