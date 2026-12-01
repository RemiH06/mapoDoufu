defmodule MapoWeb.PerfilDocumentos.Tarjeta do
  @moduledoc """
  La tarjeta de checador: empleo de la ENOE y del IMSS. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  # Lo del municipio (IMSS) primero; la desocupación es del estado entero.
  def tarjeta(assigns) do
    e = assigns.perfil["empleo_formal"]
    divisiones = if(e, do: Enum.map(e["por_division"], &[&1["nombre"], &1["puestos"]]), else: [])

    assigns =
      assign(assigns,
        e: e,
        datos: assigns.perfil["laboral"],
        divisiones: divisiones,
        maximo: maximo(divisiones)
      )

    ~H"""
    <article
      id="doc-laboral"
      class="documento pegado d-laboral"
      data-piel="laboral"
      aria-labelledby="t-lab"
    >
      <header>
        <h2 id="t-lab">Empleo</h2>
        <span class="tipo">Tarjeta de checador</span>
      </header>
      <.nivel perfil={@perfil} de="municipios" />

      <%= cond do %>
        <% @e && @e["puestos"] > 0 -> %>
          <p>Puestos de trabajo registrados en el IMSS, {mes(@e["periodo"])}</p>

          <p class="sello num">{cifra(@e["puestos"])}</p>

          <dl>
            <dt>Permanentes</dt>
            <dd>{cifra(@e["permanentes"])}</dd>
            <dt>Eventuales</dt>
            <dd>{cifra(@e["eventuales"])}</dd>
            <dt>Salario diario promedio</dt>
            <dd>${dato(@e["salario_diario"], 2)}</dd>
            <dt>Contra un año antes</dt>
            <dd :if={@e["anual"]}>
              {dato(@e["anual"]["variacion"], 2)} % (desde {mes(@e["anual"]["periodo"])})
            </dd>
            <dd :if={!@e["anual"]}>sin dato: falta el mismo mes del año anterior</dd>
          </dl>
          <.barras tipos={@divisiones} maximo={@maximo} />
          <p class="falta">
            Solo empleo formal, en el municipio donde está registrado el patrón (no donde vive
            ni donde trabaja cada persona). El salario es el de cotización, con tope de 25 UMA: {dato(
              @e["parte_rango_tope"],
              1
            )} % de los puestos está en el último rango.
          </p>
        <% @e && @e["puestos_estado_sin_municipio"] > 0 -> %>
          <p class="falta">
            El IMSS no asigna municipio a {cifra(@e["puestos_estado_sin_municipio"])} puestos
            de este estado ({mes(@e["periodo"])}); en la Ciudad de México, a ninguno.
          </p>
        <% @e -> %>
          <p class="falta">
            El IMSS no registra puestos de trabajo en {suyos(@perfil)} ({mes(@e["periodo"])}).
          </p>
        <% true -> %>
          <p class="falta">No hay datos del IMSS cargados para este estado.</p>
      <% end %>

      <dl :if={@datos}>
        <dt>Desocupación del estado</dt>
        <dd>
          {dato(@datos["tasa_desocupacion"], 2)} % ({trimestre(@datos["trimestre"])} trimestre de {@datos[
            "anio"
          ]})
        </dd>
      </dl>

      <p :if={@datos} class="falta">
        La desocupación es del estado entero: la ENOE no es representativa por municipio.
      </p>

      <p :if={!@datos} class="falta">
        {if length(@perfil["zona"]["estados"] || []) > 1,
          do: "La zona toca varios estados: la desocupación de la ENOE va por estado y no se suma.",
          else: "No hay datos de la ENOE cargados para este estado."}
      </p>

      <p class="fuente">IMSS · datos abiertos de asegurados · INEGI · ENOE</p>
      {render_slot(@inner_block)}
    </article>
    """
  end

  defp trimestre(t),
    do:
      Map.get(
        %{"trim1" => "primer", "trim2" => "segundo", "trim3" => "tercer", "trim4" => "cuarto"},
        t,
        t
      )
end
