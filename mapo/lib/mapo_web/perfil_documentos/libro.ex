defmodule MapoWeb.PerfilDocumentos.Libro do
  @moduledoc """
  El libro mayor: negocios de DENUE por sector y tamaño. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def libro(assigns) do
    c = assigns.perfil["comercio"]
    total = (c && c["total_negocios"]) || 0
    clases = (c && c["top_clases_actividad"]) || []
    sectores = (c && c["sectores"]) || []
    d = assigns.perfil["demografia"]

    assigns =
      assign(assigns,
        c: c,
        total: total,
        clases: clases,
        sectores: Enum.take(sectores, 8),
        otros: sectores |> Enum.drop(8) |> Enum.map(&List.last/1) |> Enum.sum(),
        maximo: maximo(sectores),
        resto: total - Enum.sum(Enum.map(clases, &List.last/1)),
        por_mil: if(d && (d["pobtot"] || 0) >= 100, do: 1000 * total / d["pobtot"]),
        economia: assigns.perfil["economia"]
      )

    ~H"""
    <article
      id="doc-comercio"
      class="documento pegado d-comercio"
      data-piel="comercio"
      aria-labelledby="t-com"
    >
      <header>
        <h2 id="t-com">Negocios</h2>
        <span class="tipo">Libro mayor</span>
      </header>
      <.nivel perfil={@perfil} de="zona" />

      <%= cond do %>
        <% is_nil(@c) -> %>
          <p class="falta">El DENUE de este estado no está cargado en Mapo.</p>
        <% @total == 0 -> %>
          <p class="falta">El DENUE no registra negocios en esta zona.</p>
        <% true -> %>
          <p>
            <span class="num grande">{cifra(@total)}</span>
            negocios{if @por_mil, do: ", #{cifra(@por_mil)} por cada mil habitantes"}
          </p>

          <div class="dos">
            <div>
              <h3>Por sector</h3>
              <ul class="barras">
                <li :for={[sector, n] <- @sectores}>
                  <span>{sector}</span>
                  <span class="carril"><i class="barra" style={"width: #{n / @maximo * 100}%"}></i></span>
                  <span class="num">{cifra(n)} <small>{pct(n / @total * 100)}</small></span>
                </li>
                <li :if={@otros > 0} class="resto">
                  <span>Los demás sectores</span>
                  <span class="carril"></span>
                  <span class="num">{cifra(@otros)} <small>{pct(@otros / @total * 100)}</small></span>
                </li>
              </ul>

              <h3 :if={@c["estratos"] != []}>Por personas que trabajan ahí</h3>
              <.tramos
                :if={@c["estratos"] != []}
                partes={
                  for [e, n] <- agrupar_estratos(@c["estratos"]),
                      do: {e, n, cuantos(n, "negocio", "negocios")}
                }
                etiqueta="Negocios por tamaño"
              />
            </div>
            <div>
              <h3>Los giros más comunes</h3>
              <table class="libro">
                <tbody>
                  <tr :for={[clase, n] <- @clases}>
                    <td>{clase}</td>
                    <td class="n">{cifra(n)}</td>
                    <td class="n">{pct(n / @total * 100)}</td>
                  </tr>
                </tbody>
                <tfoot>
                  <tr class="resto">
                    <td>Los demás giros</td>
                    <td class="n">{cifra(@resto)}</td>
                    <td class="n">{pct(@resto / @total * 100)}</td>
                  </tr>
                  <tr class="total">
                    <td>Total registrado</td>
                    <td class="n">{cifra(@total)}</td>
                    <td></td>
                  </tr>
                </tfoot>
              </table>
            </div>
          </div>
      <% end %>

      <p class="fuente">INEGI · DENUE</p>

      <section :if={@economia} class="anexo" aria-labelledby="t-ce">
        <h3 id="t-ce">Tamaño de la economía, {@economia["anio_datos"] || 2023}</h3>
        <.nivel perfil={@perfil} de="municipios" />

        <%= if t = @economia["total"] do %>
          <div class="dos">
            <table class="libro">
              <tbody>
                <tr :for={
                  {nombre, clave} <- [
                    {"Unidades económicas", "ue"},
                    {"Personal ocupado", "personal"},
                    {"Remuneraciones (millones de pesos)", "remuneraciones"},
                    {"Ingresos (millones de pesos)", "ingresos"},
                    {"Valor agregado (millones de pesos)", "vacb"}
                  ]
                }>
                  <td>{nombre}</td>
                  <td class="n">{entero(t[clave])}</td>
                </tr>
              </tbody>
            </table>

            <table :if={@economia["sectores"] != []} class="libro">
              <thead>
                <tr>
                  <th>Sector (parte del personal)</th>
                  <th class="n">Personal</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={s <- Enum.take(@economia["sectores"], 5)}>
                  <td>{s["nombre"]} ({parte(s["personal"], t["personal"])})</td>
                  <td class="n">{entero(s["personal"])}</td>
                </tr>
              </tbody>
            </table>
          </div>

          <p :if={@economia["reservados"] > 0} class="falta">
            INEGI reserva el personal de {cuantos(@economia["reservados"], "sector", "sectores")} con pocas unidades: no se cuentan como cero.
          </p>
        <% else %>
          <p class="falta">Los Censos Económicos no publican este municipio.</p>
        <% end %>

        <p class="fuente">INEGI · Censos Económicos 2024</p>
      </section>
      {render_slot(@inner_block)}
    </article>
    """
  end

  # DENUE trae siete estratos; tres dicen lo mismo en menos tinta.
  defp agrupar_estratos(estratos) do
    de = fn textos ->
      for [e, n] <- estratos, String.starts_with?(e, textos), reduce: 0, do: (s -> s + n)
    end

    [
      ["Hasta 5", de.(["0 a 5"])],
      ["De 6 a 30", de.(["6 a 10", "11 a 30"])],
      ["De 31 a 250", de.(["31 a 50", "51 a 100", "101 a 250"])],
      ["Más de 250", de.(["251"])]
    ]
  end

  # Conteos y millones que llegan como flotantes de mapo_core; null es reservado.
  defp entero(nil), do: "reservado"
  defp entero(x), do: cifra(round(x))

  defp parte(nil, _total), do: "reservado"
  defp parte(_n, total) when total in [nil, 0, +0.0], do: "sin dato"
  defp parte(n, total), do: "#{cifra(n / total * 100)} %"
end
