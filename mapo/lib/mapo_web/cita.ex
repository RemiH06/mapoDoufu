defmodule MapoWeb.Cita do
  @moduledoc """
  Cómo citar lo que se ve en Mapo (docs/producto/citar.md). La fuente original
  va primero: Mapo no se atribuye el dato, solo dice que lo procesó, con qué
  versión de la tabla y con qué enlace se reconstruye la vista.

  Cada referencia es de un catálogo cerrado. Un año o una liga que no se pudo
  comprobar no se inventa: el año queda "s. f." y la liga se omite.
  """
  use Phoenix.Component

  @referencias MapoWeb.Cita.Referencias.todas()

  @meses ~w(enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre)

  @doc "Las claves del catálogo."
  def fuentes, do: Map.keys(@referencias)

  @doc "Quién publica una fuente del catálogo, o `nil`."
  def autor(fuente), do: @referencias[fuente] && @referencias[fuente].autor

  @doc """
  Fecha de hoy en el centro de México (UTC−6, sin horario de verano desde
  2022). Sin base de zonas horarias: no hace falta para un día.
  """
  def hoy, do: DateTime.utc_now() |> DateTime.add(-6 * 3600) |> DateTime.to_date()

  @doc """
  Enlace absoluto a una ruta de Mapo, para que la cita sirva fuera de la app.
  """
  def enlace(ruta), do: MapoWeb.Endpoint.url() <> ruta

  @doc """
  Arma la cita de una fuente del catálogo. Opciones:

    * `:que`: lo que se ve en Mapo ("Viviendas rentadas por municipio, Jalisco").
    * `:datos`: fecha o periodo de los datos, si la fuente no lo dice en el título.
    * `:version`: versión de la tabla en Mapo o fecha en que se cargó.
    * `:enlace`: enlace permanente a la vista.
    * `:hoy`: fecha de consulta (por omisión, `hoy/0`).

  Regresa `%{clave, titulo, corta, apa, bibtex}`; `nil` si la fuente no está en el
  catálogo.
  """
  def armar(fuente, opts \\ [])

  # Una fuente que no cabe en el catálogo cerrado porque cambia por renglón (cada
  # GTFS tiene su productor y su página): la arma quien la conoce, con las mismas
  # llaves que una referencia del catálogo. Sin `anio`, la referencia es "s. f.".
  def armar(%{clave: _, autor: _, titulo: _} = ref, opts),
    do: armar_ref(Map.merge(%{anio: nil, url: nil, autor_largo: ref.autor}, ref), Map.new(opts))

  def armar(fuente, opts) do
    case @referencias[fuente] do
      nil -> nil
      ref -> armar(ref, opts)
    end
  end

  @licencias %{
    "CC-BY-4.0" => "CC BY 4.0",
    "CC-BY-SA-4.0" => "CC BY-SA 4.0",
    "ODC-BY-1.0" => "ODC-BY 1.0",
    "ODbL-1.0" => "ODbL 1.0"
  }

  @doc """
  Cita de un GTFS como lo manda mapo_core (`transporte_feeds`): su productor es
  el autor, su página de origen la liga y su licencia va en el título tal como
  la declara (o "sin licencia declarada").
  """
  def gtfs(feed, opts \\ []) do
    licencia = @licencias[feed["licencia"]] || "sin licencia declarada"

    armar(
      %{
        clave: "gtfs_" <> String.replace(feed["feed"] || "", ~r/[^a-z0-9]/, "_"),
        autor: feed["productor"],
        titulo: "GTFS de transporte público: #{feed["titulo"]} (#{licencia})",
        url: feed["pagina"]
      },
      opts
    )
  end

  defp armar_ref(ref, opts) do
    hoy = opts[:hoy] || hoy()
    anio = ref.anio || "s. f."

    procesado =
      [
        "Procesado por Mapo",
        opts[:que] && ": #{opts[:que]}",
        opts[:version] && "; #{opts[:version]}"
      ]
      |> Enum.reject(&(&1 in [nil, false]))
      |> Enum.join()

    apa =
      [
        "#{ref.autor}. (#{anio}). #{ref.titulo} [Conjunto de datos].",
        ref.url && ref.url,
        opts[:datos] && "Datos de #{opts[:datos]}.",
        procesado <> ".",
        consulta(hoy, opts[:enlace])
      ]
      |> Enum.reject(&(&1 in [nil, false]))
      |> Enum.join(" ")

    nota =
      [
        opts[:datos] && "Datos de #{opts[:datos]}.",
        procesado <> ".",
        ref.url && "Fuente original: #{ref.url}."
      ]
      |> Enum.reject(&(&1 in [nil, false]))
      |> Enum.join(" ")

    clave = "#{ref.clave}_mapo_#{Calendar.strftime(hoy, "%Y%m%d")}"

    campos =
      [
        {"author", "{#{tex(ref.autor_largo)}}"},
        {"title", "{#{tex(ref.titulo)}}"},
        {"year", if(ref.anio, do: ref.anio, else: "s. f.")},
        {"note", tex(nota)},
        opts[:enlace] && {"url", opts[:enlace]},
        {"urldate", Date.to_iso8601(hoy)}
      ]
      |> Enum.reject(&(&1 in [nil, false]))
      |> Enum.map_join(",\n", fn {k, v} -> "  #{k} = {#{v}}" end)

    # Para el pie de un mapa completo (sesión 29l): quién, qué, de cuándo y
    # qué versión, sin la fecha de consulta ni el enlace (van una sola vez).
    corta =
      [
        "#{ref.autor} (#{anio}). #{ref.titulo}.",
        opts[:datos] && "Datos de #{opts[:datos]}.",
        opts[:version] && "#{mayuscula(opts[:version])}."
      ]
      |> Enum.reject(&(&1 in [nil, false]))
      |> Enum.join(" ")

    %{
      clave: clave,
      titulo: ref.titulo,
      corta: corta,
      apa: apa,
      bibtex: "@misc{#{clave},\n#{campos}\n}"
    }
  end

  defp mayuscula(<<c::utf8, resto::binary>>), do: String.upcase(<<c::utf8>>) <> resto

  defp consulta(hoy, nil), do: "Consultado el #{fecha_larga(hoy)}."
  defp consulta(hoy, enlace), do: "Consultado el #{fecha_larga(hoy)} en #{enlace}"

  @doc "Fecha como se escribe: \"29 de noviembre de 2026\"."
  def fecha_larga(%Date{day: d, month: m, year: a}),
    do: "#{d} de #{Enum.at(@meses, m - 1)} de #{a}"

  # Lo que LaTeX lee como orden. El texto viene de este catálogo y de los
  # catálogos de Mapo, pero un nombre de municipio o un filtro escrito pueden
  # traer cualquier cosa.
  defp tex(texto) do
    String.replace(texto, ~r/[\\{}&%$#_^~]/, fn
      "\\" -> "\\textbackslash{}"
      "^" -> "\\^{}"
      "~" -> "\\~{}"
      c -> "\\" <> c
    end)
  end

  @doc """
  Bloque "Cómo citar": una o varias referencias con su texto tipo APA y su
  BibTeX, cada una con botón de copiar, y el enlace permanente.
  """
  attr :id, :string, required: true
  attr :citas, :list, required: true
  attr :enlace, :string, default: nil

  def como_citar(assigns) do
    ~H"""
    <%!-- Al abrirse, el foco va al primer "Copiar": la cita queda a la vista
         aunque la cinta tenga que desplazarse, y sirve con teclado. --%>
    <div id={@id} class="cita" phx-mounted={Phoenix.LiveView.JS.focus_first()}>
      <p class="cita-aviso">
        Cita primero la fuente original: Mapo solo la procesó.
      </p>
      <div :for={{c, i} <- Enum.with_index(@citas)} class="cita-ref">
        <p :if={length(@citas) > 1} class="cita-de">{c.titulo}</p>
        <pre id={"#{@id}-apa-#{i}"} class="cita-texto">{c.apa}</pre>
        <div class="cita-botones">
          <button
            type="button"
            id={"#{@id}-copiar-apa-#{i}"}
            class="enlace"
            phx-hook=".Copiar"
            data-de={"#{@id}-apa-#{i}"}
          >
            Copiar
          </button>
          <button
            type="button"
            id={"#{@id}-copiar-bib-#{i}"}
            class="enlace"
            phx-hook=".Copiar"
            data-de={"#{@id}-bib-#{i}"}
          >
            Copiar BibTeX
          </button>
        </div>
        <details class="cita-bib" phx-mounted={Phoenix.LiveView.JS.ignore_attributes(["open"])}>
          <summary>BibTeX</summary>
          <pre id={"#{@id}-bib-#{i}"} class="cita-texto">{c.bibtex}</pre>
        </details>
      </div>
      <p :if={@enlace} class="cita-enlace">
        <span class="etiqueta">Enlace permanente</span>
        <a href={@enlace} id={"#{@id}-enlace"} class="enlace">{@enlace}</a>
        <button
          type="button"
          id={"#{@id}-copiar-enlace"}
          class="enlace"
          phx-hook=".Copiar"
          data-de={"#{@id}-enlace"}
        >
          Copiar
        </button>
      </p>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Copiar">
      export default {
        mounted() {
          const original = this.el.textContent
          this.el.addEventListener("click", () => {
            const origen = document.getElementById(this.el.dataset.de)
            if (!origen) return
            const texto = origen.textContent.trim()
            const aviso = ok => {
              this.el.textContent = ok ? "Copiado" : "Selecciónalo y cópialo"
              setTimeout(() => { this.el.textContent = original }, 1600)
            }
            if (navigator.clipboard) {
              navigator.clipboard.writeText(texto).then(() => aviso(true), () => aviso(false))
            } else {
              aviso(false)
            }
          })
        }
      }
    </script>
    """
  end
end
