defmodule MapoWeb.MapaLive.Demanda do
  @moduledoc """
  El contexto de demanda en la cinta del acetato "Transporte público" de `/mapa`
  (docs/producto/transporte.md): cómo llega al trabajo la gente de cada municipio de la
  zona, de la Encuesta Intercensal 2025. Es la misma tabla del perfil (hoja de ruta),
  más corta: un municipio por renglón, sin sumarlos.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  attr :filas, :list, required: true

  def demanda(assigns) do
    ~H"""
    <div class="cinta-demanda" id="transporte-demanda">
      <p class="cinta-texto">Cómo llega la gente al trabajo, 2025 (cada municipio por separado):</p>
      <table class="cifras">
        <thead>
          <tr>
            <th>Municipio</th>
            <th class="num" title="Camión, autobús, combi o colectivo">Camión</th>
            <th class="num" title="Tarda más de una hora">+1 h</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={m <- @filas}>
            <td>{m["nombre"]}</td>
            <td class="num">{pct(m["trabajo_camion"])}</td>
            <td class="num">{pct(m["trabajo_mas_1h"])}{if poco_preciso?(m["cv_mas_1h"]), do: "*"}</td>
          </tr>
        </tbody>
      </table>
      <p class="cinta-demanda-nota">
        Camión (con autobús, combi y colectivo): de cada 100 que se trasladan; una persona puede usar más de un medio. Más de 1 h: de cada 100 personas ocupadas de 12 años y más. INEGI, Encuesta Intercensal 2025: es muestra, * marca un coeficiente de variación mayor a 15 %.
      </p>
    </div>
    """
  end

  defp pct(nil), do: "sin dato"
  defp pct(v), do: "#{cifra(v, 1)} %"

  defp poco_preciso?(cv), do: is_number(cv) and cv > 15
end
