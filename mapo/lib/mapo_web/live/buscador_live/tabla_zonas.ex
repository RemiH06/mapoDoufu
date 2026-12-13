defmodule MapoWeb.BuscadorLive.TablaZonas do
  @moduledoc """
  La tabla de zonas candidatas, ligada al plano (docs/producto/tablas.md): una
  casilla por renglón, ocultar lo elegido y el apartado "Oculto". Los eventos son
  de `BuscadorLive.Candidatas`.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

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
        elegidas: MapSet.size(assigns.tabla.elegidas),
        todas?:
          partes.listadas != [] and
            Enum.all?(partes.listadas, &(&1["cvegeo"] in assigns.tabla.elegidas))
      )

    ~H"""
    <%!-- Con tabindex: al ocultar, el botón se apaga y el foco regresa aquí. --%>
    <p id="zonas-cuenta" tabindex="-1" role="status" data-lamina-nota={@en_mapa?}>
      <b class="num">{cifra(@zonas["total_candidatas"])}</b>
      de {cifra(@zonas["total"])} AGEB cumplen {if @con_minutos,
        do: "los dos criterios",
        else: "el criterio"}{if @n_ocultas > 0, do: ", #{cuantas(@n_ocultas)}"}.
    </p>

    <div :if={@partes.listadas != []} class="tabla-acciones">
      <button
        type="button"
        class="enlace"
        phx-click={JS.push("tabla_ocultar") |> JS.focus(to: "#zonas-cuenta")}
        disabled={@elegidas == 0}
      >
        Ocultar{if @elegidas > 0, do: " #{@elegidas}"}
      </button>
      <button
        :if={@elegidas > 0}
        type="button"
        class="enlace"
        phx-click={JS.push("tabla_soltar") |> JS.focus(to: "#zonas-cuenta")}
      >
        Quitar la selección
      </button>
      <span :if={@elegidas == 0} class="leyenda">Marca un renglón o toca su zona en el plano.</span>
    </div>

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

    <.ocultas :if={MapSet.size(@tabla.ocultas) > 0} partes={@partes} tabla={@tabla} />
    """
  end

  attr :partes, :map, required: true
  attr :tabla, :any, required: true

  # Como una papelera que no se vacía: se ve qué hay sin regresarlo a la tabla.
  defp ocultas(assigns) do
    ~H"""
    <div class="ocultas">
      <button
        type="button"
        class="ocultas-titulo"
        phx-click="tabla_desplegar"
        aria-expanded={to_string(@tabla.abierta?)}
        aria-controls="zonas-ocultas"
      >
        <.icon name="hero-eye-slash" class="size-4" /> Oculto ({MapSet.size(@tabla.ocultas)})
      </button>

      <div :if={@tabla.abierta?} id="zonas-ocultas">
        <ul>
          <li :for={f <- @partes.ocultas}>
            {nombre(f)} · <span class="num">{cifra(f["valor"])}</span>
            <.mostrar clave={f["cvegeo"]} nombre={nombre(f)} />
          </li>

          <li :for={clave <- @partes.ausentes}>
            AGEB {clave} <span class="leyenda">(con estos criterios no cumple)</span>
            <.mostrar clave={clave} nombre={"AGEB #{clave}"} />
          </li>
        </ul>

        <button
          type="button"
          class="enlace"
          phx-click={JS.push("tabla_mostrar") |> JS.focus(to: "#zonas-cuenta")}
        >
          Mostrar todo
        </button>
      </div>

      <p :if={!Candidatas.en_enlace?(@tabla.ocultas)} class="leyenda">
        Son más de {Candidatas.max_en_enlace()}: el enlace no lleva lo oculto. Para conservarlo,
        guárdalo en un mapa.
      </p>
    </div>
    """
  end

  attr :clave, :string, required: true
  attr :nombre, :string, required: true

  defp mostrar(assigns) do
    ~H"""
    <button
      type="button"
      class="enlace"
      phx-click={JS.push("tabla_mostrar") |> JS.focus(to: "#zonas-cuenta")}
      phx-value-clave={@clave}
      aria-label={"Mostrar #{@nombre}"}
    >
      Mostrar
    </button>
    """
  end

  defp nombre(f), do: "#{f["municipio"]} · #{f["ageb"]}"

  defp cuantas(1), do: "1 oculta"
  defp cuantas(n), do: "#{cifra(n)} ocultas"
end
