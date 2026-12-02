defmodule MapoWeb.PerfilDocumentos.FichaObra do
  @moduledoc """
  La ficha de obra: viviendas, sus servicios y su valor. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def ficha_obra(assigns) do
    assigns = assign(assigns, v: assigns.perfil["vivienda"])

    ~H"""
    <article
      id="doc-vivienda"
      class="documento pegado d-vivienda"
      data-piel="urbanismo"
      aria-labelledby="t-viv"
    >
      <header>
        <h2 id="t-viv">Vivienda</h2>
        <span class="tipo">Ficha de obra</span>
      </header>
      <.nivel perfil={@perfil} de="zona" />

      <%= if @v do %>
        <dl class="casillas">
          <.casilla titulo="Viviendas" valor={vivienda(@perfil, @v["total"])} />
          <.casilla
            titulo="Personas por vivienda"
            valor={if @v["ocupantes"], do: dato(@v["ocupantes"], 2), else: "sin dato"}
          />
          <.casilla
            titulo="Deshabitadas"
            valor={pct(@v["deshabitadas_pct"])}
            nota="de las particulares"
          />
          <.casilla titulo="De uso temporal" valor={vivienda(@perfil, @v["temporales"])} />
        </dl>

        <h3>Viviendas habitadas que tienen</h3>
        <ul class="barras cien">
          <li :for={b <- @v["bienes"]}>
            <span>{b["etiqueta"]}</span>
            <span class="carril"><i :if={b["pct"]} class="barra" style={"width: #{b["pct"]}%"}></i></span>
            <span class="num">{pct(b["pct"])}</span>
          </li>
        </ul>
      <% else %>
        <p class="falta">El censo no tiene viviendas de esta zona.</p>
      <% end %>

      <p class="fuente">INEGI · Censo de Población y Vivienda 2020</p>

      <section :if={p = @v && @v["precio"]} class="anexo" aria-labelledby="t-precio">
        <h3 id="t-precio">Precio de oferta</h3>
        <p class="grande num">${millon(p["mediana"])}</p>
        <p class="falta">
          Mediana entre {p["agebs"]} de {cuantos(p["agebs_zona"], "AGEB", "AGEB")} con anuncios de venta, de ${millon(
            p["bajo"]
          )} a ${millon(p["alto"])}. Es lo que se pide, no lo que se paga.
        </p>
        <p class="fuente">IIEG · anuncios de julio de 2024, por AGEB en Mapo</p>
      </section>

      <section :if={@v && @v["tenencia"] not in [nil, []]} class="anexo" aria-labelledby="t-ten">
        <h3 id="t-ten">Propias y rentadas, 2025</h3>
        <.nivel perfil={@perfil} de="por_municipio" />
        <table class="libro">
          <thead>
            <tr>
              <th>Municipio</th>
              <th class="n">Propias</th>
              <th class="n">Rentadas</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={t <- @v["tenencia"]}>
              <td>{t["nombre"]}</td>
              <td class="n">{pct(t["propias"])}</td>
              <td class="n">{pct(t["rentadas"])}</td>
            </tr>
          </tbody>
        </table>
        <p class="fuente">INEGI · Encuesta Intercensal 2025</p>
      </section>
      {render_slot(@inner_block)}
    </article>
    """
  end

  defp millon(v) when v >= 1_000_000, do: "#{cifra(v / 1_000_000, 2)} millones"
  defp millon(v), do: cifra(round(v))
end
