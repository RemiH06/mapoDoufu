defmodule MapoWeb.BuscadorLive.Economia do
  @moduledoc """
  El tamaño del sector SCIAN del rubro en los Censos Económicos 2024 (datos de 2023), debajo
  del conteo de DENUE en `/buscador` (docs/producto/buscador.md): unidades, personal ocupado,
  su parte del personal de todos los sectores y valor agregado, sumados en los municipios
  de la pregunta. Es el sector entero, no solo el rubro: los Censos Económicos se cargan por
  sector (docs/fuentes/censos-economicos.md).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  attr :economia, :map, required: true

  def economia(assigns) do
    ~H"""
    <section class="economia-sector" aria-labelledby="t-economia">
      <h3 id="t-economia">El sector entero en los Censos Económicos</h3>
      <table class="cifras">
        <thead>
          <tr>
            <th>Sector SCIAN</th>
            <th class="num">Unidades</th>
            <th class="num">Personal</th>
            <th class="num">del personal</th>
            <th class="num">Valor agregado</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={s <- @economia["sectores"]}>
            <td>{s["nombre"]}</td>
            <td class="num">{reservado(s["unidades"])}</td>
            <td class="num">{reservado(s["personal"])}</td>
            <td class="num">{if p = s["pct_personal"], do: "#{cifra(p, 1)} %", else: "sin dato"}</td>
            <td class="num">
              {if v = s["valor_agregado"], do: "#{cifra(round(v))} mdp", else: "sin dato"}
            </td>
          </tr>
        </tbody>
      </table>
      <p class="leyenda">
        INEGI, Censos Económicos 2024, datos de {@economia["anio"]}, en millones de pesos. Es el sector SCIAN completo, no solo el rubro.
        <span :if={Enum.any?(@economia["sectores"], &(&1["reservados"] > 0))}>
          INEGI reserva el personal y el valor agregado de algún municipio para no identificar empresas: ahí no se suma.
        </span>
      </p>
    </section>
    """
  end

  defp reservado(nil), do: "reservado"
  defp reservado(v), do: cifra(round(v))
end
