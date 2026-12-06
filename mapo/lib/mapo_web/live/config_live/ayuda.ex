defmodule MapoWeb.ConfigLive.Ayuda do
  @moduledoc """
  El apartado "Ayuda y fuentes" de la configuración: preguntas frecuentes, la
  fecha en que se cargó cada fuente citable (la misma que lleva su cita,
  `/fuentes/carga` de mapo_core) y la licencia del código y de los datos.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras, only: [fecha: 1]

  @docs "https://github.com/RemiH06/mapoDoufu/blob/master/docs/"

  # Las tablas citables de mapo_core (TABLAS_CITABLES en rutas/fuentes.py), con el
  # nombre de su fuente y su documento. El año del dato va en el nombre; la
  # fecha de abajo es cuándo se cargó en Mapo.
  @fuentes [
    {"municipios", "Marco Geoestadístico (INEGI)", "fuentes/geo-censo.md"},
    {"censo", "Censo de Población y Vivienda 2020 (INEGI)", "fuentes/geo-censo.md"},
    {"denue", "DENUE, negocios (INEGI)", "fuentes/denue.md"},
    {"ce2024", "Censos Económicos 2024 (INEGI)", "fuentes/censos-economicos.md"},
    {"imss", "Empleo formal (IMSS)", "fuentes/imss.md"},
    {"eic2025", "Encuesta Intercensal 2025, vivienda (INEGI)", "fuentes/eic2025.md"},
    {"envi", "ENVI 2020, vivienda por estado (INEGI)", "fuentes/envi.md"},
    {"sniiv", "Créditos y subsidios a la vivienda (SNIIV)", "fuentes/sniiv.md"},
    {"shf", "Índice de precios de la vivienda (SHF)", "fuentes/shf.md"},
    {"precio", "Precio de vivienda estimado por AGEB (Mapo)", "producto/precio-estimado.md"},
    {"rezago", "Rezago social por AGEB 2020 (CONEVAL)", "fuentes/rezago-social.md"},
    {"marginacion", "Marginación urbana por AGEB 2020 (CONAPO)", "fuentes/marginacion-urbana.md"},
    {"efipem", "Finanzas públicas municipales (INEGI)", "fuentes/efipem.md"},
    {"cngmd", "Censo Nacional de Gobiernos Municipales 2025 (INEGI)", "fuentes/cngmd.md"}
  ]

  @doc "Los nombres de las fuentes, para el formulario de reporte."
  def nombres_fuentes, do: Enum.map(@fuentes, &elem(&1, 1))

  @doc """
  `[{nombre, enlace al documento, fecha o nil}]`, con `carga` = la función que
  pregunta la fecha de una tabla (MapoCore.carga/1). Las 14 a la vez.
  """
  def cargar_cortes(carga) do
    @fuentes
    |> Task.async_stream(fn {tabla, _, _} -> carga.(tabla) end,
      timeout: 15_000,
      on_timeout: :kill_task
    )
    |> Enum.zip(@fuentes)
    |> Enum.map(fn
      {{:ok, fecha}, {_, nombre, doc}} -> {nombre, @docs <> doc, fecha}
      {_, {_, nombre, doc}} -> {nombre, @docs <> doc, nil}
    end)
  end

  def preguntas(assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Preguntas frecuentes</h2>

      <details class="config-pregunta">
        <summary>¿Por qué Mapo no da una calificación de cada zona?</summary>
        <p>
          Porque un puntaje esconde qué pesó más y deja la decisión en una fórmula. Cada
          vista enseña cada dato por separado, con su fuente, y "buscar similares" dice en
          qué se parece y en qué difiere cada zona, variable por variable. La decisión es de tu equipo.
        </p>
      </details>

      <details class="config-pregunta">
        <summary>¿Por qué a veces dice "sin dato"?</summary>
        <p>
          Porque la fuente no lo tiene para esa zona (el INEGI reserva cifras de AGEB con
          pocas viviendas, por ejemplo) o porque no aplica. Mapo no rellena con promedios ni
          con ceros: si falta, lo dice, y si lo estima, dice cómo y con qué margen.
        </p>
      </details>

      <details class="config-pregunta">
        <summary>¿Qué tan actuales son los datos?</summary>
        <p>
          Cada fuente tiene su año y su fecha de carga en Mapo; están abajo y en la cita de
          cada documento. Una cifra del Censo 2020 sigue siendo de 2020 aunque se haya cargado este mes.
        </p>
      </details>

      <details class="config-pregunta">
        <summary>¿Cómo cito un mapa o una cifra?</summary>
        <p>
          En /mapa y /riesgos, "Cómo citar" da la fuente original primero, en APA y BibTeX, y
          un enlace permanente que guarda la zona y las capas.
        </p>
      </details>

      <details class="config-pregunta">
        <summary>¿Quién ve lo que hago en un equipo?</summary>
        <p>
          Las marcas, notas, sesiones y datos propios de un equipo los ven solo sus miembros.
          Lo que consultas en las vistas no se guarda, salvo la zona en la que operas si la guardas.
        </p>
      </details>

      <details class="config-pregunta">
        <summary>Encontré un dato que no cuadra, ¿qué hago?</summary>
        <p>
          Revisa primero el documento de la fuente (abajo): varios errores conocidos de las
          fuentes ya están ahí, con lo que hace Mapo con ellos. Si no está, repórtalo con el
          formulario de aquí abajo, con la zona y la cifra.
        </p>
      </details>
    </div>
    """
  end

  attr :cortes, :any, required: true

  def cortes(assigns) do
    ~H"""
    <div class="doc-seccion" id="cortes">
      <h2>Fuentes y fecha de carga</h2>
      <p class="secundario">
        La fecha es cuándo se cargó cada fuente en Mapo, la misma que va en su cita. Las
        tablas por estado dicen la de la carga más reciente.
      </p>

      <p :if={@cortes in [nil, :cargando]} class="secundario" role="status">
        Consultando las fechas...
      </p>
      <p :if={@cortes == []} class="nota">
        No se pudieron consultar las fechas. Inténtalo en un momento.
      </p>

      <ul :if={is_list(@cortes) and @cortes != []} class="lista-doc">
        <li :for={{nombre, enlace, cargada} <- @cortes} class="lista-fila">
          <a href={enlace} rel="noopener" target="_blank">{nombre}</a>
          <span class="lista-fin secundario">
            {if cargada, do: fecha(cargada), else: "sin cargar"}
          </span>
        </li>
      </ul>
    </div>
    """
  end

  def licencia(assigns) do
    ~H"""
    <div class="doc-seccion">
      <h2>Privacidad y licencia</h2>
      <p>
        Qué se guarda de tu cuenta, quién lo ve y cómo pedir tus datos: el <.link href={
          ~p"/privacidad"
        }>aviso de privacidad</.link>.
      </p>
      <p>
        El código de Mapo es público con la <a
          href="https://github.com/RemiH06/mapoDoufu/blob/master/LICENSE"
          rel="noopener"
          target="_blank"
        >
          Business Source License 1.1
        </a>: libre para uso personal, académico, de investigación o sin fines de lucro;
        ofrecerlo como servicio de paga necesita licencia comercial. Cada versión pasa a
        AGPL 3.0 cuatro años después de publicarse.
      </p>
      <p>
        Los datos son de sus productores y conservan su licencia (las de INEGI, CONEVAL, IMSS
        y las demás, en el documento de cada fuente). El mapa base sale de datos de
        OpenStreetMap, con licencia ODbL: © colaboradores de OpenStreetMap.
      </p>
    </div>
    """
  end
end
