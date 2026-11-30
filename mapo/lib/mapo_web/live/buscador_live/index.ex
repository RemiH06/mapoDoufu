defmodule MapoWeb.BuscadorLive.Index do
  use MapoWeb, :live_view

  import MapoWeb.Cifras

  alias Mapo.MapoCore
  alias MapoWeb.Escala
  alias MapoWeb.Leyenda
  alias MapoWeb.ZonaSelector

  # Modo buscador (docs/producto/buscador.md): una pregunta en español común
  # se vuelve una plantilla con huecos, y la plantilla se resuelve con la misma
  # lógica del modo técnico. Las dos entradas llevan a lo mismo: escribir la
  # pregunta (mapo_core la interpreta, sin modelo de lenguaje) o llenar la
  # plantilla a mano. Qué huecos lleva cada intención lo dice mapo_core en su
  # catálogo; aquí solo se dibujan.
  #
  # El plano es el mismo hook de /mapa (MapaTecnico): recibe las mismas capas
  # y pinta con la piel del enfoque de la respuesta. Antes de la respuesta no
  # se ve: la pantalla es solo la pregunta (salvo cuando la pregunta pide un
  # punto en el plano). La pregunta va en la URL (`?q=`) para poder
  # compartirla, y si se entiende completa se resuelve sin más clics.

  @vacia %{
    "intencion" => nil,
    "rubro" => nil,
    "sector" => nil,
    "municipios" => [],
    "minutos" => nil,
    "edad" => nil,
    "solo_publicos" => false,
    "lat" => nil,
    "lon" => nil
  }

  # La capa de más arriba de cada respuesta pone la piel de la mesa.
  @piel %{
    "donde_poner" => "comercio",
    "cuantos" => "comercio",
    "cuantos_cerca" => "movilidad",
    "donde_contratar" => "demografia"
  }

  @capas ~w(puntos coropleta voronoi isocrona zonas focos)

  # Sin mínimo ni minutos, mapo_core arranca en la mediana de cada uno. Por
  # omisión, lejos de la competencia; el patrón del rubro dice si se agrupa.
  @criterios %{
    "indicador" => "pobtot",
    "minimo" => nil,
    "minutos" => nil,
    "orden" => "indicador",
    "sentido" => "lejos"
  }

  @ejemplos [
    "¿Dónde pongo una florería en Zapopan?",
    "¿Cuántos supermercados hay en Guadalajara y Tlaquepaque?",
    "¿Cuántas farmacias hay a 10 minutos de aquí?",
    "¿Dónde busco gente de 18 a 24 años en Zapopan?",
    "¿Cómo es Tlaquepaque?"
  ]

  @impl true
  def render(assigns) do
    assigns = assign(assigns, ejemplos: @ejemplos)

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="buscador" full_width?={true}>
      <:membrete>
        <%!-- La zona común (docs/producto/zona.md), solo por municipio: las
        cifras, el IMSS y la ENOE del buscador van por municipio. --%>
        <div class="ubicacion ubicacion-buscador">
          <.live_component
            module={ZonaSelector}
            id="zona"
            zona={@zona}
            scope={@current_scope}
            etiqueta="Dónde"
            dibujar?={false}
            tipos={~w(estado municipio metropoli)}
            placeholder="Estado, municipio o metrópoli"
          />
        </div>
      </:membrete>

      <div
        id="mapa-tecnico"
        phx-hook="MapaTecnico"
        phx-update="ignore"
        data-margen
        class="plano-gl flex-1 min-h-0 w-full"
      >
      </div>

      <section
        id="pregunta"
        class={["pregunta pegado", @resultado && "resuelta", sin_plano?(assigns) && "sin-plano"]}
        aria-labelledby="pregunta-titulo"
      >
        <h1 id="pregunta-titulo">Pregúntale al plano</h1>

        <.form
          for={%{}}
          as={:pregunta}
          id="pregunta_form"
          phx-change="escribir"
          phx-submit="entender"
          class="pregunta-texto"
        >
          <div id="caja-pregunta" class="caja-pregunta" phx-hook=".Sugerencias">
            <input
              id="pregunta-texto"
              type="text"
              name="pregunta[texto]"
              value={@texto}
              maxlength="300"
              placeholder="¿Dónde pongo una florería en Zapopan?"
              aria-label="Pregunta"
              class="campo"
              autocomplete="off"
              phx-debounce="120"
              role="combobox"
              aria-autocomplete="list"
              aria-controls="sugerencias"
              aria-expanded={to_string(@sugerencias != [])}
            />
            <ul
              :if={@sugerencias != []}
              id="sugerencias"
              role="listbox"
              aria-label="Sugerencias"
              class="sugerencias"
              phx-remove={
                JS.hide(transition: {"sugerencias-salida", "", "sugerencias-fuera"}, time: 180)
              }
            >
              <li
                :for={{s, i} <- Enum.with_index(@sugerencias)}
                id={"sugerencia-#{i}"}
                role="option"
                aria-selected="false"
                data-texto={s["texto"]}
              >
                <span class="previo">{previo(s)}</span><b>{s["completa"]}</b>
                <span :if={pista?(s)} class="pista">{s["nombre"]}</span> <em>{s["tipo"]}</em>
              </li>
            </ul>
          </div>
          <button class="boton primario" phx-disable-with="Leyendo...">Preguntar</button>
        </.form>

        <button
          :if={@resultado}
          type="button"
          class="editar-plantilla"
          phx-click={JS.toggle_class("abierta", to: "#pregunta")}
        >
          Editar la plantilla
        </button>

        <p :if={@catalogo == nil} class="aviso">
          mapo_core no responde: no se pueden armar las plantillas ahorita.
        </p>

        <.form
          :if={@catalogo}
          for={%{}}
          as={:plantilla}
          id="plantilla_form"
          phx-change="editar"
          phx-submit="resolver"
          class="plantilla"
        >
          <label class="tipo-pregunta">
            <span class="etiqueta">Tipo de pregunta</span>
            <select
              name="plantilla[intencion]"
              class={["hueco", is_nil(@plantilla["intencion"]) && "vacio"]}
            >
              <option value="">elige una</option>
              {Phoenix.HTML.Form.options_for_select(
                Enum.map(@catalogo["intenciones"], &{&1["nombre"], &1["intencion"]}),
                @plantilla["intencion"]
              )}
            </select>
          </label>

          <p :if={@plantilla["intencion"]} class="frase">
            <.frase
              intencion={@plantilla["intencion"]}
              plantilla={@plantilla}
              catalogo={@catalogo}
              municipios={@municipios}
            />
          </p>

          <label
            :if={@plantilla["intencion"] in ["donde_poner", "cuantos", "cuantos_cerca"]}
            class="publicos"
          >
            <input type="hidden" name="plantilla[solo_publicos]" value="false" />
            <input
              type="checkbox"
              name="plantilla[solo_publicos]"
              value="true"
              checked={@plantilla["solo_publicos"]}
            /> Solo del sector público
          </label>

          <div class="plantilla-pie">
            <button
              class="boton primario"
              disabled={huecos_vacios(@plantilla, @catalogo) != []}
              phx-disable-with="Resolviendo..."
            >
              Resolver
            </button>

            <span :if={@plantilla["intencion"] && huecos_vacios(@plantilla, @catalogo) != []}>
              Falta: {Enum.map_join(huecos_vacios(@plantilla, @catalogo), ", ", &nombre_hueco/1)}.
            </span>
          </div>
        </.form>

        <ul :if={@avisos != []} class="avisos">
          <li :for={aviso <- @avisos}>{aviso}</li>
        </ul>

        <p :if={@reconocidos != []} class="reconocidos">
          Entendí:
          <span :for={r <- @reconocidos} class="recorte">
            {r["nombre"]} <em>{tipo(r["tipo"])}</em>
          </span>
        </p>

        <div :if={is_nil(@plantilla["intencion"]) and @escrito == ""} class="ejemplos">
          <span>Por ejemplo:</span>
          <.link :for={e <- @ejemplos} patch={~p"/buscador?#{[q: e]}"}>{e}</.link>
        </div>
        <MapoWeb.MenuRubros.menu
          :if={@catalogo}
          id="menu-rubros"
          catalogo={@catalogo}
          evento="elegir_que"
        />
      </section>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".Sugerencias">
        // Flechas para recorrer las sugerencias, Enter o Tab para tomar la
        // marcada (sin marcada, Enter pregunta). Tomarla completa el texto
        // en el navegador: LiveView no toca el valor de una caja con foco.
        export default {
          mounted() {
            this.caja = this.el.querySelector("input")
            this.activa = -1
            this.caja.addEventListener("keydown", e => {
              const ops = this.opciones()
              if (!ops.length) return
              if (e.key === "ArrowDown" || e.key === "ArrowUp") {
                e.preventDefault()
                const n = ops.length
                this.activa = e.key === "ArrowDown"
                  ? (this.activa + 1 >= n ? -1 : this.activa + 1)
                  : (this.activa - 1 < -1 ? n - 1 : this.activa - 1)
                this.marcar()
              } else if ((e.key === "Enter" || e.key === "Tab") && this.activa >= 0) {
                e.preventDefault()
                this.tomar(ops[this.activa])
              } else if (e.key === "Escape") {
                this.el.querySelector(".sugerencias")?.setAttribute("hidden", "")
                this.caja.setAttribute("aria-expanded", "false")
              }
            })
            // mousedown y no click: así la caja no pierde el foco.
            this.el.addEventListener("mousedown", e => {
              const op = e.target.closest("[role=option]")
              if (op) { e.preventDefault(); this.tomar(op) }
            })
          },
          updated() {
            this.activa = -1
            this.marcar()
          },
          opciones() {
            const lista = this.el.querySelector(".sugerencias:not([hidden])")
            return lista ? [...lista.querySelectorAll("[role=option]")] : []
          },
          marcar() {
            this.opciones().forEach((op, i) => op.setAttribute("aria-selected", String(i === this.activa)))
            const op = this.opciones()[this.activa]
            if (op) this.caja.setAttribute("aria-activedescendant", op.id)
            else this.caja.removeAttribute("aria-activedescendant")
          },
          tomar(op) {
            const texto = op.dataset.texto
            this.caja.value = texto.endsWith(" ") ? texto : texto + " "
            this.caja.setSelectionRange(this.caja.value.length, this.caja.value.length)
            this.caja.dispatchEvent(new Event("input", {bubbles: true}))
          }
        }
      </script>

      <p :if={@resolviendo} class="consultando aviso-plano pegado">
        Resolviendo con las fuentes, tarda unos segundos.
      </p>

      <.respuesta
        :if={@resultado}
        resultado={@resultado}
        escala={@escala}
        catalogo={@catalogo}
        zonas={@zonas}
        zonas_error={@zonas_error}
        criterios={@criterios}
        zona_vista={@zona_vista}
        patron={@patron}
        patron_error={@patron_error}
      />
    </Layouts.app>
    """
  end

  attr :intencion, :string, required: true
  attr :plantilla, :map, required: true
  attr :catalogo, :map, required: true
  attr :municipios, :list, required: true

  defp frase(%{intencion: "donde_poner"} = assigns) do
    ~H"""
    ¿Dónde poner <.que plantilla={@plantilla} catalogo={@catalogo} /> en
    <.lugares plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  defp frase(%{intencion: "cuantos"} = assigns) do
    ~H"""
    ¿Cuántos negocios de <.que plantilla={@plantilla} catalogo={@catalogo} /> hay en
    <.lugares plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  defp frase(%{intencion: "cuantos_cerca"} = assigns) do
    ~H"""
    ¿Cuántos negocios de <.que plantilla={@plantilla} catalogo={@catalogo} /> hay a
    <input
      type="number"
      name="plantilla[minutos]"
      value={@plantilla["minutos"]}
      min="1"
      phx-debounce="400"
      aria-label="Minutos"
      class={["hueco corto", is_nil(@plantilla["minutos"]) && "vacio"]}
    /> minutos en auto de
    <%= if @plantilla["lat"] do %>
      <span class="hueco lleno">
        {cifra(@plantilla["lat"], 4)}, {cifra(@plantilla["lon"], 4)}
      </span>?
    <% else %>
      <span class="hueco vacio">un punto: clic en el plano</span>?
    <% end %>
    <button type="button" phx-click="usar_ubicacion" class="enlace">Usar mi ubicación</button>
    """
  end

  defp frase(%{intencion: "donde_contratar"} = assigns) do
    ~H"""
    ¿Dónde busco gente de
    <select
      name="plantilla[edad]"
      aria-label="Edad"
      class={["hueco", is_nil(@plantilla["edad"]) && "vacio"]}
    >
      <option value="">qué edad</option>
      {Phoenix.HTML.Form.options_for_select(
        Enum.map(@catalogo["edades"], &{&1["nombre"], &1["edad"]}),
        @plantilla["edad"]
      )}
    </select>
    en <.lugares plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  defp frase(%{intencion: "perfil"} = assigns) do
    ~H"""
    ¿Cómo es <select
      name="plantilla[municipio]"
      aria-label="Municipio"
      class={["hueco", length(@plantilla["municipios"]) != 1 && "vacio"]}
    >
      <option value="">qué municipio</option>
      {Phoenix.HTML.Form.options_for_select(@municipios, List.first(@plantilla["municipios"]))}
    </select>?
    """
  end

  attr :plantilla, :map, required: true
  attr :catalogo, :map, required: true

  # Abre el menú de rubros (`menu_rubros`), que vive fuera de la plantilla.
  defp que(assigns) do
    ~H"""
    <button
      type="button"
      id="hueco-rubro"
      popovertarget="menu-rubros"
      aria-haspopup="dialog"
      aria-label={"Rubro o sector: #{nombre_que(@plantilla, @catalogo) || "sin elegir"}"}
      class={["hueco", is_nil(@plantilla["rubro"] || @plantilla["sector"]) && "vacio"]}
    >
      {nombre_que(@plantilla, @catalogo) || "qué rubro"}
    </button>
    """
  end

  attr :plantilla, :map, required: true
  attr :municipios, :list, required: true

  defp lugares(assigns) do
    ~H"""
    <span :for={cve <- @plantilla["municipios"]} class="recorte">
      <input type="hidden" name="plantilla[municipios][]" value={cve} /> {nombre_de(@municipios, cve)}
      <button
        type="button"
        phx-click="quitar_municipio"
        phx-value-cve={cve}
        aria-label={"Quitar #{nombre_de(@municipios, cve)}"}
      >
        ×
      </button>
    </span>

    <select
      name="plantilla[agregar]"
      aria-label="Agregar municipio"
      class={["hueco", @plantilla["municipios"] == [] && "vacio"]}
    >
      <option value="" selected>
        {if @plantilla["municipios"] == [], do: "qué municipios", else: "+ municipio"}
      </option>
      {Phoenix.HTML.Form.options_for_select(
        Enum.reject(@municipios, fn {_, cve} -> cve in @plantilla["municipios"] end),
        nil
      )}
    </select>
    """
  end

  attr :resultado, :map, required: true
  attr :escala, :map, default: nil
  attr :catalogo, :map, required: true
  attr :zonas, :map, default: nil
  attr :zonas_error, :string, default: nil
  attr :criterios, :map, required: true
  attr :zona_vista, :map, default: nil
  attr :patron, :map, default: nil
  attr :patron_error, :string, default: nil

  defp respuesta(assigns) do
    ~H"""
    <section
      id="respuesta"
      class="respuesta pegado"
      data-piel={piel(@resultado["intencion"])}
      aria-labelledby="respuesta-titulo"
    >
      <div class="respuesta-cabeza">
        <h2 id="respuesta-titulo">{@resultado["cifras"]["que"]}</h2>
        <%!-- Solo en celular: el papel abre bajo para dejar ver el plano. --%>
        <button
          type="button"
          class="agrandar"
          aria-controls="respuesta"
          aria-expanded="false"
          phx-click={
            JS.toggle_class("alta", to: "#respuesta")
            |> JS.toggle_attribute({"aria-expanded", "true", "false"})
          }
        >
          <span class="ver-mas">Ver todo</span><span class="ver-menos">Ver el plano</span>
        </button>
      </div>

      <%= case @resultado["intencion"] do %>
        <% "cuantos_cerca" -> %>
          <p class="grande num">{cifra(@resultado["cifras"]["total_negocios"])}</p>

          <p>
            {unidad(@resultado["cifras"])} a {@resultado["cifras"]["minutos"]} minutos en auto, {metodo(
              @resultado["cifras"]["metodo"]
            )}.
          </p>
        <% "donde_contratar" -> %>
          <table class="cifras">
            <thead>
              <tr>
                <th>Municipio</th>

                <th class="num">Personas</th>
              </tr>
            </thead>

            <tbody>
              <tr :for={m <- @resultado["cifras"]["municipios"]}>
                <td>{m["nombre"]}</td>

                <td class="num">{dato(m["poblacion"])}</td>
              </tr>
            </tbody>
          </table>

          <p :if={@resultado["cifras"]["laboral"]}>
            Desocupación del estado:
            <b class="num">{cifra(@resultado["cifras"]["laboral"]["tasa_desocupacion"], 2)} %</b>
            (ENOE {@resultado["cifras"]["laboral"]["anio"]}, {trimestre(
              @resultado["cifras"]["laboral"]["trimestre"]
            )}).
          </p>
        <% intencion -> %>
          <table class="cifras">
            <thead>
              <tr>
                <th>Municipio</th>

                <th class="num">{String.capitalize(unidad(@resultado["cifras"]))}</th>

                <th :if={intencion == "donde_poner"} class="num">Población</th>

                <th :if={intencion == "donde_poner"} class="num">
                  Hab. por {singular(@resultado["cifras"])}
                </th>
              </tr>
            </thead>

            <tbody>
              <tr :for={m <- @resultado["cifras"]["municipios"]}>
                <td>{m["nombre"]}</td>

                <td class="num">{cifra(m["negocios"])}</td>

                <td :if={intencion == "donde_poner"} class="num">{dato(m["poblacion"])}</td>

                <td :if={intencion == "donde_poner"} class="num">
                  {dato(m["habitantes_por_negocio"])}
                </td>
              </tr>
            </tbody>

            <tfoot :if={length(@resultado["cifras"]["municipios"]) > 1}>
              <tr>
                <td>Juntos</td>

                <td class="num">{cifra(@resultado["cifras"]["total_negocios"])}</td>

                <td :if={intencion == "donde_poner"} class="num">
                  {dato(@resultado["cifras"]["total_poblacion"])}
                </td>

                <td :if={intencion == "donde_poner"} class="num">
                  {dato(@resultado["cifras"]["habitantes_por_negocio"])}
                </td>
              </tr>
            </tfoot>
          </table>

          <.empleo_formal
            :if={@resultado["cifras"]["empleo_formal"]}
            empleo={@resultado["cifras"]["empleo_formal"]}
            municipios={@resultado["cifras"]["municipios"]}
          />
          <details
            :if={@resultado["cifras"]["formula"] || intencion == "donde_poner"}
            class="como-se-lee"
            phx-mounted={JS.ignore_attributes(["open"])}
          >
            <summary>Cómo se lee</summary>

            <p :if={@resultado["cifras"]["formula"]} class="formula">
              {@resultado["cifras"]["formula"]}
            </p>

            <p :if={intencion == "donde_poner"} class="leyenda">
              {leyenda(@resultado["cifras"])} La tinta es la densidad: personas por km² de cada
              AGEB. Ninguna cifra decide sola.
            </p>
          </details>
      <% end %>

      <Leyenda.clases
        :if={@escala}
        escala={@escala}
        titulo={@resultado["capas"]["coropleta"]["etiqueta"] <> " por km²"}
        unidad="por quintiles"
      />
      <ul :if={@resultado["avisos"] != []} class="avisos">
        <li :for={aviso <- @resultado["avisos"]}>{aviso}</li>
      </ul>

      <.patron
        :if={@resultado["intencion"] in ~w(donde_poner cuantos)}
        patron={@patron}
        error={@patron_error}
        cifras={@resultado["cifras"]}
      />
      <.zonas
        :if={@resultado["intencion"] == "donde_poner"}
        catalogo={@catalogo}
        zonas={@zonas}
        error={@zonas_error}
        criterios={@criterios}
        cifras={@resultado["cifras"]}
        zona_vista={@zona_vista}
      />
      <p class="fuente">{fuentes(@resultado["intencion"])}</p>
    </section>
    """
  end

  attr :empleo, :map, required: true
  attr :municipios, :list, required: true

  # Contexto del rubro en el municipio con el IMSS: los grupos del IMSS más
  # cercanos al rubro, no sus clases de DENUE (docs/fuentes/imss.md).
  defp empleo_formal(assigns) do
    nombres = Map.new(assigns.municipios, &{&1["cve_mun"], &1["nombre"]})
    assigns = assign(assigns, nombres: nombres)

    ~H"""
    <section class="empleo-formal" aria-labelledby="t-empleo">
      <h3 id="t-empleo">Empleo formal en {Enum.map_join(@empleo["grupos"], ", ", & &1["nombre"])}</h3>

      <table class="cifras">
        <thead>
          <tr>
            <th>Municipio</th>

            <th class="num">Puestos</th>

            <th class="num">del municipio</th>

            <th class="num">Salario diario</th>

            <th :if={@empleo["periodo_anual"]} class="num">Contra un año antes</th>
          </tr>
        </thead>

        <tbody>
          <tr :for={m <- @empleo["municipios"]}>
            <td>{@nombres[m["cve_mun"]] || m["cve_mun"]}</td>

            <td class="num">{cifra(m["puestos_rubro"])}</td>

            <td class="num">
              {if m["puestos_total"] > 0,
                do: "#{cifra(m["puestos_rubro"] / m["puestos_total"] * 100)} %",
                else: "sin dato"}
            </td>

            <td class="num">{dato_pesos(m["salario_diario_rubro"])}</td>

            <td :if={@empleo["periodo_anual"]} class="num">
              {if v = m["variacion_anual_rubro"], do: "#{cifra(v, 2)} %", else: "sin dato"}
            </td>
          </tr>
        </tbody>
      </table>

      <p class="leyenda">
        IMSS, {mes(@empleo["periodo"])}. Solo empleo formal, en el municipio del registro
        patronal; el salario es el de cotización, con tope. El IMSS no clasifica como DENUE:
        el grupo es lo más cercano al rubro.
        <span :if={!@empleo["periodo_anual"]}>
          Sin variación anual: falta el mismo mes del año anterior.
        </span>
      </p>
    </section>
    """
  end

  defp dato_pesos(nil), do: "sin dato"
  defp dato_pesos(v), do: "$#{cifra(v, 2)}"

  attr :patron, :map, default: nil
  attr :error, :string, default: nil
  attr :cifras, :map, required: true

  # Qué hace el rubro, sin decir si conviene (RNF5): se compara contra los
  # mismos negocios reetiquetados al azar, porque el comercio ya se junta.
  defp patron(assigns) do
    assigns = assign(assigns, focos_listados: 5)

    ~H"""
    <section class="patron" aria-labelledby="patron-titulo">
      <h3 id="patron-titulo">Patrón del rubro</h3>

      <p :if={@error} class="aviso">{@error}</p>

      <p :if={is_nil(@patron) and is_nil(@error)} class="consultando-zonas">
        Comparando con {@cifras["unidad"] || "negocios"} al azar, tarda unos segundos.
      </p>

      <%= if @patron do %>
        <p :if={@patron["nota"]} class="leyenda">{@patron["nota"]}</p>

        <%= if a = @patron["agrupacion"] do %>
          <p>
            <b>{veredicto(a["patron"])}</b>
            Cada {singular(@cifras)} tiene otro del rubro a
            <b class="num">{cifra(a["distancia_m"])} m</b>
            en promedio; si fueran {unidad(@cifras)} cualesquiera de estos municipios, a
            <span class="num">{cifra(a["al_azar_m"])} m</span>
            (de {cifra(Enum.at(a["al_azar_rango_m"], 0))} a {cifra(Enum.at(a["al_azar_rango_m"], 1))} en {@patron[
              "sorteos"
            ]} sorteos).
          </p>
        <% end %>

        <p :if={pl = @patron["plazas"]}>
          En plaza, mercado o edificio comercial: <b class="num">{porciento(pl["rubro"])}</b>
          del rubro, <span class="num">{porciento(pl["todos"])}</span>
          de todos{plazas(pl["patron"])}.
          <span :if={pl["tipos"] != []} class="leyenda">
            Sobre todo {Enum.map_join(
              pl["tipos"],
              ", ",
              &"#{String.downcase(&1["tipo"])} (#{&1["negocios"]})"
            )}.
          </span>
        </p>

        <p :if={@patron["junto_a"] != []}>
          Su vecino más cercano es, más de lo esperado: {Enum.map_join(
            @patron["junto_a"],
            ", ",
            &"#{&1["nombre"]} (#{cifra(&1["cociente"], 1)} veces)"
          )}.
        </p>

        <%= if @patron["focos"]["total"] > 0 do %>
          <p>
            <b class="num">{@patron["focos"]["total"]}</b> {if @patron["focos"]["total"] == 1,
              do: "foco",
              else: "focos"} con <span class="num">{cifra(@patron["focos"]["en_focos"])}</span>
            de {cifra(@patron["negocios"])} {unidad(@cifras)}, {en_el_plano(@patron["focos"])}:
          </p>

          <ul class="focos">
            <li :for={f <- Enum.take(@patron["focos"]["lista"], @focos_listados)}>
              {f["colonia"] || "Sin colonia"} · <span class="num">{f["negocios"]}</span>
              <button
                type="button"
                class="enlace"
                phx-click="ver_foco"
                phx-value-lat={f["lat"]}
                phx-value-lon={f["lon"]}
                aria-label={"Ver el foco de #{f["colonia"] || "sin colonia"} en el plano"}
              >
                Ver
              </button>
            </li>

            <li :if={length(@patron["focos"]["lista"]) > @focos_listados} class="leyenda">
              y {length(@patron["focos"]["lista"]) - @focos_listados} más en el plano.
            </li>
          </ul>
        <% end %>

        <details class="como-se-lee" phx-mounted={JS.ignore_attributes(["open"])}>
          <summary>Cómo se lee</summary>

          <p class="leyenda">
            Cada comparación es contra los mismos {unidad(@cifras)} de estos municipios con las
            etiquetas sorteadas: el comercio ya se junta en calles y centros, así que se
            mide si el rubro se junta más que eso. Las veces de cada vecino son el cociente de
            colocación: 1 es lo esperado al azar.
            <span :if={@patron["focos"]["radio_m"]}>
              Un foco son al menos {@patron["focos"]["minimo"]} a menos de {@patron["focos"][
                "radio_m"
              ]} m
              uno de otro, la mitad de la distancia al azar.
            </span>
            Que se junten no dice que les vaya mejor.
          </p>
        </details>
      <% end %>
    </section>
    """
  end

  attr :catalogo, :map, required: true
  attr :zonas, :map, default: nil
  attr :error, :string, default: nil
  attr :criterios, :map, required: true
  attr :cifras, :map, required: true
  attr :zona_vista, :map, default: nil

  # Criterios a la vista, nunca un puntaje (RNF5): cada AGEB cumple los dos o
  # no, y se dice cuántas dejó fuera cada uno.
  defp zonas(assigns) do
    assigns =
      assign(
        assigns,
        :con_minutos,
        is_nil(assigns.zonas) or assigns.zonas["metodo"] != "sin_negocios"
      )

    ~H"""
    <section class="zonas" aria-labelledby="zonas-titulo">
      <h3 id="zonas-titulo">Zonas candidatas</h3>

      <.form for={%{}} as={:criterios} id="criterios_form" phx-change="criterios" class="criterios">
        <fieldset disabled={is_nil(@zonas)}>
          <label>
            <span class="etiqueta">Indicador</span>
            <select name="criterios[indicador]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                Enum.map(@catalogo["indicadores_zonas"], &{&1["nombre"], &1["indicador"]}),
                @criterios["indicador"]
              )}
            </select>
          </label>

          <label>
            <span class="etiqueta">Desde</span>
            <input
              type="number"
              name="criterios[minimo]"
              value={@criterios["minimo"]}
              min="0"
              phx-debounce="400"
              class="campo num"
            />
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">{String.capitalize(singular(@cifras))} más cercano</span>
            <select name="criterios[sentido]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                [
                  {"Lejos: a esos minutos o más", "lejos"},
                  {"Cerca: a esos minutos o menos", "cerca"}
                ],
                @criterios["sentido"]
              )}
            </select>
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">Minutos en auto</span>
            <input
              type="number"
              name="criterios[minutos]"
              value={@criterios["minutos"]}
              min="0"
              step="1"
              phx-debounce="400"
              class="campo num"
            />
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">Ordenar por</span>
            <select name="criterios[orden]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                [{"El indicador", "indicador"}, {"Los minutos", "minutos"}],
                @criterios["orden"]
              )}
            </select>
          </label>
        </fieldset>
      </.form>

      <p :if={@error} class="aviso">{@error}</p>

      <p :if={is_nil(@zonas) and is_nil(@error)} class="consultando-zonas">
        Calculando tiempos por calle, tarda unos segundos.
      </p>

      <%= if @zonas do %>
        <p>
          <b class="num">{cifra(@zonas["total_candidatas"])}</b>
          de {cifra(@zonas["total"])} AGEB cumplen {if @con_minutos,
            do: "los dos criterios",
            else: "el criterio"}.
        </p>

        <table :if={@zonas["filas"] != []} class="cifras">
          <thead>
            <tr>
              <th>Zona</th>

              <th class="num">{@zonas["etiqueta"]}</th>

              <th :if={@con_minutos} class="num">Min.</th>

              <th><span class="sr-only">Ver en el plano</span></th>
            </tr>
          </thead>

          <tbody>
            <tr
              :for={f <- @zonas["filas"]}
              class={[@zona_vista && @zona_vista["cvegeo"] == f["cvegeo"] && "vista"]}
            >
              <td>{f["municipio"]} · {f["ageb"]}</td>

              <td class="num">{cifra(f["valor"])}</td>

              <td :if={@con_minutos} class="num">{cifra(f["minutos"], 1)}</td>

              <td>
                <button
                  type="button"
                  class="enlace"
                  phx-click="ver_zona"
                  phx-value-cvegeo={f["cvegeo"]}
                  aria-label={"Ver #{f["municipio"]} #{f["ageb"]} en el plano"}
                >
                  Ver
                </button>
              </td>
            </tr>
          </tbody>
        </table>

        <p :if={@zonas["total_candidatas"] > length(@zonas["filas"])} class="leyenda">
          Se listan {length(@zonas["filas"])}; en el plano van todas, con borde.
        </p>

        <p :if={@zona_vista} class="zona-vista">
          {cifra(@zona_vista["total"])} {unidad(@cifras)} a {@zona_vista["minutos"]} minutos en auto de {@zona_vista[
            "ageb"
          ]}, {metodo(@zona_vista["metodo"])}.
        </p>

        <p class="leyenda">
          Fuera: {cifra(@zonas["descartes"]["por_indicador"])} por el indicador{if @con_minutos,
            do: ", #{cifra(@zonas["descartes"]["por_minutos"])} por los minutos"}, {cifra(
            @zonas["descartes"]["sin_dato"]
          )} sin dato. Una AGEB puede fallar los dos.
        </p>

        <p class="leyenda">
          Los criterios arrancan en la mediana. Los minutos son en auto, desde un punto dentro de la
          AGEB, y cuentan a los de otros municipios. El censo dice dónde vive la gente, no dónde
          trabaja o pasa.
        </p>

        <ul :if={@zonas["avisos"] != []} class="avisos">
          <li :for={aviso <- @zonas["avisos"]}>{aviso}</li>
        </ul>
      <% end %>
    </section>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    estados =
      case MapoCore.estados() do
        {:ok, %{"features" => features}} ->
          features
          |> Enum.map(fn %{"properties" => p} -> {p["nomgeo"], p["cvegeo"]} end)
          |> Enum.sort()

        {:error, _} ->
          []
      end

    catalogo =
      case MapoCore.buscador_catalogo() do
        {:ok, catalogo} -> catalogo
        {:error, _} -> nil
      end

    # Por ahora solo Jalisco tiene DENUE y censo cargados; si hay más estados,
    # se elige en el membrete.
    cve_ent =
      cond do
        Enum.any?(estados, &(elem(&1, 1) == "14")) -> "14"
        estados != [] -> estados |> hd() |> elem(1)
        true -> nil
      end

    # Abre con la zona guardada de la cuenta si es de las que sirven aquí; si
    # no, con el estado por omisión.
    {zona, cve_ent} =
      with %{} = guardada <- ZonaSelector.zona_inicial(socket.assigns.current_scope),
           {:ok, ent, _} <- contexto(guardada) do
        {guardada, ent}
      else
        _ -> {estado_zona(cve_ent), cve_ent}
      end

    # El plano abre encuadrado en el estado elegido, no en México entero.
    socket =
      if connected?(socket) and cve_ent,
        do: push_event(socket, "encuadrar_estado", %{cve_ent: cve_ent}),
        else: socket

    {:ok,
     assign(socket,
       page_title: "Buscador",
       cve_ent: cve_ent,
       zona: zona,
       municipios: municipios_de(cve_ent),
       catalogo: catalogo,
       texto: "",
       escrito: "",
       sugerencias: [],
       plantilla: @vacia,
       reconocidos: [],
       avisos: [],
       resultado: nil,
       escala: nil,
       resolviendo: false,
       resuelta: nil,
       zonas: nil,
       zonas_error: nil,
       criterios: @criterios,
       zona_vista: nil,
       patron: nil,
       patron_error: nil
     )}
  end

  @impl true
  # `?q=` sola es como siempre (los enlaces viejos); `zona=` pone antes el
  # estado y, si la pregunta no nombra municipios, los de la zona.
  def handle_params(%{"q" => texto} = params, _uri, socket) when texto != "" do
    socket =
      with clave when is_binary(clave) <- params["zona"],
           {:ok, zona} <- ZonaSelector.resolver(clave),
           {:ok, ent, _} <- contexto(zona) do
        poner_contexto(socket, zona, ent)
      else
        _ -> socket
      end

    {:noreply, interpretar(socket, String.slice(texto, 0, 300))}
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  # Lo manda el selector de zona. La zona da el estado y llena el hueco de
  # municipios (un estado lo deja vacío); lo que no es por municipio no entra.
  @impl true
  def handle_info({:zona_elegida, zona}, socket) do
    case contexto(zona) do
      {:ok, ent, muns} ->
        {:noreply,
         socket
         |> poner_contexto(zona, ent)
         # Lo que se entendió del texto ya no es lo que dice la plantilla.
         |> assign(reconocidos: [])
         |> cambiar_plantilla(%{socket.assigns.plantilla | "municipios" => muns})
         |> limpiar_resultado()
         |> resolver_si_completa()}

      {:error, mensaje} ->
        anterior = socket.assigns.zona

        {:noreply,
         socket
         |> put_flash(:error, mensaje)
         |> push_event("zona_elegida", %{geojson: anterior && anterior["geojson"]})}
    end
  end

  # Sugerencias mientras se escribe. Con la caja vacía se van (y vuelven
  # los ejemplos); una respuesta vieja que llega tarde no las revive.
  @impl true
  def handle_event("escribir", %{"pregunta" => %{"texto" => texto}}, socket) do
    texto = String.slice(texto, 0, 300)
    socket = assign(socket, escrito: texto)

    if String.trim(texto) == "" or is_nil(socket.assigns.cve_ent) do
      {:noreply, assign(socket, sugerencias: [])}
    else
      cve_ent = socket.assigns.cve_ent

      {:noreply,
       start_async(socket, :sugerir, fn -> {texto, MapoCore.buscador_sugerir(texto, cve_ent)} end)}
    end
  end

  def handle_event("entender", %{"pregunta" => %{"texto" => texto}}, socket) do
    socket = assign(socket, sugerencias: [])

    case String.trim(texto) do
      "" -> {:noreply, socket}
      texto -> {:noreply, push_patch(socket, to: ruta(texto, socket.assigns.zona))}
    end
  end

  def handle_event("elegir_que", %{"que" => que}, socket) do
    {:noreply, cambiar_plantilla(socket, poner_que(socket.assigns.plantilla, que))}
  end

  def handle_event("editar", %{"plantilla" => params}, socket) do
    {:noreply,
     socket
     |> cambiar_plantilla(editar(socket.assigns.plantilla, params, socket))
     |> sincronizar_zona()}
  end

  def handle_event("quitar_municipio", %{"cve" => cve}, socket) do
    plantilla = Map.update!(socket.assigns.plantilla, "municipios", &List.delete(&1, cve))
    {:noreply, socket |> cambiar_plantilla(plantilla) |> sincronizar_zona()}
  end

  def handle_event("click_mapa", %{"lat" => lat, "lon" => lon}, socket) do
    # Acerca el plano al punto: un clic a escala de país cae en cualquier
    # parte, y así se ve dónde quedó para corregirlo.
    if socket.assigns.plantilla["intencion"] == "cuantos_cerca" do
      {:noreply,
       socket
       |> cambiar_plantilla(%{socket.assigns.plantilla | "lat" => lat, "lon" => lon})
       |> push_event("centrar", %{lat: lat, lon: lon, zoom: 12})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("usar_ubicacion", _params, socket),
    do: {:noreply, push_event(socket, "pedir_ubicacion", %{})}

  def handle_event("ubicacion_fallida", _params, socket) do
    {:noreply,
     put_flash(socket, :error, "El navegador no dio la ubicación. Haz clic en el plano.")}
  end

  def handle_event("resolver", _params, socket), do: {:noreply, resolver(socket)}

  def handle_event("criterios", %{"criterios" => params}, socket) do
    actual = socket.assigns.criterios
    indicador = params["indicador"] || actual["indicador"]

    criterios = %{
      "indicador" => indicador,
      # El mínimo de otro indicador no significa nada: regresa a su mediana.
      "minimo" => if(indicador == actual["indicador"], do: numero(params["minimo"])),
      "minutos" => numero(params["minutos"]),
      "orden" => params["orden"] || actual["orden"],
      "sentido" => if(params["sentido"] == "cerca", do: "cerca", else: "lejos")
    }

    {:noreply, socket |> assign(criterios: criterios) |> quitar_zona_vista() |> pedir_zonas()}
  end

  def handle_event("ver_foco", %{"lat" => lat, "lon" => lon}, socket) do
    with {lat, ""} <- Float.parse(lat), {lon, ""} <- Float.parse(lon) do
      {:noreply, push_event(socket, "centrar", %{lat: lat, lon: lon, zoom: 15})}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("ver_zona", %{"cvegeo" => cvegeo}, socket) do
    %{cve_ent: cve_ent, resuelta: plantilla, zonas: zonas} = socket.assigns

    case zonas && Enum.find(zonas["filas"], &(&1["cvegeo"] == cvegeo)) do
      nil ->
        {:noreply, socket}

      fila ->
        minutos = max(ceil(zonas["criterios"]["minutos"] || 5), 1)

        cerca =
          Map.merge(plantilla, %{
            "intencion" => "cuantos_cerca",
            "minutos" => minutos,
            "lat" => fila["lat"],
            "lon" => fila["lon"]
          })

        {:noreply,
         start_async(socket, :ver_zona, fn ->
           {fila, minutos, MapoCore.buscador_resolver(cve_ent, cerca)}
         end)}
    end
  end

  @impl true
  def handle_async(:sugerir, {:ok, {texto, respuesta}}, socket) do
    cond do
      # Tarde: ya se escribió otra cosa (o se borró todo).
      texto != socket.assigns.escrito ->
        {:noreply, socket}

      match?({:ok, %{"sugerencias" => _}}, respuesta) ->
        {:ok, %{"sugerencias" => sugerencias}} = respuesta
        {:noreply, assign(socket, sugerencias: sugerencias)}

      # Sin mapo_core no hay sugerencias, pero la pregunta igual se puede hacer.
      true ->
        {:noreply, assign(socket, sugerencias: [])}
    end
  end

  def handle_async(:sugerir, _fallo, socket), do: {:noreply, assign(socket, sugerencias: [])}

  # Se reemplaza la entrada del buscador: así "atrás" no vuelve a una
  # pregunta que se resuelve sola y regresa al perfil.
  def handle_async(:resolver, {:ok, {:ok, %{"perfil" => perfil}}}, socket) do
    {:noreply,
     push_navigate(socket,
       to: "/perfil?zona=mun:#{perfil["cve_ent"]}#{perfil["cve_mun"]}",
       replace: true
     )}
  end

  def handle_async(:resolver, {:ok, {:ok, resultado}}, socket) do
    capas = resultado["capas"] && Map.update(resultado["capas"], "coropleta", nil, &densidad/1)
    escala = capas["coropleta"] && Escala.de_geojson(capas["coropleta"]["geojson"])

    socket =
      Enum.reduce(@capas, socket, fn id, socket ->
        push_event(socket, "capa_#{id}", datos_capa(id, capas[id], escala))
      end)

    {:noreply,
     socket
     |> assign(
       resultado: resultado,
       escala: escala,
       resolviendo: false,
       zonas: nil,
       zonas_error: nil,
       criterios: @criterios,
       zona_vista: nil,
       patron: nil,
       patron_error: nil
     )
     |> push_event("piel", %{piel: piel(resultado["intencion"])})
     |> pedir_zonas()
     |> pedir_patron()}
  end

  def handle_async(
        :resolver,
        {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}},
        socket
      ) do
    {:noreply, socket |> assign(resolviendo: false) |> put_flash(:error, m)}
  end

  def handle_async(:resolver, _fallo, socket) do
    {:noreply,
     socket
     |> assign(resolviendo: false)
     |> put_flash(:error, "mapo_core no está disponible ahorita mismo.")}
  end

  # Una respuesta que llega después de cambiar de pregunta ya no aplica.
  def handle_async(:zonas, _respuesta, %{assigns: %{resultado: nil}} = socket),
    do: {:noreply, socket}

  def handle_async(:zonas, {:ok, {:ok, zonas}}, socket) do
    {:noreply,
     socket
     |> assign(
       zonas: zonas,
       zonas_error: nil,
       criterios: Map.merge(socket.assigns.criterios, zonas["criterios"])
     )
     |> push_event("capa_zonas", %{activa: true, cvegeos: zonas["cvegeos"]})}
  end

  def handle_async(
        :zonas,
        {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}},
        socket
      ) do
    {:noreply, assign(socket, zonas_error: m)}
  end

  def handle_async(:zonas, _fallo, socket) do
    {:noreply, assign(socket, zonas_error: "No se pudieron calcular las zonas candidatas.")}
  end

  def handle_async(:patron, _respuesta, %{assigns: %{resultado: nil}} = socket),
    do: {:noreply, socket}

  def handle_async(:patron, {:ok, {:ok, patron}}, socket) do
    focos = patron["focos"]["lista"]

    {:noreply,
     socket
     |> assign(patron: patron, patron_error: nil)
     |> push_event("capa_focos", %{activa: focos != [], focos: focos})}
  end

  def handle_async(
        :patron,
        {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}},
        socket
      ) do
    {:noreply, assign(socket, patron_error: m)}
  end

  def handle_async(:patron, _fallo, socket) do
    {:noreply, assign(socket, patron_error: "No se pudo calcular el patrón del rubro.")}
  end

  def handle_async(:ver_zona, {:ok, {fila, minutos, {:ok, resultado}}}, socket) do
    capas = resultado["capas"]

    {:noreply,
     socket
     |> assign(
       zona_vista: %{
         "cvegeo" => fila["cvegeo"],
         "ageb" => fila["ageb"],
         "minutos" => minutos,
         "total" => resultado["cifras"]["total_negocios"],
         "metodo" => resultado["cifras"]["metodo"]
       }
     )
     |> push_event("capa_puntos", datos_capa("puntos", capas["puntos"], nil))
     |> push_event(
       "capa_isocrona",
       datos_capa("isocrona", capas["isocrona"], nil)
       |> Map.put("origen", Map.take(fila, ~w(lat lon)))
     )}
  end

  def handle_async(:ver_zona, _fallo, socket) do
    {:noreply, put_flash(socket, :error, "No se pudo calcular la isócrona de esa zona.")}
  end

  defp resolver(socket) do
    %{cve_ent: cve_ent, plantilla: plantilla} = socket.assigns

    socket
    |> assign(resolviendo: true, resuelta: plantilla)
    |> start_async(:resolver, fn -> MapoCore.buscador_resolver(cve_ent, plantilla) end)
  end

  # Enter resuelve: si la pregunta se entendió completa no hace falta clic.
  # Desconectado no se resuelve (start_async no corre ahí).
  defp resolver_si_completa(%{assigns: %{plantilla: plantilla, catalogo: catalogo}} = socket) do
    if catalogo && connected?(socket) && huecos_vacios(plantilla, catalogo) == [],
      do: resolver(socket),
      else: socket
  end

  defp pedir_zonas(%{assigns: %{resultado: %{"intencion" => "donde_poner"}}} = socket) do
    %{cve_ent: cve_ent, resuelta: plantilla, criterios: criterios} = socket.assigns
    start_async(socket, :zonas, fn -> MapoCore.buscador_zonas(cve_ent, plantilla, criterios) end)
  end

  defp pedir_zonas(socket), do: socket

  defp pedir_patron(%{assigns: %{resultado: %{"intencion" => i}}} = socket)
       when i in ~w(donde_poner cuantos) do
    %{cve_ent: cve_ent, resuelta: plantilla} = socket.assigns
    start_async(socket, :patron, fn -> MapoCore.buscador_patron(cve_ent, plantilla) end)
  end

  defp pedir_patron(socket), do: socket

  # La zona vista puede dejar de ser candidata: su isócrona no se queda sola.
  defp quitar_zona_vista(%{assigns: %{zona_vista: nil}} = socket), do: socket

  defp quitar_zona_vista(socket) do
    socket
    |> assign(zona_vista: nil)
    |> push_event("capa_isocrona", %{activa: false})
    |> push_event("capa_puntos", %{activa: false})
  end

  defp interpretar(socket, texto) do
    case socket.assigns.cve_ent && MapoCore.buscador_interpretar(texto, socket.assigns.cve_ent) do
      {:ok, %{"plantilla" => plantilla} = respuesta} ->
        socket
        |> assign(
          texto: texto,
          escrito: texto,
          sugerencias: [],
          reconocidos: respuesta["reconocidos"],
          avisos: respuesta["avisos"]
        )
        |> cambiar_plantilla(con_municipios_de_zona(Map.merge(@vacia, plantilla), socket))
        |> sincronizar_zona()
        |> limpiar_resultado()
        |> resolver_si_completa()

      _ ->
        socket
        |> assign(texto: texto, escrito: texto)
        |> put_flash(:error, "mapo_core no está disponible ahorita mismo.")
    end
  end

  # Los cambios de la plantilla a mano. "agregar" suma un municipio;
  # "municipio" es el único del perfil. Lo que no viene en `params` no se
  # toca. El rubro llega aparte, del menú ("elegir_que").
  defp editar(plantilla, params, socket) do
    plantilla
    |> poner_intencion(params["intencion"])
    |> poner_municipios(params, socket.assigns.municipios)
    |> poner_entero("minutos", params["minutos"])
    |> poner_valor("edad", params["edad"])
    |> poner_publicos(params["solo_publicos"])
  end

  defp poner_intencion(plantilla, nil), do: plantilla
  defp poner_intencion(plantilla, ""), do: %{plantilla | "intencion" => nil}
  defp poner_intencion(plantilla, intencion), do: %{plantilla | "intencion" => intencion}

  # "rubro:clave" o "sector:clave".
  defp poner_que(plantilla, "rubro:" <> r), do: %{plantilla | "rubro" => r, "sector" => nil}
  defp poner_que(plantilla, "sector:" <> s), do: %{plantilla | "rubro" => nil, "sector" => s}
  defp poner_que(plantilla, _), do: %{plantilla | "rubro" => nil, "sector" => nil}

  defp poner_municipios(plantilla, params, municipios) do
    validos = MapSet.new(municipios, &elem(&1, 1))

    lista =
      cond do
        Map.has_key?(params, "municipio") -> List.wrap(vacio_para_nil(params["municipio"]))
        Map.has_key?(params, "municipios") -> params["municipios"]
        Map.has_key?(params, "agregar") -> []
        true -> plantilla["municipios"]
      end

    lista = lista ++ List.wrap(vacio_para_nil(params["agregar"]))
    %{plantilla | "municipios" => lista |> Enum.filter(&(&1 in validos)) |> Enum.uniq()}
  end

  defp poner_entero(plantilla, _campo, nil), do: plantilla

  defp poner_entero(plantilla, campo, texto) do
    case Integer.parse(texto) do
      {n, ""} when n > 0 -> %{plantilla | campo => n}
      _ -> %{plantilla | campo => nil}
    end
  end

  defp poner_valor(plantilla, _campo, nil), do: plantilla
  defp poner_valor(plantilla, campo, valor), do: %{plantilla | campo => vacio_para_nil(valor)}

  defp poner_publicos(plantilla, nil), do: plantilla
  defp poner_publicos(plantilla, valor), do: %{plantilla | "solo_publicos" => valor == "true"}

  # Con la pregunta "cuántos cerca", el clic en el plano elige el punto.
  defp cambiar_plantilla(socket, plantilla) do
    socket
    |> assign(plantilla: plantilla)
    |> push_event("modo_isocrona", %{activo: plantilla["intencion"] == "cuantos_cerca"})
  end

  defp limpiar_resultado(%{assigns: %{resultado: nil}} = socket), do: socket

  defp limpiar_resultado(socket) do
    socket = Enum.reduce(@capas, socket, &push_event(&2, "capa_#{&1}", %{activa: false}))

    assign(socket,
      resultado: nil,
      escala: nil,
      zonas: nil,
      zonas_error: nil,
      zona_vista: nil,
      patron: nil,
      patron_error: nil
    )
  end

  # La población por AGEB es un conteo: como coropleta, una AGEB grande se ve
  # más poblada por ser grande. Se pinta como personas por km²
  # (docs/producto/escalas.md); sin área, sin dato.
  defp densidad(nil), do: nil

  defp densidad(capa) do
    features =
      Enum.map(capa["geojson"]["features"], fn f ->
        update_in(f["properties"], fn p ->
          area = p["area_km2"]
          v = p["valor_choropleth"]
          d = if is_number(v) and is_number(area) and area > 0, do: Float.round(v / area, 1)
          Map.put(p, "valor_choropleth", d)
        end)
      end)

    capa
    |> put_in(["geojson", "features"], features)
    |> Map.put("etiqueta", "#{capa["etiqueta"]} por km²")
  end

  defp datos_capa(_id, nil, _escala), do: %{activa: false}

  defp datos_capa("coropleta", capa, escala) do
    %{
      activa: true,
      geojson: capa["geojson"],
      etiqueta: capa["etiqueta"],
      escala: Escala.para_plano(escala)
    }
  end

  defp datos_capa("voronoi", capa, _), do: %{activa: true, geojson: capa["celdas"]}
  defp datos_capa("isocrona", capa, _), do: Map.put(capa, "activa", true)
  defp datos_capa("puntos", puntos, _), do: %{activa: true, puntos: puntos}
  defp datos_capa(id, _capa, _) when id in ~w(zonas focos), do: %{activa: false}

  # Los huecos de la intención elegida que siguen vacíos. Cuáles lleva cada
  # intención lo dice el catálogo de mapo_core, que también lo valida al
  # resolver.
  defp huecos_vacios(%{"intencion" => nil}, _catalogo), do: ["intencion"]

  defp huecos_vacios(plantilla, catalogo) do
    huecos =
      Enum.find_value(catalogo["intenciones"], [], fn i ->
        i["intencion"] == plantilla["intencion"] && i["huecos"]
      end)

    Enum.reject(huecos, &lleno?(&1, plantilla))
  end

  defp lleno?("rubro", p), do: (p["rubro"] || p["sector"]) != nil
  defp lleno?("municipios", p), do: p["municipios"] != []
  defp lleno?("municipio", p), do: length(p["municipios"]) == 1
  defp lleno?("punto", p), do: p["lat"] != nil
  defp lleno?(campo, p), do: p[campo] != nil

  defp nombre_hueco("intencion"), do: "la pregunta"
  defp nombre_hueco("rubro"), do: "el rubro"
  defp nombre_hueco("municipios"), do: "al menos un municipio"
  defp nombre_hueco("municipio"), do: "un municipio"
  defp nombre_hueco("punto"), do: "el punto de partida"
  defp nombre_hueco("minutos"), do: "los minutos"
  defp nombre_hueco("edad"), do: "la edad"

  defp nombre_que(%{"rubro" => r}, catalogo) when is_binary(r) do
    Enum.find_value(catalogo["sectores"], fn s ->
      Enum.find_value(s["rubros"], &(&1["rubro"] == r && &1["nombre"]))
    end)
  end

  defp nombre_que(%{"sector" => clave}, catalogo) when is_binary(clave) do
    Enum.find_value(catalogo["sectores"], &(&1["sector"] == clave && "todo #{&1["nombre"]}"))
  end

  defp nombre_que(_, _), do: nil

  # El plano sale con la respuesta, o antes si la pregunta pide un punto.
  defp sin_plano?(%{resultado: resultado, plantilla: plantilla}),
    do: is_nil(resultado) and plantilla["intencion"] != "cuantos_cerca"

  # El nombre oficial solo si dice algo más que lo completado ("flores" es
  # Florería; "florería" ya lo dice).
  defp pista?(%{"nombre" => nil}), do: false
  defp pista?(%{"nombre" => n, "completa" => c}), do: String.downcase(n) != String.downcase(c)

  # Lo que ya estaba escrito antes del pedazo completado; de una pregunta
  # larga, solo el final, que es lo que da contexto.
  defp previo(%{"texto" => texto, "completa" => completa}) do
    previo = String.slice(texto, 0, String.length(texto) - String.length(completa))
    if String.length(previo) > 26, do: "…" <> String.slice(previo, -24..-1//1), else: previo
  end

  defp unidad(cifras), do: cifras["unidad"] || "negocios"

  # Un servicio público no compite: lo que se lee en la celda es cobertura.
  defp leyenda(%{"unidad" => "unidades"}),
    do:
      "Las celdas son la zona más cerca de cada unidad que de otra: celda grande, menos cobertura."

  defp leyenda(_),
    do:
      "Las celdas son la zona más cerca de cada negocio que de otro: celda grande, poca competencia."

  defp singular(cifras), do: if(unidad(cifras) == "unidades", do: "unidad", else: "negocio")

  defp veredicto("se_agrupa"), do: "Se agrupa."
  defp veredicto("se_dispersa"), do: "Se reparte."
  defp veredicto(_), do: "Ni se agrupa ni se reparte más que los demás."

  defp plazas("mas_en_plazas"), do: ": más que los demás"
  defp plazas("menos_en_plazas"), do: ": menos que los demás"
  defp plazas(_), do: ", lo mismo que al azar"

  # Al plano van los focos mayores (MAX_FOCOS en patrones.py), no siempre todos.
  defp en_el_plano(%{"total" => total, "lista" => lista}) when total > length(lista),
    do: "con borde en el plano los #{length(lista)} mayores"

  defp en_el_plano(_), do: "con borde en el plano"

  defp porciento(parte), do: "#{cifra(parte * 100, 1)} %"

  defp tipo("rubro"), do: "rubro"
  defp tipo("sector"), do: "sector"
  defp tipo("municipio"), do: "municipio"

  defp piel(intencion), do: Map.get(@piel, intencion, "urbanismo")

  defp metodo("osrm_real"), do: "por carretera real (OSRM)"
  defp metodo(_), do: "en un círculo aproximado: OSRM no respondió"

  defp trimestre("trim" <> n), do: "trimestre #{n}"
  defp trimestre(t), do: t

  defp dato(nil), do: "sin dato"
  defp dato(v), do: cifra(v)

  defp fuentes("donde_poner"), do: "INEGI · DENUE y Censo 2020 · OSRM"
  defp fuentes("cuantos"), do: "INEGI · DENUE"
  defp fuentes("cuantos_cerca"), do: "INEGI · DENUE · OSRM"
  defp fuentes("donde_contratar"), do: "INEGI · Censo 2020 y ENOE"

  defp nombre_de(opciones, valor),
    do: Enum.find_value(opciones, valor, fn {n, v} -> if v == valor, do: n end)

  # Vacío o inválido es nil: mapo_core regresa a la mediana.
  defp numero(nil), do: nil

  defp numero(texto) do
    case Float.parse(texto) do
      {n, ""} when n >= 0 -> if trunc(n) == n, do: trunc(n), else: n
      _ -> nil
    end
  end

  defp vacio_para_nil(""), do: nil
  defp vacio_para_nil(valor), do: valor

  # El enlace de una pregunta: la zona va solo si no es un estado entero (con
  # el estado basta la pregunta, como en los enlaces de antes de la 29).
  defp ruta(texto, %{"tipo" => t, "clave" => clave}) when t != "estado",
    do: "/buscador?" <> URI.encode_query(q: texto) <> "&" <> ZonaSelector.query(zona: clave)

  defp ruta(texto, _zona), do: "/buscador?" <> URI.encode_query(q: texto)

  # Qué estado y qué municipios da una zona, o por qué no sirve aquí.
  defp contexto(%{"tipo" => "estado", "clave" => "ent:" <> ent}), do: {:ok, ent, []}

  defp contexto(%{"tipo" => t, "estados" => [ent], "municipios" => [_ | _] = ms})
       when t in ~w(municipios metropoli),
       do: {:ok, ent, Enum.map(ms, & &1["cve_mun"])}

  defp contexto(%{"tipo" => t}) when t in ~w(municipios metropoli),
    do:
      {:error,
       "Esa zona cruza estados y el buscador trabaja dentro de uno: elige los municipios de un solo estado."}

  defp contexto(_zona),
    do:
      {:error,
       "El buscador va por municipio: elige un estado, un municipio o una metrópoli. Una colonia o un dibujo se ven en el Mapa o en el Perfil."}

  defp poner_contexto(socket, zona, ent) do
    socket = assign(socket, zona: zona)

    if ent == socket.assigns.cve_ent,
      do: socket,
      else: assign(socket, cve_ent: ent, municipios: municipios_de(ent))
  end

  defp estado_zona(nil), do: nil

  defp estado_zona(cve_ent) do
    case ZonaSelector.resolver("ent:" <> cve_ent) do
      {:ok, zona} -> zona
      {:error, _} -> nil
    end
  end

  # Una pregunta sin municipios ("¿dónde pongo una florería?") toma los de la
  # zona elegida; si los nombra, mandan los de la pregunta.
  defp con_municipios_de_zona(%{"municipios" => []} = plantilla, socket) do
    case socket.assigns.zona && contexto(socket.assigns.zona) do
      {:ok, _ent, [_ | _] = muns} -> %{plantilla | "municipios" => muns}
      _ -> plantilla
    end
  end

  defp con_municipios_de_zona(plantilla, _socket), do: plantilla

  # El hueco de municipios cambió a mano o con la pregunta: la zona lo sigue
  # (sus municipios o, sin ninguno, el estado).
  defp sincronizar_zona(%{assigns: %{plantilla: plantilla, cve_ent: ent, zona: zona}} = socket)
       when is_binary(ent) do
    muns = plantilla["municipios"]

    actuales =
      case zona && contexto(zona) do
        {:ok, ^ent, ms} -> Enum.sort(ms)
        _ -> nil
      end

    if actuales == Enum.sort(muns) do
      socket
    else
      clave =
        if muns == [], do: "ent:" <> ent, else: "mun:" <> Enum.map_join(muns, ",", &(ent <> &1))

      case ZonaSelector.resolver(clave) do
        {:ok, nueva} ->
          socket
          |> assign(zona: nueva)
          |> push_event("zona_elegida", %{geojson: nueva["geojson"]})

        {:error, _} ->
          socket
      end
    end
  end

  defp sincronizar_zona(socket), do: socket

  defp municipios_de(nil), do: []

  defp municipios_de(cve_ent) do
    case MapoCore.municipios(cve_ent) do
      {:ok, %{"features" => features}} ->
        features
        |> Enum.map(fn %{"properties" => p} -> {p["nomgeo"], p["cve_mun"]} end)
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end
end
