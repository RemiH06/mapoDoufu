defmodule MapoWeb.BuscadorLive.Zonas do
  @moduledoc """
  Patrón del rubro y zonas candidatas en la respuesta de /buscador
  (docs/producto/buscador.md): si los negocios se agrupan, dónde están los
  focos y qué zonas cumplen cada criterio. También cómo se nombra lo que se
  cuenta (negocios o unidades) y con qué se midieron los minutos.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  attr :patron, :map, default: nil
  attr :error, :string, default: nil
  attr :cifras, :map, required: true

  # Qué hace el rubro, sin decir si conviene (RNF5): se compara contra los
  # mismos negocios reetiquetados al azar, porque el comercio ya se junta.
  def patron(assigns) do
    assigns = assign(assigns, focos_listados: 5)

    ~H"""
    <section class="patron" aria-labelledby="patron-titulo">
      <h3 id="patron-titulo">Patrón del rubro</h3>

      <p :if={@error} class="aviso">{@error}</p>

      <p :if={is_nil(@patron) and is_nil(@error)} class="consultando-zonas">
        Comparando con {@cifras["unidad"] || "negocios"} al azar, tarda unos segundos.
      </p>

      <%= if @patron do %>
        <p :if={@patron["nota"]} class="leyenda">{@patron["nota"]}</p>

        <%= if a = @patron["agrupacion"] do %>
          <p>
            <b>{veredicto(a["patron"])}</b>
            Cada {singular(@cifras)} tiene otro del rubro a
            <b class="num">{cifra(a["distancia_m"])} m</b>
            en promedio; si fueran {unidad(@cifras)} cualesquiera de estos municipios, a
            <span class="num">{cifra(a["al_azar_m"])} m</span>
            (de {cifra(Enum.at(a["al_azar_rango_m"], 0))} a {cifra(Enum.at(a["al_azar_rango_m"], 1))} en {@patron[
              "sorteos"
            ]} sorteos).
          </p>
        <% end %>

        <p :if={pl = @patron["plazas"]}>
          En plaza, mercado o edificio comercial: <b class="num">{porciento(pl["rubro"])}</b>
          del rubro, <span class="num">{porciento(pl["todos"])}</span>
          de todos{plazas(pl["patron"])}.
          <span :if={pl["tipos"] != []} class="leyenda">
            Sobre todo {Enum.map_join(
              pl["tipos"],
              ", ",
              &"#{String.downcase(&1["tipo"])} (#{&1["negocios"]})"
            )}.
          </span>
        </p>

        <p :if={@patron["junto_a"] != []}>
          Su vecino más cercano es, más de lo esperado: {Enum.map_join(
            @patron["junto_a"],
            ", ",
            &"#{&1["nombre"]} (#{cifra(&1["cociente"], 1)} veces)"
          )}.
        </p>

        <%= if @patron["focos"]["total"] > 0 do %>
          <p>
            <b class="num">{@patron["focos"]["total"]}</b> {if @patron["focos"]["total"] == 1,
              do: "foco",
              else: "focos"} con <span class="num">{cifra(@patron["focos"]["en_focos"])}</span>
            de {cifra(@patron["negocios"])} {unidad(@cifras)}, {en_el_plano(@patron["focos"])}:
          </p>

          <ul class="focos">
            <li :for={f <- Enum.take(@patron["focos"]["lista"], @focos_listados)}>
              {f["colonia"] || "Sin colonia"} · <span class="num">{f["negocios"]}</span>
              <button
                type="button"
                class="enlace"
                phx-click="ver_foco"
                phx-value-lat={f["lat"]}
                phx-value-lon={f["lon"]}
                aria-label={"Ver el foco de #{f["colonia"] || "sin colonia"} en el plano"}
              >
                Ver
              </button>
            </li>

            <li :if={length(@patron["focos"]["lista"]) > @focos_listados} class="leyenda">
              y {length(@patron["focos"]["lista"]) - @focos_listados} más en el plano.
            </li>
          </ul>
        <% end %>

        <details class="como-se-lee" phx-mounted={JS.ignore_attributes(["open"])}>
          <summary>Cómo se lee</summary>

          <p class="leyenda">
            Cada comparación es contra los mismos {unidad(@cifras)} de estos municipios con las
            etiquetas sorteadas: el comercio ya se junta en calles y centros, así que se
            mide si el rubro se junta más que eso. Las veces de cada vecino son el cociente de
            colocación: 1 es lo esperado al azar.
            <span :if={@patron["focos"]["radio_m"]}>
              Un foco son al menos {@patron["focos"]["minimo"]} a menos de {@patron["focos"][
                "radio_m"
              ]} m
              uno de otro, la mitad de la distancia al azar.
            </span>
            Que se junten no dice que les vaya mejor.
          </p>
        </details>
      <% end %>
    </section>
    """
  end

  attr :catalogo, :map, required: true
  attr :zonas, :map, default: nil
  attr :error, :string, default: nil
  attr :criterios, :map, required: true
  attr :cifras, :map, required: true
  attr :zona_vista, :map, default: nil

  # Criterios a la vista, nunca un puntaje (RNF5): cada AGEB cumple los dos o
  # no, y se dice cuántas dejó fuera cada uno.
  def zonas(assigns) do
    assigns =
      assign(
        assigns,
        :con_minutos,
        is_nil(assigns.zonas) or assigns.zonas["metodo"] != "sin_negocios"
      )

    ~H"""
    <section class="zonas" aria-labelledby="zonas-titulo">
      <h3 id="zonas-titulo">Zonas candidatas</h3>

      <.form for={%{}} as={:criterios} id="criterios_form" phx-change="criterios" class="criterios">
        <fieldset disabled={is_nil(@zonas)}>
          <label>
            <span class="etiqueta">Indicador</span>
            <select name="criterios[indicador]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                Enum.map(@catalogo["indicadores_zonas"], &{&1["nombre"], &1["indicador"]}),
                @criterios["indicador"]
              )}
            </select>
          </label>

          <label>
            <span class="etiqueta">Desde</span>
            <input
              type="number"
              name="criterios[minimo]"
              value={@criterios["minimo"]}
              min="0"
              phx-debounce="400"
              class="campo num"
            />
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">{String.capitalize(singular(@cifras))} más cercano</span>
            <select name="criterios[sentido]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                [
                  {"Lejos: a esos minutos o más", "lejos"},
                  {"Cerca: a esos minutos o menos", "cerca"}
                ],
                @criterios["sentido"]
              )}
            </select>
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">Minutos en auto</span>
            <input
              type="number"
              name="criterios[minutos]"
              value={@criterios["minutos"]}
              min="0"
              step="1"
              phx-debounce="400"
              class="campo num"
            />
          </label>

          <label :if={@con_minutos}>
            <span class="etiqueta">Ordenar por</span>
            <select name="criterios[orden]" class="campo">
              {Phoenix.HTML.Form.options_for_select(
                [{"El indicador", "indicador"}, {"Los minutos", "minutos"}],
                @criterios["orden"]
              )}
            </select>
          </label>
        </fieldset>
      </.form>

      <p :if={@error} class="aviso">{@error}</p>

      <p :if={is_nil(@zonas) and is_nil(@error)} class="consultando-zonas">
        Calculando tiempos por calle, tarda unos segundos.
      </p>

      <%= if @zonas do %>
        <p>
          <b class="num">{cifra(@zonas["total_candidatas"])}</b>
          de {cifra(@zonas["total"])} AGEB cumplen {if @con_minutos,
            do: "los dos criterios",
            else: "el criterio"}.
        </p>

        <table :if={@zonas["filas"] != []} class="cifras">
          <thead>
            <tr>
              <th>Zona</th>

              <th class="num">{@zonas["etiqueta"]}</th>

              <th :if={@con_minutos} class="num">Min.</th>

              <th><span class="sr-only">Ver en el plano</span></th>
            </tr>
          </thead>

          <tbody>
            <tr
              :for={f <- @zonas["filas"]}
              class={[@zona_vista && @zona_vista["cvegeo"] == f["cvegeo"] && "vista"]}
            >
              <td>{f["municipio"]} · {f["ageb"]}</td>

              <td class="num">{cifra(f["valor"])}</td>

              <td :if={@con_minutos} class="num">{cifra(f["minutos"], 1)}</td>

              <td>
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

        <p :if={@zonas["total_candidatas"] > length(@zonas["filas"])} class="leyenda">
          Se listan {length(@zonas["filas"])}; en el plano van todas, con borde.
        </p>

        <p :if={@zona_vista} class="zona-vista">
          {cifra(@zona_vista["total"])} {unidad(@cifras)} a {@zona_vista["minutos"]} minutos en auto de {@zona_vista[
            "ageb"
          ]}, {metodo(@zona_vista["metodo"])}.
        </p>

        <p class="leyenda">
          Fuera: {cifra(@zonas["descartes"]["por_indicador"])} por el indicador{if @con_minutos,
            do: ", #{cifra(@zonas["descartes"]["por_minutos"])} por los minutos"}, {cifra(
            @zonas["descartes"]["sin_dato"]
          )} sin dato. Una AGEB puede fallar los dos.
        </p>

        <p class="leyenda">
          Los criterios arrancan en la mediana. Los minutos son en auto, desde tres puntos de la
          AGEB donde vive gente (cuenta el de en medio; sin manzanas con gente, uno solo), y
          toman en cuenta a los de otros municipios. El censo dice dónde vive la gente, no dónde
          trabaja o pasa.
        </p>

        <ul :if={@zonas["avisos"] != []} class="avisos">
          <li :for={aviso <- @zonas["avisos"]}>{aviso}</li>
        </ul>
      <% end %>
    </section>
    """
  end

  def unidad(cifras), do: cifras["unidad"] || "negocios"

  def singular(cifras), do: if(unidad(cifras) == "unidades", do: "unidad", else: "negocio")

  defp veredicto("se_agrupa"), do: "Se agrupa."
  defp veredicto("se_dispersa"), do: "Se reparte."
  defp veredicto(_), do: "Ni se agrupa ni se reparte más que los demás."

  defp plazas("mas_en_plazas"), do: ": más que los demás"
  defp plazas("menos_en_plazas"), do: ": menos que los demás"
  defp plazas(_), do: ", lo mismo que al azar"

  # Al plano van los focos mayores (MAX_FOCOS en patrones.py), no siempre todos.
  defp en_el_plano(%{"total" => total, "lista" => lista}) when total > length(lista),
    do: "con borde en el plano los #{length(lista)} mayores"

  defp en_el_plano(_), do: "con borde en el plano"

  defp porciento(parte), do: "#{cifra(parte * 100, 1)} %"

  def metodo("osrm_real"), do: "por carretera real (OSRM)"
  def metodo(_), do: "en un círculo aproximado: OSRM no respondió"
end
