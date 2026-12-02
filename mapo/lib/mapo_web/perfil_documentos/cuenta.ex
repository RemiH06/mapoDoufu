defmodule MapoWeb.PerfilDocumentos.Cuenta do
  @moduledoc """
  La cuenta pública: hacienda municipal de EFIPEM. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.PerfilDocumentos
  import MapoWeb.PerfilDocumentos.Gobierno, only: [gobierno: 1]

  attr :perfil, :map, required: true
  slot :inner_block

  # De dónde saca dinero el municipio y en qué lo gasta (EFIPEM). Pesos corrientes de
  # cada año; nada se ajusta por inflación.
  def cuenta(assigns) do
    d = assigns.perfil["hacienda"]

    assigns =
      assign(assigns,
        datos: d,
        ingresos: if(d && d["ingresos"], do: millones(d["ingresos"]), else: []),
        egresos: if(d && d["egresos"], do: millones(d["egresos"]), else: []),
        planeacion: assigns.perfil["planeacion"],
        gobierno: assigns.perfil["gobierno"]
      )

    ~H"""
    <article
      id="doc-hacienda"
      class="documento pegado d-hacienda"
      data-piel="urbanismo"
      aria-labelledby="t-hac"
    >
      <header>
        <h2 id="t-hac">Hacienda municipal</h2>
        <span class="tipo">Cuenta pública</span>
      </header>
      <.nivel perfil={@perfil} de="municipios" />

      <%= cond do %>
        <% @datos && @datos["varios"] && @datos["total_ingresos"] -> %>
          <p>
            Ingresos de {@datos["anio"]}, millones de pesos, de {@datos["reportaron"]} de {@datos[
              "municipios"
            ]} municipios que reportaron ese año
          </p>
          <p class="sello num">{dato(@datos["total_ingresos"] / 1_000_000)}</p>
          <dl>
            <dt>Recaudan los municipios</dt>
            <dd>{dato(@datos["propios_pct"], 1)} %</dd>
            <dt>Predial</dt>
            <dd>{dato((@datos["predial"] || 0) / 1_000_000)} millones</dd>
          </dl>
          <table class="libro">
            <thead>
              <tr>
                <th>Municipio</th>
                <th class="n">Año</th>
                <th class="n">Millones</th>
                <th class="n">Recauda</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={t <- Enum.take(@datos["tabla"], 12)}>
                <td>{t["nombre"]}</td>
                <td class="n">{t["anio"] || "no reportó"}</td>
                <td class="n">{if t["total"], do: dato(t["total"] / 1_000_000, 0), else: ""}</td>
                <td class="n">
                  {if t["propios_pct"], do: "#{dato(t["propios_pct"], 1)} %", else: ""}
                </td>
              </tr>
            </tbody>
          </table>
          <p :if={length(@datos["tabla"]) > 12} class="falta">
            Los 12 con más ingresos de {length(@datos["tabla"])}.
          </p>
          <p class="falta">Cada municipio con su último año reportado. Pesos de cada año.</p>
        <% @datos && @datos["total_ingresos"] -> %>
          <p>Ingresos de {@datos["anio"]}, millones de pesos</p>

          <p class="sello num">{dato(@datos["total_ingresos"] / 1_000_000)}</p>

          <.tramos
            partes={[
              {"Recauda el municipio", @datos["propios_pct"], "impuestos, derechos, productos"},
              {"Le transfieren", @datos["transferencias_pct"], "participaciones y aportaciones"}
            ]}
            etiqueta="De dónde vienen los ingresos, en por ciento"
          />
          <dl>
            <dt>Predial</dt>
            <dd>
              {if @datos["predial"],
                do: "#{dato(@datos["predial"] / 1_000_000)} millones",
                else: "sin dato"}
            </dd>
            <dt>Recauda, por año</dt>
            <dd>
              {Enum.map_join(@datos["serie_propios"], " · ", fn a ->
                "#{a["anio"]}: #{if a["propios_pct"], do: "#{dato(a["propios_pct"], 1)} %", else: "sin dato"}"
              end)}
            </dd>
          </dl>

          <div class="dos">
            <div>
              <h3>Ingresos por capítulo</h3>
              <.barras tipos={@ingresos} maximo={maximo(@ingresos)} />
            </div>
            <div>
              <h3>Egresos por capítulo</h3>
              <.barras tipos={@egresos} maximo={maximo(@egresos)} />
            </div>
          </div>
          <p class="falta">
            Pesos de cada año, sin ajustar por inflación.
            <span :if={@datos["anio"] < @datos["ultimo_publicado"]}>
              El municipio no reportó {@datos["ultimo_publicado"]}: es su último año con datos.
            </span>
          </p>
        <% @datos && @datos["estado_sin_datos"] -> %>
          <p class="falta">
            EFIPEM no publica finanzas municipales de este estado (en la Ciudad de México, las alcaldías no tienen hacienda propia).
          </p>
        <% @datos && @datos["varios"] -> %>
          <p class="falta">Ningún municipio de la zona reportó sus finanzas de {@datos["anio"]}.</p>
        <% @datos -> %>
          <p class="falta">
            El municipio no reportó sus finanzas a INEGI de 2019 a {@datos["ultimo_publicado"]}.
          </p>
        <% true -> %>
          <p class="falta">No hay finanzas municipales cargadas.</p>
      <% end %>

      <p class="fuente">INEGI · Finanzas Públicas Estatales y Municipales (EFIPEM)</p>

      <section :if={@planeacion} class="anexo" aria-labelledby="t-plan">
        <h3 id="t-plan">Instrumentos de planeación, {@planeacion["anio"] || 2024}</h3>

        <%= cond do %>
          <% @planeacion["varios"] -> %>
            <table class="libro">
              <tbody>
                <tr :for={i <- @planeacion["principales"]}>
                  <td>{corto(i["nombre"])}</td>
                  <td class="n">{i["si"]} de {i["n"]}</td>
                </tr>
              </tbody>
            </table>
            <p class="falta">Municipios que respondieron que sí lo tenían.</p>
          <% @planeacion["principales"] -> %>
            <table class="libro">
              <tbody>
                <tr :for={i <- @planeacion["principales"]}>
                  <td>{corto(i["nombre"])}</td>
                  <td class="n">{i["existio"] || "sin respuesta"}{vigencia(i)}</td>
                </tr>
              </tbody>
            </table>

            <p :if={@planeacion["otros"] != []} class="falta">
              También tenía: {Enum.map_join(@planeacion["otros"], "; ", &corto(&1["nombre"]))}.
            </p>
            <p class="falta">Lo que respondió el municipio; "no se sabe" no es "no".</p>
          <% true -> %>
            <p class="falta">El municipio no aparece en el censo de gobiernos municipales.</p>
        <% end %>

        <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
      </section>
      <.gobierno :if={@gobierno} g={@gobierno} />
      {render_slot(@inner_block)}
    </article>
    """
  end

  # "Atlas de riesgos del municipio o demarcación territorial": en el perfil ya se sabe de quién.
  defp corto(nombre),
    do: String.replace(nombre, ~r/ del municipio o demarcación territorial$/, "")

  # La vigencia viene escrita a mano por cada municipio: un año, "INDEFINIDA" u otra cosa.
  defp vigencia(%{"existio" => "sí", "vigencia" => v}) when is_binary(v) do
    cond do
      String.match?(v, ~r/^\d{4}$/) -> ", vigente hasta #{v}"
      String.upcase(v) == "INDEFINIDA" -> ", sin fecha de término"
      true -> ""
    end
  end

  defp vigencia(_), do: ""

  defp millones(pares), do: Enum.map(pares, fn [c, v] -> [c, round(v / 1_000_000)] end)
end
