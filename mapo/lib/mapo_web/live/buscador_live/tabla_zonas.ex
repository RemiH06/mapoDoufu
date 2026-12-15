defmodule MapoWeb.BuscadorLive.TablaZonas do
  @moduledoc """
  La tabla de zonas candidatas, ligada al plano (docs/producto/tablas.md): una
  casilla por renglón, ocultar lo elegido y el apartado "Oculto". Los eventos son
  de `BuscadorLive.Candidatas`.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.TablaLigadaPartes

  alias MapoWeb.BuscadorLive.Candidatas

  attr :zonas, :map, required: true
  attr :tabla, :any, required: true
  attr :zona_vista, :map, default: nil
  attr :con_minutos, :boolean, required: true
  attr :en_mapa?, :boolean, default: false

  def tabla_zonas(assigns) do
    partes = Candidatas.partir(assigns)
    ocultas = length(partes.ocultas)

    assigns =
      assign(assigns,
        partes: partes,
        n_ocultas: ocultas,
        todas?:
          partes.listadas != [] and
            Enum.all?(partes.listadas, &(&1["cvegeo"] in assigns.tabla.elegidas))
      )

    ~H"""
    <%!-- Con tabindex: al ocultar, el botón se apaga y el foco regresa aquí. --%>
    <p id="zonas-cuenta" class="tabla-cuenta" tabindex="-1" role="status" data-lamina-nota={@en_mapa?}>
      <b class="num">{cifra(@zonas["total_candidatas"])}</b>
      de {cifra(@zonas["total"])} AGEB cumplen {if @con_minutos,
        do: "los dos criterios",
        else: "el criterio"}{if @n_ocultas > 0, do: ", #{cuantas(@n_ocultas)}"}.
    </p>

    <.acciones
      :if={@partes.listadas != []}
      id="zonas"
      evento="tabla_"
      tabla={@tabla}
      pista="Marca un renglón o toca su zona en el plano."
    />

    <table :if={@partes.listadas != []} class="cifras tabla-ligada">
      <thead>
        <tr>
          <th>
            <label>
              <input
                type="checkbox"
                id="zonas-todas"
                checked={@todas?}
                phx-click="tabla_todas"
                aria-label="Elegir todas las de la lista"
              /> Zona
            </label>
          </th>

          <th class="num">{@zonas["etiqueta"]}</th>

          <th :if={@con_minutos} class="num">Min.</th>

          <th :if={!@en_mapa?}><span class="sr-only">Ver en el plano</span></th>
        </tr>
      </thead>

      <tbody>
        <tr
          :for={f <- @partes.listadas}
          id={"zona-#{f["cvegeo"]}"}
          class={[
            f["cvegeo"] in @tabla.elegidas && "elegida",
            @zona_vista && @zona_vista["cvegeo"] == f["cvegeo"] && "vista"
          ]}
        >
          <td>
            <label>
              <input
                type="checkbox"
                id={"elegir-#{f["cvegeo"]}"}
                checked={f["cvegeo"] in @tabla.elegidas}
                phx-click="tabla_elegir"
                phx-value-clave={f["cvegeo"]}
              /> {nombre(f)}
            </label>
          </td>

          <td class="num">{cifra(f["valor"])}</td>

          <td :if={@con_minutos} class="num">{cifra(f["minutos"], 1)}</td>

          <td :if={!@en_mapa?}>
            <button
              type="button"
              class="enlace"
              phx-click="ver_zona"
              phx-value-cvegeo={f["cvegeo"]}
              aria-label={"Ver #{f["municipio"]} #{f["ageb"]} en el plano"}
            >
              Ver
            </button>
          </td>
        </tr>
      </tbody>
    </table>

    <p :if={@partes.visibles > length(@partes.listadas)} class="leyenda">
      Se listan {length(@partes.listadas)}; en el plano van todas, con borde.
    </p>

    <.ocultas id="zonas" evento="tabla_" tabla={@tabla} filas={ocultas_de(@partes)} />
    """
  end

  defp ocultas_de(partes) do
    for(f <- partes.ocultas, do: %{clave: f["cvegeo"], nombre: nombre(f), cifra: f["valor"]}) ++
      for clave <- partes.ausentes do
        %{clave: clave, nombre: "AGEB #{clave}", nota: "con estos criterios no cumple"}
      end
  end

  defp nombre(f), do: "#{f["municipio"]} · #{f["ageb"]}"
end
