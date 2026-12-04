defmodule MapoWeb.PerfilDocumentos.BitacoraNormales do
  @moduledoc """
  Las normales 1902-2011 y los extremos por estación de INEGI en la bitácora de campo
  (`MapoWeb.PerfilDocumentos.Bitacora`), dentro del clima de referencia. Las normales
  son de los municipios o del estado de la zona, como ERA5; los extremos, de las
  estaciones del SMN de registro más largo dentro de la zona o a menos de 10 km. Ver
  docs/fuentes/inegi-climas.md.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras, only: [cifra: 1, cifra: 2]
  import MapoWeb.PerfilDocumentos, only: [nivel: 1]

  @indices [
    {"su25", "Días de más de 25 °C", "días"},
    {"tr20", "Noches de más de 20 °C", "días"},
    {"wsdi", "Días en rachas de calor", "días"},
    {"fdo", "Días con helada", "días"},
    {"cdd", "Racha seca más larga", "días"},
    {"r20mm", "Días con más de 20 mm", "días"},
    {"prcptot", "Lluvia del año", "mm"}
  ]

  attr :n, :map, default: nil
  attr :perfil, :map, required: true
  attr :de, :string, required: true, doc: "municipio o estado, el nivel de ERA5 y de las normales"

  def normales(assigns) do
    assigns = assign(assigns, renglones: assigns.n && renglones(assigns.n))

    ~H"""
    <div :if={@renglones} id="amb-normales">
      <h3>Normales 1902-2011</h3>
      <.nivel perfil={@perfil} de={if @de == "municipio", do: "municipios", else: "estado"} />
      <dl class="fichas">
        <div :for={{titulo, texto} <- @renglones}>
          <dt>{titulo}</dt>
          <dd>{texto}</dd>
        </div>
      </dl>
    </div>
    """
  end

  defp renglones(n) do
    [
      {"Temperatura", temperatura(n)},
      {"Lluvia", lluvia(n)},
      {"Régimen", regimen(n)}
    ]
    |> Enum.reject(fn {_, t} -> t in [nil, ""] end)
  end

  defp temperatura(%{"temperatura_media" => t} = n) do
    "#{cifra(t["valor"], 1)} °C de media#{rango(t, "°C")}; el mes más cálido, #{mes(n["mes_calido"])} (#{cifra(n["temperatura_mes_calido"]["valor"], 1)} °C), y el más frío, #{mes(n["mes_frio"])} (#{cifra(n["temperatura_mes_frio"]["valor"], 1)} °C)"
  end

  defp temperatura(_), do: nil

  defp lluvia(%{"lluvia_anual" => l} = n) do
    "#{cifra(round(l["valor"]))} mm al año#{rango(l, "mm")}; el mes más lluvioso, #{mes(n["mes_lluvioso"])} (#{cifra(round(n["lluvia_mes_lluvioso"]["valor"]))} mm), y el más seco, #{mes(n["mes_seco"])} (#{cifra(round(n["lluvia_mes_seco"]["valor"]))} mm); #{cifra(n["lluvia_invernal"]["valor"], 1)} % en invierno"
  end

  defp lluvia(_), do: nil

  defp regimen(n) do
    [
      clase(n["epoca_lluvias"], &"lluvias de #{&1}"),
      clase(n["oscilacion"], & &1),
      clase(n["marcha_ganges"], & &1)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("; ")
  end

  defp rango(%{"minimo" => a, "maximo" => b}, u) when a != b,
    do:
      " (de #{cifra(a, if(u == "mm", do: 0, else: 1))} a #{cifra(b, if(u == "mm", do: 0, else: 1))} #{u} en la zona)"

  defp rango(_, _), do: ""

  # La clase que más pesa; si otra pasa de 25 %, también.
  defp mes(%{"clases" => clases}), do: clases |> partes() |> Enum.join(" o ")
  defp mes(_), do: "sin dato"

  defp clase(nil, _), do: nil
  defp clase(%{"clases" => clases}, texto), do: clases |> partes() |> Enum.map_join(" o ", texto)

  defp partes([[primera, _] | resto]),
    do: [primera | for([c, pct] <- resto, pct >= 25, do: c)]

  attr :e, :list, default: []

  def extremos(assigns) do
    assigns = assign(assigns, indices: @indices)

    ~H"""
    <div :if={@e != []} id="amb-extremos">
      <h3>Extremos en las estaciones</h3>
      <p class="nivel">
        Estaciones del SMN dentro de la zona o a menos de 10 km, las de registro más largo
      </p>
      <div class="tabla-ancha">
        <table class="libro extremos">
          <thead>
            <tr>
              <th>Al año</th>
              <th :for={s <- @e} class="n">{s["nombre"]}<small>{s["inicio"]} a {s["fin"]}</small></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{clave, nombre, unidad} <- @indices}>
              <td>{nombre} <small>{unidad}</small></td>
              <td :for={s <- @e} class="n">{celda(s["indices"][clave])}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="falta">
        Promedio de los años de registro; abajo, cuánto cambió en todo el registro, con la prueba de INEGI al 95 %. Un índice que casi no pasa, o que pasa casi todos los días, no lleva tendencia.
      </p>
      <p class="fuente">INEGI · índices de extremos climáticos por estación, registros hasta 2012</p>
    </div>
    """
  end

  defp celda(nil), do: "sin dato"

  defp celda(i) do
    assigns = %{
      promedio: cifra(round(i["promedio"] || 0)),
      nota: nota(i)
    }

    ~H"""
    {@promedio}<small>{@nota}</small>
    """
  end

  defp nota(%{"tendencia" => nil}), do: "sin tendencia"

  defp nota(%{"cambio" => c, "tendencia" => t}),
    do: "#{if c >= 0, do: "+"}#{cifra(round(c))}, #{t}"
end
