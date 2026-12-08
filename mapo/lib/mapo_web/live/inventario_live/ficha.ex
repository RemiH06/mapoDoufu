defmodule MapoWeb.InventarioLive.Ficha do
  @moduledoc """
  La ficha de `/datos`: las fuentes del catálogo por tema, cada una con lo que tiene
  en el lugar o lo que le falta. Sin totales entre fuentes (docs/producto/datos.md).
  """

  use Phoenix.Component

  import MapoWeb.Cifras

  alias MapoWeb.InventarioLive.Usos

  attr :ficha, :map, required: true
  attr :catalogo, :map, required: true
  attr :fuente, :string, required: true
  attr :nivel, :atom, required: true
  attr :cve_ent, :string, default: nil
  attr :cve_mun, :string, default: nil

  def lista(assigns) do
    assigns =
      assign(assigns,
        por_clave: Map.new(assigns.ficha["fuentes"], &{&1["clave"], &1}),
        calculado: calculado(assigns.ficha["calculado_en"])
      )

    ~H"""
    <div id="ficha" class="inv-ficha" aria-live="polite">
      <section :for={tema <- @catalogo.temas} class="inv-tema">
        <h2>{tema}</h2>
        <ul>
          <li
            :for={f <- @catalogo.fuentes}
            :if={f["tema"] == tema}
            id={"fuente-#{f["clave"]}"}
            class={["inv-fuente", is_nil(@por_clave[f["clave"]]["alcance"]) && "falta"]}
          >
            <button
              type="button"
              class="enlace"
              phx-click="pintar"
              phx-value-fuente={f["clave"]}
              aria-pressed={to_string(@fuente == f["clave"])}
              title="Pintar el plano con esta fuente"
            >
              {f["nombre"]}
            </button>
            <span class="inv-estado">{estado(@por_clave[f["clave"]], f, @nivel)}</span>
            <span class="procedencia">{procedencia(f, @por_clave[f["clave"]])}</span>
            <span
              :if={@por_clave[f["clave"]]["alcance"] && usos(f, @cve_ent, @cve_mun) != []}
              class="inv-usos"
            >
              Se usa en
              <.link :for={{texto, ruta} <- usos(f, @cve_ent, @cve_mun)} navigate={ruta}>
                {texto}
              </.link>
            </span>
          </li>
        </ul>
      </section>
      <p :if={@calculado} class="secundario">Revisado el {@calculado}, después de la última carga.</p>
    </div>
    """
  end

  @unidades %{"ageb" => "AGEB urbanas", "manzana" => "manzanas", "municipio" => "municipios"}

  @doc "Lo que tiene una fuente en el lugar, en palabras."
  def estado(%{"alcance" => "pais"}, _f, _nivel), do: "Capa de todo el país"

  def estado(%{"alcance" => "estado", "con" => con}, %{"nivel" => "registros", "unidad" => u}, _),
    do: "#{cifra(con)} #{u} en el estado"

  def estado(%{"alcance" => "estado"}, _f, _nivel), do: "Del estado entero"

  def estado(%{"alcance" => "lugar", "con" => con, "total" => total}, _f, :pais),
    do: "En #{con} de #{total} estados"

  def estado(%{"alcance" => "lugar", "con" => con}, %{"nivel" => "registros", "unidad" => u}, _),
    do: "#{cifra(con)} #{u}"

  def estado(%{"alcance" => "lugar"}, %{"nivel" => "estado"}, _), do: "Hay, del estado entero"
  def estado(%{"alcance" => "lugar"}, %{"nivel" => "municipio"}, :municipio), do: "Hay"

  def estado(%{"alcance" => "lugar", "con" => con, "total" => total}, %{"nivel" => n}, _),
    do: "#{cifra(con)} de #{cifra(total)} #{@unidades[n]} (#{por_ciento(con, total)})"

  def estado(_, _f, :pais), do: "No cargada"
  def estado(%{"en_estado" => true}, _f, :municipio), do: "Sin dato aquí; sí hay en el estado"
  def estado(_, _f, _nivel), do: "No cargada en este estado"

  defp por_ciento(_con, total) when total in [nil, 0], do: "sin marco"
  defp por_ciento(con, total) when con == total, do: "100 %"
  defp por_ciento(con, total) when con * 100 < total, do: "menos de 1 %"
  defp por_ciento(con, total), do: "#{min(floor(con * 100 / total), 99)} %"

  defp procedencia(f, fila) do
    [f["origen"], fila["cargada"] && "cargada el #{fecha(fila["cargada"])}"]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
    |> Kernel.<>(if f["nota"], do: ". #{f["nota"]}", else: "")
  end

  defp usos(f, cve_ent, cve_mun), do: Usos.enlaces(f["clave"], cve_ent, cve_mun)

  defp calculado(nil), do: nil

  defp calculado(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, dt, _} -> fecha(dt)
      _ -> nil
    end
  end
end
