defmodule MapoWeb.BuscadorLive.Respuesta do
  @moduledoc """
  La respuesta de /buscador (docs/producto/buscador.md): las cifras de la
  intención con su método y sus fuentes, el empleo formal del rubro, y el
  patrón y las zonas candidatas (`MapoWeb.BuscadorLive.Zonas`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.BuscadorLive.Zonas

  alias MapoWeb.BuscadorLive.Listado
  alias MapoWeb.Leyenda

  # La capa de más arriba de cada respuesta pone la piel de la mesa.
  @piel %{
    "donde_poner" => "comercio",
    "cuantos" => "comercio",
    "cuantos_cerca" => "movilidad",
    "donde_contratar" => "demografia",
    "listado" => "demografia",
    "comparar" => "demografia"
  }

  attr :resultado, :map, required: true
  attr :escala, :map, default: nil
  attr :catalogo, :map, required: true
  attr :zonas, :map, default: nil
  attr :zonas_error, :string, default: nil
  attr :criterios, :map, required: true
  attr :zona_vista, :map, default: nil
  attr :tabla, :any, required: true
  attr :patron, :map, default: nil
  attr :patron_error, :string, default: nil
  attr :citando, :boolean, default: false
  attr :citas, :list, default: []
  attr :cita_enlace, :string, default: nil
  attr :al_mapa, :string, default: nil

  def respuesta(assigns) do
    ~H"""
    <section
      id="respuesta"
      class="respuesta pegado"
      data-piel={piel(@resultado["intencion"])}
      aria-labelledby="respuesta-titulo"
    >
      <div class="respuesta-cabeza">
        <h2 id="respuesta-titulo">{@resultado["cifras"]["que"]}</h2>
        <.acciones al_mapa={@al_mapa} />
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

      <%= case forma(@resultado) do %>
        <% "cuantos_cerca" -> %>
          <p class="grande num">{cifra(@resultado["cifras"]["total_negocios"])}</p>

          <p>
            {unidad(@resultado["cifras"])} a {@resultado["cifras"]["minutos"]} minutos en auto, {metodo(
              @resultado["cifras"]["metodo"]
            )}.
          </p>
        <% intencion when intencion in ~w(listado comparar) -> %>
          <Listado.resultado intencion={intencion} cifras={@resultado["cifras"]} />
        <% "en_colonia" -> %>
          <Listado.en_colonia cifras={@resultado["cifras"]} unidad={unidad(@resultado["cifras"])} />
        <% "donde_contratar" -> %>
          <.gente cifras={@resultado["cifras"]} />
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

          <.contexto cifras={@resultado["cifras"]} />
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
        titulo={titulo_escala(@resultado)}
        unidad="por quintiles"
      />
      <ul :if={@resultado["avisos"] != []} class="avisos">
        <li :for={aviso <- @resultado["avisos"]}>{aviso}</li>
      </ul>

      <.patron
        :if={con_patron?(@resultado)}
        patron={@patron}
        error={@patron_error}
        cifras={@resultado["cifras"]}
      />
      <.zonas
        :if={@resultado["intencion"] == "donde_poner"}
        {zonas_de(assigns)}
      />
      <.pie {pie_de(assigns)} />
    </section>
    """
  end

  attr :cifras, :map, required: true

  # Dónde contratar: la gente de esa edad por municipio y la desocupación del estado.
  defp gente(assigns) do
    ~H"""
    <table class="cifras">
      <thead>
        <tr>
          <th>Municipio</th>

          <th class="num">Personas</th>
        </tr>
      </thead>

      <tbody>
        <tr :for={m <- @cifras["municipios"]}>
          <td>{m["nombre"]}</td>

          <td class="num">{dato(m["poblacion"])}</td>
        </tr>
      </tbody>
    </table>

    <p :if={@cifras["laboral"]}>
      Desocupación del estado:
      <b class="num">{cifra(@cifras["laboral"]["tasa_desocupacion"], 2)} %</b>
      (ENOE {@cifras["laboral"]["anio"]}, {trimestre(@cifras["laboral"]["trimestre"])}).
    </p>
    """
  end

  attr :al_mapa, :string, default: nil

  defp acciones(assigns) do
    ~H"""
    <div class="respuesta-acciones">
      <MapoWeb.GuardarMapa.boton_guardar id="guardar-respuesta" />
      <.link :if={@al_mapa} id="al-mapa" class="enlace" navigate={@al_mapa}>
        Seguir en el mapa
      </.link>
    </div>
    """
  end

  defp zonas_de(a),
    do:
      a
      |> Map.take(~w(catalogo zonas criterios zona_vista tabla)a)
      |> Map.merge(%{error: a.zonas_error, cifras: a.resultado["cifras"]})

  defp pie_de(a),
    do: %{
      fuentes: a.resultado["cifras"]["fuentes"] || a.resultado["intencion"],
      citando: a.citando,
      citas: a.citas,
      enlace: a.cita_enlace
    }

  attr :fuentes, :any, required: true
  attr :citando, :boolean, required: true
  attr :citas, :list, required: true
  attr :enlace, :string, default: nil

  # Las fuentes de la respuesta y cómo citarla, con el enlace de lo resuelto
  # (`MapoWeb.BuscadorLive.Url`).
  defp pie(assigns) do
    ~H"""
    <p class="fuente">{fuentes(@fuentes)}</p>
    <div class="cinta-citar">
      <button
        type="button"
        id="citar-respuesta"
        class="enlace"
        phx-click="citar"
        aria-expanded={to_string(@citando)}
      >
        {if @citando, do: "Cerrar la cita", else: "Cómo citar"}
      </button>
      <MapoWeb.Cita.como_citar
        :if={@citando and @citas != []}
        id="cita-respuesta"
        citas={@citas}
        enlace={@enlace}
      />
    </div>
    """
  end

  attr :cifras, :map, required: true

  # Debajo del conteo de DENUE: el empleo formal del IMSS y el tamaño del sector SCIAN en
  # los Censos Económicos, los dos del sector entero del rubro.
  defp contexto(assigns) do
    ~H"""
    <.empleo_formal
      :if={@cifras["empleo_formal"]}
      empleo={@cifras["empleo_formal"]}
      municipios={@cifras["municipios"]}
    />
    <MapoWeb.BuscadorLive.Economia.economia :if={@cifras["economia"]} economia={@cifras["economia"]} />
    """
  end

  # Contexto del rubro en el municipio con el IMSS: los grupos del IMSS más
  # cercanos al rubro, no sus clases de DENUE (docs/fuentes/imss.md).
  attr :empleo, :map, required: true
  attr :municipios, :list, required: true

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

  # Un servicio público no compite: lo que se lee en la celda es cobertura.
  defp leyenda(%{"unidad" => "unidades"}),
    do:
      "Las celdas son la zona más cerca de cada unidad que de otra: celda grande, menos cobertura."

  defp leyenda(_),
    do:
      "Las celdas son la zona más cerca de cada negocio que de otro: celda grande, poca competencia."

  # Contar dentro de una colonia no lleva tabla de municipios.
  defp forma(%{"intencion" => "cuantos", "cifras" => %{"colonia" => _}}), do: "en_colonia"
  defp forma(%{"intencion" => intencion}), do: intencion

  defp con_patron?(%{"intencion" => i, "cifras" => cifras}),
    do: i in ~w(donde_poner cuantos) and not is_map_key(cifras, "colonia")

  # La de un listado ya dice su unidad; las de AGEB se pintan por km² (`Capas.densidad/1`).
  defp titulo_escala(%{"intencion" => i, "capas" => %{"coropleta" => c}}),
    do: if(i in ~w(listado comparar), do: c["etiqueta"], else: c["etiqueta"] <> " por km²")

  def piel(intencion), do: Map.get(@piel, intencion, "urbanismo")

  defp trimestre("trim" <> n), do: "trimestre #{n}"
  defp trimestre(t), do: t

  defp dato(nil), do: "sin dato"
  defp dato(v), do: cifra(v)

  defp fuentes(lista) when is_list(lista),
    do: lista |> Enum.map(&Listado.quien/1) |> Enum.uniq() |> Enum.join(" · ")

  defp fuentes("donde_poner"), do: "INEGI · DENUE y Censo 2020 · OSRM"
  defp fuentes("cuantos"), do: "INEGI · DENUE"
  defp fuentes("cuantos_cerca"), do: "INEGI · DENUE · OSRM"
  defp fuentes("donde_contratar"), do: "INEGI · Censo 2020 y ENOE"
end
