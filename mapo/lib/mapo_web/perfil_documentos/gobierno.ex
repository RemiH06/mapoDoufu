defmodule MapoWeb.PerfilDocumentos.Gobierno do
  @moduledoc """
  Catastro, predial y protección civil del Censo Nacional de Gobiernos Municipales 2025,
  como anexos de la cuenta pública (`MapoWeb.PerfilDocumentos.Cuenta`). Cada cifra es lo
  que declaró el municipio; si no dio cifra, se dice su respuesta ("no se sabe",
  "información no disponible"), nunca cero.
  """

  use MapoWeb, :html

  import MapoWeb.PerfilDocumentos

  attr :g, :map, required: true

  def gobierno(%{g: %{"varios" => true}} = assigns) do
    ~H"""
    <section class="anexo" aria-labelledby="t-cat">
      <h3 id="t-cat">Catastro y predial, {@g["anio"]}</h3>
      <dl>
        <dt>Predios en el padrón</dt>
        <dd>{suma(@g, "predios_padron", 0)}</dd>
        <dt>Predial cobrado</dt>
        <dd>{suma(@g, "predial_recaudado", :millones)}</dd>
        <dt :if={@g["predial_cobra"]["el estado"]}>Lo cobra el estado</dt>
        <dd :if={@g["predial_cobra"]["el estado"]}>
          en {@g["predial_cobra"]["el estado"]} de {@g["municipios"]} municipios
        </dd>
      </dl>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    <section class="anexo" aria-labelledby="t-pc">
      <h3 id="t-pc">Protección civil, {@g["anio"]}</h3>
      <dl>
        <dt>Personal de las unidades municipales</dt>
        <dd>{suma(@g, "pc_personal", 0)}</dd>
        <dt>Eventos atendidos</dt>
        <dd>{suma(@g, "pc_eventos", 0)}</dd>
      </dl>
      <p class="falta">Suma de los municipios que dieron cifra; entre paréntesis, cuántos fueron.</p>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    <section class="anexo" aria-labelledby="t-agua">
      <h3 id="t-agua">Agua y basura, {@g["anio"]}</h3>
      <dl>
        <dt>Tomas con medidor que se cobra</dt>
        <dd>{suma(@g, "tomas_servicio_medido", 0)}</dd>
        <dt>Tomas con cuota fija</dt>
        <dd>{suma(@g, "tomas_cuota_fija", 0)}</dd>
        <dt>Plantas de tratamiento operando</dt>
        <dd>{suma(@g, "plantas_tratamiento_operando", 0)}</dd>
        <dt>Descargas de drenaje sin tratar</dt>
        <dd>{suma(@g, "descargas_sin_tratar", 0)}</dd>
        <dt>Basura recolectada, toneladas al día</dt>
        <dd>{suma(@g, "basura_ton_dia", 0)}</dd>
      </dl>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    """
  end

  def gobierno(%{g: %{"datos" => _}} = assigns) do
    ~H"""
    <section class="anexo" aria-labelledby="t-cat">
      <h3 id="t-cat">Catastro y predial, {@g["anio"]}</h3>
      <dl>
        <dt>Predios en el padrón</dt>
        <dd>{uno(@g, "predios_padron", 0)}</dd>
        <dt>Predios actualizados en el año</dt>
        <dd>{uno(@g, "predios_actualizados_pct", :pct)}</dd>
        <dt>Predial esperado (ley de ingresos)</dt>
        <dd>{uno(@g, "predial_programado", :millones)}</dd>
        <dt>Predial cobrado</dt>
        <dd>{uno(@g, "predial_recaudado", :millones)}</dd>
        <dt>Lo cobra</dt>
        <dd>{uno(@g, "predial_cobra", nil)}</dd>
        <dt>Valor catastral contra el comercial</dt>
        <dd>{uno(@g, "valor_catastral_pct", :pct)}</dd>
      </dl>
      <p :if={@g["predial_no_cuadra"]} class="falta">
        El predial esperado y el cobrado no cuadran con el porcentaje de recaudación que declaró el municipio ({uno(
          @g,
          "predial_recaudacion_pct",
          :pct
        )}): alguna de las tres cifras está mal capturada.
      </p>
      <p class="falta">Lo que declaró el municipio; el valor catastral es su promedio estimado.</p>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    <section class="anexo" aria-labelledby="t-pc">
      <h3 id="t-pc">Protección civil, {@g["anio"]}</h3>
      <dl>
        <dt>Personal de la unidad municipal</dt>
        <dd>
          {uno(@g, "pc_personal", 0)}{mujeres(@g)}
        </dd>
        <dt>Eventos atendidos</dt>
        <dd>{uno(@g, "pc_eventos", 0)}</dd>
      </dl>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    <section class="anexo" aria-labelledby="t-agua">
      <h3 id="t-agua">Agua y basura, {@g["anio"]}</h3>
      <dl>
        <dt>Población con agua de la red</dt>
        <dd>{uno(@g, "agua_cobertura_pct", :pct)}</dd>
        <dt>Prestadores del servicio de agua</dt>
        <dd>{uno(@g, "agua_prestadores", 0)}</dd>
        <dt>Tomas con medidor que se cobra</dt>
        <dd>{uno(@g, "tomas_servicio_medido", 0)}</dd>
        <dt>Tomas con cuota fija</dt>
        <dd>{uno(@g, "tomas_cuota_fija", 0)}</dd>
        <dt>Plantas de tratamiento operando</dt>
        <dd>{uno(@g, "plantas_tratamiento_operando", 0)}{litros(@g, "tratamiento_ls")}</dd>
        <dt>Descargas de drenaje sin tratar</dt>
        <dd>{uno(@g, "descargas_sin_tratar", 0)}{litros(@g, "descargas_sin_tratar_ls")}</dd>
        <dt>Población con recolección de basura</dt>
        <dd>{uno(@g, "basura_cobertura_pct", :pct)}</dd>
        <dt>Basura recolectada, toneladas al día</dt>
        <dd>{uno(@g, "basura_ton_dia", 1)}</dd>
      </dl>
      <p class="falta">
        Lo que declaró el municipio. "Sin dato" en plantas o descargas: el municipio no reportó ninguna, que no es lo mismo que decir cero.
      </p>
      <p class="fuente">INEGI · Censo Nacional de Gobiernos Municipales 2025</p>
    </section>
    """
  end

  def gobierno(assigns) do
    ~H"""
    <p :if={@g["sin_dato"]} class="falta">
      El municipio no aparece en el censo de gobiernos municipales (catastro y protección civil).
    </p>
    """
  end

  defp uno(g, variable, formato) do
    case g["datos"][variable] do
      %{"valor" => v} when is_number(v) -> formatear(v, formato)
      %{"respuesta" => r} when is_binary(r) -> r
      _ -> "sin dato"
    end
  end

  defp formatear(v, :pct), do: pct(v)
  defp formatear(v, :millones), do: "#{dato(v / 1_000_000, 1)} millones"
  defp formatear(v, decimales), do: dato(v, decimales)

  defp suma(g, variable, decimales) do
    %{"valor" => v, "reportaron" => n} = g["sumas"][variable]

    if is_number(v),
      do: "#{formatear(v, decimales)} (#{n} de #{g["municipios"]} municipios)",
      else: "ningún municipio dio cifra"
  end

  defp litros(g, variable) do
    case g["datos"][variable] do
      %{"valor" => v} when is_number(v) -> ", #{dato(v, 0)} l/s"
      _ -> ""
    end
  end

  defp mujeres(g) do
    case g["datos"]["pc_personal_mujeres"] do
      %{"valor" => m} when is_number(m) -> ", #{dato(m, 0)} mujeres"
      _ -> ""
    end
  end
end
