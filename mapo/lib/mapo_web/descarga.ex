defmodule MapoWeb.Descarga do
  @moduledoc """
  El diálogo "Descargar" (docs/producto/mapa-completo.md y descargas.md) de
  `/mapa`, `/riesgos`, `/accesibilidad` y `/logistica`: todo lo arma el hook
  Lamina en el navegador; LiveView no lo toca (phx-update="ignore"). Cada vista
  responde el evento `lamina` con lo que el plano no sabe (lugar, fecha, enlace,
  fuentes) y se abre con cualquier botón `[data-abrir-lamina]`.
  """

  use Phoenix.Component

  attr :plano, :string, required: true, doc: "id del contenedor del plano"

  attr :vacio, :string,
    default: "No hay acetatos con datos puestos. Pon alguno desde la charola y vuelve aquí."

  attr :titulo_datos, :string, default: "Acetatos"

  attr :explotada, :boolean,
    default: false,
    doc: "ofrece la vista explotada (una hoja por acetato); solo en planos con acetatos"

  attr :ayuda_datos, :string,
    default:
      "Lo que está puesto en el plano, en la zona elegida, tal como se dibujó: cada valor con su fuente, sin combinar."

  def dialogo(assigns) do
    assigns =
      assign(assigns,
        titulares: [
          "IBM Plex Sans Condensed",
          "IBM Plex Sans",
          "Barlow Condensed",
          "Barlow",
          "Special Elite",
          "Architects Daughter",
          "Caveat",
          "IBM Plex Mono"
        ],
        formatos: [
          {"csv", "CSV", "Tablas para Excel, R o pandas; la geometría en WKT."},
          {"xlsx", "Excel", "Una hoja por acetato y una de fuentes."},
          {"gpkg", "GeoPackage", "Un solo archivo con todas las capas, para QGIS o ArcGIS."},
          {"geojson", "GeoJSON", "Para la web y casi cualquier SIG."},
          {"shp", "Shapefile", "El formato de siempre de ArcGIS, en un zip."},
          {"parquet", "GeoParquet", "Para DuckDB, pandas o R con arrow."},
          {"sql", "SQL", "CREATE TABLE e INSERT para PostGIS."},
          {"tsv", "TSV", "Como CSV, separado por tabuladores."}
        ]
      )

    ~H"""
    <div id="lamina" phx-hook="Lamina" phx-update="ignore" data-plano={@plano}>
      <dialog class="completo" aria-labelledby="completo-titulo">
        <div class="completo-cabeza">
          <h2 id="completo-titulo">Descargar</h2>
          <div class="completo-pestanas" role="tablist" aria-label="Qué descargar">
            <button
              type="button"
              role="tab"
              id="pestana-mapa"
              aria-controls="panel-mapa"
              aria-selected="true"
              data-pestana="mapa"
            >
              Mapa
            </button>
            <button
              type="button"
              role="tab"
              id="pestana-datos"
              aria-controls="panel-datos"
              aria-selected="false"
              tabindex="-1"
              data-pestana="datos"
            >
              Datos
            </button>
          </div>
          <button type="button" class="completo-cerrar" data-cerrar aria-label="Cerrar">
            <span aria-hidden="true">×</span>
          </button>
        </div>
        <div id="panel-mapa" role="tabpanel" aria-labelledby="pestana-mapa" class="completo-caja">
          <form class="completo-form" data-form-mapa>
            <fieldset class="completo-grupo">
              <legend>Hoja</legend>
              <label class="completo-campo">
                <span class="etiqueta">Tamaño</span>
                <select name="tamano" class="cinta-control">
                  <option value="carta">Carta</option>
                  <option value="a4">A4</option>
                  <option value="tabloide">Tabloide</option>
                  <option value="social">1080 x 1350 (redes)</option>
                </select>
              </label>
              <fieldset class="completo-segmentos" data-orientacion>
                <legend class="etiqueta">Orientación</legend>
                <label><input type="radio" name="orientacion" value="vertical" checked /> Vertical</label>
                <label><input type="radio" name="orientacion" value="horizontal" /> Horizontal</label>
              </fieldset>
            </fieldset>

            <fieldset class="completo-grupo">
              <legend>Textos</legend>
              <label class="completo-campo">
                <span class="etiqueta">Título</span>
                <input name="titulo" maxlength="120" class="cinta-control" autocomplete="off" />
              </label>
              <label class="completo-campo">
                <span class="etiqueta">Bajada</span>
                <textarea
                  name="bajada"
                  rows="2"
                  maxlength="400"
                  class="cinta-control"
                  placeholder="Opcional: qué muestra el mapa"
                ></textarea>
              </label>
              <label class="completo-campo">
                <span class="etiqueta">Elaboró</span>
                <input
                  name="autor"
                  maxlength="120"
                  class="cinta-control"
                  placeholder="Tu nombre o el de tu equipo"
                  autocomplete="off"
                />
              </label>
              <label class="completo-campo">
                <span class="etiqueta">Notas de método</span>
                <textarea
                  name="notas"
                  rows="2"
                  maxlength="600"
                  class="cinta-control"
                  placeholder="Opcional: se suman a las de cada acetato"
                ></textarea>
              </label>
            </fieldset>

            <fieldset class="completo-grupo">
              <legend>Estilo</legend>
              <fieldset class="completo-segmentos">
                <legend class="sr-only">Estilo de la hoja</legend>
                <label><input type="radio" name="modo" value="tecnico" checked /> Técnico</label>
                <label><input type="radio" name="modo" value="infografia" /> Infografía</label>
              </fieldset>
              <.vista :if={@explotada} />
              <div class="completo-infografia" data-infografia hidden>
                <label class="completo-campo">
                  <span class="etiqueta">Letra del título</span>
                  <select name="tipografia" class="cinta-control">
                    <option :for={t <- @titulares} value={t}>{t}</option>
                  </select>
                </label>
                <label class="completo-campo">
                  <span class="etiqueta">Color del equipo</span>
                  <input type="color" name="color" value="#b3301c" class="completo-color" />
                </label>
                <div class="completo-campo completo-ancho">
                  <label for="lamina-logo" class="etiqueta">Logo (PNG o JPEG, hasta 2 MB)</label>
                  <input id="lamina-logo" type="file" name="logo" accept="image/png,image/jpeg" />
                  <button type="button" class="enlace" data-quitar-logo hidden>Quitar el logo</button>
                  <p class="completo-ayuda">No se sube: se queda en este navegador.</p>
                </div>
              </div>
            </fieldset>
          </form>

          <div class="completo-derecha">
            <div class="completo-area">
              <p class="completo-ayuda">
                <b>Área:</b> arrastra y acerca el mapa dentro de la hoja.
              </p>
              <div class="completo-area-botones">
                <button type="button" class="boton chico" data-encuadre="pantalla">
                  Como en la pantalla
                </button>
                <button type="button" class="boton chico" data-encuadre="zona">Toda la zona</button>
              </div>
            </div>

            <figure class="completo-previa">
              <div class="completo-lienzo">
                <div class="completo-vivo" data-vivo></div>
                <div class="completo-hoja" data-hoja role="img" aria-label="Vista previa de la hoja">
                </div>
              </div>
            </figure>

            <div class="completo-pie">
              <p class="completo-estado" role="status" aria-live="polite" data-estado></p>
              <div class="completo-botones">
                <span class="etiqueta">Descargar como</span>
                <button type="button" class="boton primario" data-formato="png">PNG</button>
                <button type="button" class="boton" data-formato="pdf">PDF</button>
                <button type="button" class="boton" data-formato="svg">SVG</button>
              </div>
            </div>
          </div>
        </div>

        <div
          id="panel-datos"
          role="tabpanel"
          aria-labelledby="pestana-datos"
          class="completo-datos"
          hidden
        >
          <section class="completo-grupo">
            <h3>{@titulo_datos}</h3>
            <p class="completo-ayuda">{@ayuda_datos}</p>
            <ul class="completo-lista" data-lista-datos></ul>
            <.oculto vacio={@vacio} />
          </section>

          <fieldset class="completo-grupo">
            <legend>Formato</legend>
            <div class="completo-formatos">
              <label :for={{{clave, nombre, que}, i} <- Enum.with_index(@formatos)}>
                <input type="radio" name="formato_datos" value={clave} checked={i == 0} />
                <span><b>{nombre}</b> {que}</span>
              </label>
            </div>
            <p class="completo-ayuda">
              Coordenadas en grados (WGS 84). Las fuentes de cada tabla van dentro del archivo: en LEEME.txt, en la hoja o en la tabla "fuentes".
            </p>
          </fieldset>

          <div class="completo-pie">
            <p class="completo-estado" role="status" aria-live="polite" data-estado-datos></p>
            <div class="completo-botones">
              <button type="button" class="boton primario" data-bajar-datos>Descargar datos</button>
            </div>
          </div>
        </div>
      </dialog>
    </div>
    """
  end

  # Lo oculto de una tabla ligada no se baja si no se pide (docs/producto/tablas.md).
  defp oculto(assigns) do
    ~H"""
    <label class="completo-oculto" data-incluir-oculto hidden>
      <input type="checkbox" name="incluir_oculto" autocomplete="off" />
      <span>Incluir lo oculto (<span data-ocultas></span>)</span>
    </label>
    <p class="completo-ayuda" data-sin-datos hidden>{@vacio}</p>
    """
  end

  # En planta o explotada (docs/producto/mapa-completo.md, "Vista explotada").
  defp vista(assigns) do
    ~H"""
    <fieldset class="completo-segmentos">
      <legend class="sr-only">Cómo se ve el plano</legend>
      <label><input type="radio" name="vista" value="planta" checked /> En planta</label>
      <label><input type="radio" name="vista" value="explotada" /> Explotada</label>
    </fieldset>
    <p class="completo-ayuda">
      Explotada: cada acetato en una hoja aparte, apiladas sobre el mapa base.
    </p>
    """
  end
end
