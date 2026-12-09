defmodule MapoWeb.InventarioLive.Ficha do
  @moduledoc """
  La ficha de `/datos` en sus tres formas (docs/producto/datos.md): el lugar (las
  fuentes por tema, cada tema plegable y cada fuente con sus botones), la tabla
  por fuente y la tabla por capa. Cada fuente dice lo que tiene en el lugar o lo
  que le falta. Sin totales entre fuentes.
  """

  use Phoenix.Component

  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]

  alias MapoWeb.Catalogo
  alias MapoWeb.InventarioLive.Usos

  ## El lugar: un papel por tema

  attr :ficha, :map, required: true
  attr :catalogo, :map, required: true
  attr :capas, :list, required: true
  attr :fuente, :string, required: true
  attr :tema, :string, default: nil
  attr :nivel, :atom, required: true
  attr :cve_ent, :string, default: nil
  attr :cve_mun, :string, default: nil

  def lista(assigns) do
    assigns = assign(assigns, por_clave: por_clave(assigns.ficha))

    ~H"""
    <div id="ficha" class="inv-ficha" aria-live="polite">
      <details
        :for={tema <- temas(@catalogo, @tema)}
        id={"tema-#{slug(tema)}"}
        class="inv-tema"
        style={"--tinta: var(--f-#{Catalogo.tema(tema).enfoque})"}
        open
      >
        <summary>
          <span class="inv-chip" aria-hidden="true"><.icono nombre={Catalogo.tema(tema).icono} /></span>
          <h2>{tema}</h2>
          <em>{fuentes_texto(@catalogo, tema)}</em>
        </summary>
        <ul>
          <li :for={f <- del_tema(@catalogo, tema)} id={"fuente-#{f["clave"]}"}>
            <details class={["inv-fuente", "inv-#{clase(@por_clave[f["clave"]], f)}"]}>
              <summary>
                <span class="inv-nombre">
                  {f["nombre"]}
                  <span :if={@fuente == f["clave"]} class="inv-pintada">en el plano</span>
                </span>
                <span class="inv-estado">{estado(@por_clave[f["clave"]], f, @nivel)}</span>
              </summary>
              <div class="inv-detalle">
                <p class="procedencia">{procedencia(f, @por_clave[f["clave"]])}</p>
                <div class="inv-acciones">
                  <button
                    type="button"
                    class="chico"
                    phx-click="pintar"
                    phx-value-fuente={f["clave"]}
                    aria-pressed={to_string(@fuente == f["clave"])}
                  >
                    Pintar el plano
                  </button>
                  <.link
                    :for={{texto, ruta} <- usos(f, @por_clave, @cve_ent, @cve_mun)}
                    navigate={ruta}
                    class="chico"
                  >
                    Abrir en {texto}
                  </.link>
                </div>
                <p :if={capas_texto(@capas, f) != ""} class="inv-en-capas">
                  Capas: {capas_texto(@capas, f)}
                </p>
              </div>
            </details>
          </li>
        </ul>
      </details>
      <p :if={calculado(@ficha)} class="secundario">
        Revisado el {calculado(@ficha)}, después de la última carga.
      </p>
    </div>
    """
  end

  ## Tabla por fuente

  attr :ficha, :map, required: true
  attr :catalogo, :map, required: true
  attr :capas, :list, required: true
  attr :fuente, :string, required: true
  attr :tema, :string, default: nil
  attr :nivel, :atom, required: true
  attr :zona, :string, default: nil

  def tabla_fuentes(assigns) do
    assigns =
      assign(assigns,
        por_clave: por_clave(assigns.ficha),
        filas:
          for(
            t <- temas(assigns.catalogo, assigns.tema),
            f <- del_tema(assigns.catalogo, t),
            do: f
          )
      )

    ~H"""
    <p class="inv-resumen">
      <b>{length(@filas)}</b> {if length(@filas) == 1, do: "fuente", else: "fuentes"},
      <b>{Enum.count(@filas, &(Catalogo.capas_de(@capas, &1["clave"]) == []))}</b>
      sin capa en el mapa.
    </p>
    <div class="inv-tabla-caja" tabindex="0" role="region" aria-label="Tabla de fuentes">
      <table id="tabla-fuentes" class="inv-tabla">
        <thead>
          <tr>
            <th scope="col">Fuente</th>
            <th scope="col">Tema</th>
            <th scope="col">Nivel</th>
            <th scope="col">Aquí</th>
            <th scope="col">Capas</th>
          </tr>
        </thead>
        <tbody>
          <tr
            :for={f <- @filas}
            id={"fila-#{f["clave"]}"}
            class={"inv-#{clase(@por_clave[f["clave"]], f)}"}
            style={"--tinta: var(--f-#{Catalogo.tema(f["tema"]).enfoque})"}
          >
            <th scope="row" data-col="Fuente">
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
              <small>{f["origen"]}</small>
            </th>
            <td data-col="Tema">
              <span class="inv-tema-chico"><.icono nombre={Catalogo.tema(f["tema"]).icono} /> {f[
                "tema"
              ]}</span>
            </td>
            <td data-col="Nivel">{nivel_texto(f["nivel"])}</td>
            <td data-col="Aquí">
              <span class="inv-pastilla">{estado(@por_clave[f["clave"]], f, @nivel)}</span>
            </td>
            <td data-col="Capas">
              <span :if={Catalogo.capas_de(@capas, f["clave"]) == []} class="secundario">
                Sin capa
              </span>
              <span
                :for={c <- Catalogo.capas_de(@capas, f["clave"]) |> Enum.take(4)}
                class="inv-capa-chica"
                style={"--tinta: var(--f-#{c.enfoque})"}
              >
                <.icono nombre={c.icono} /> {c.nombre}
              </span>
              <span :if={length(Catalogo.capas_de(@capas, f["clave"])) > 4} class="secundario">
                y {length(Catalogo.capas_de(@capas, f["clave"])) - 4} más
              </span>
              <.abrir_en_mapa
                :if={Catalogo.capas_de(@capas, f["clave"]) != []}
                id={"abrir-#{f["clave"]}"}
                capas={Catalogo.capas_de(@capas, f["clave"])}
                zona={@zona}
              />
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  ## Tabla por capa

  attr :ficha, :map, required: true
  attr :catalogo, :map, required: true
  attr :capas, :list, required: true
  attr :fuente, :string, required: true
  attr :tema, :string, default: nil
  attr :zona, :string, default: nil

  def tabla_capas(assigns) do
    capas = filtrar_capas(assigns.capas, assigns.catalogo, assigns.tema)

    assigns =
      assign(assigns,
        por_clave: por_clave(assigns.ficha),
        grupos:
          Enum.flat_map(Catalogo.grupos(), fn {id, titulo} ->
            case Enum.filter(capas, &(&1.grupo == id)) do
              [] -> []
              de_grupo -> [{id, titulo, de_grupo}]
            end
          end),
        total: length(capas)
      )

    ~H"""
    <p class="inv-resumen">
      <b>{@total}</b> {if @total == 1, do: "capa", else: "capas"} que hoy se pueden poner en el mapa.
    </p>
    <div class="inv-tabla-caja" tabindex="0" role="region" aria-label="Tabla de capas">
      <table id="tabla-capas" class="inv-tabla">
        <thead>
          <tr>
            <th scope="col">Capa</th>
            <th scope="col">Fuentes que lee</th>
            <th scope="col"><span class="sr-only">Abrir</span></th>
          </tr>
        </thead>
        <tbody :for={{id, titulo, capas} <- @grupos} id={"grupo-#{id}"}>
          <tr class="inv-grupo">
            <th colspan="3" scope="colgroup">{titulo}</th>
          </tr>
          <tr :for={c <- capas} id={"capa-#{c.id}"} style={"--tinta: var(--f-#{c.enfoque})"}>
            <th scope="row" data-col="Capa">
              <span class="inv-capa-nombre">
                <span class="inv-chip" aria-hidden="true"><.icono nombre={c.icono} /></span>
                {c.nombre}
              </span>
            </th>
            <td data-col="Fuentes">
              <span :if={c.fuentes == []} class="secundario">{sin_fuente(c.id)}</span>
              <button
                :for={k <- c.fuentes}
                :if={@catalogo.por_clave[k]}
                type="button"
                class={["inv-fuente-chica", "inv-#{clase(@por_clave[k], @catalogo.por_clave[k])}"]}
                phx-click="pintar"
                phx-value-fuente={k}
                aria-pressed={to_string(@fuente == k)}
                title={"Pintar el plano con #{@catalogo.por_clave[k]["nombre"]}"}
              >
                {@catalogo.por_clave[k]["nombre"]}
              </button>
            </td>
            <td data-col="Abrir">
              <.abrir_en_mapa id={"abrir-#{c.id}"} capas={[c]} zona={@zona} />
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="secundario">
      Una fuente en gris no tiene dato en este lugar; con borde punteado, solo en parte.
    </p>
    """
  end

  ## Abrir en el mapa

  attr :id, :string, required: true
  attr :capas, :list, required: true
  attr :zona, :string, default: nil

  # Con un solo mapa posible, un enlace; con más, un menú con los mapas de cada
  # capa (por capa si son varias). Sin JS: `<details>` y enlaces.
  defp abrir_en_mapa(assigns) do
    assigns =
      assign(
        assigns,
        :opciones,
        for(c <- assigns.capas, do: {c, Catalogo.mapas(c, assigns.zona)})
      )

    ~H"""
    <.link
      :if={match?([{_, [_]}], @opciones)}
      id={@id}
      navigate={@opciones |> hd() |> elem(1) |> hd() |> elem(1)}
      class="chico inv-abrir"
    >
      Abrir en el mapa
    </.link>
    <details :if={not match?([{_, [_]}], @opciones)} id={@id} class="inv-abrir">
      <summary class="chico">Abrir en el mapa</summary>
      <div class="inv-abrir-menu">
        <div
          :for={{c, mapas} <- @opciones}
          class="inv-abrir-capa"
          style={"--tinta: var(--f-#{c.enfoque})"}
        >
          <span :if={length(@opciones) > 1} class="inv-capa-chica">
            <.icono nombre={c.icono} /> {c.nombre}
          </span>
          <span class="inv-abrir-mapas">
            <.link
              :for={{texto, ruta} <- mapas}
              navigate={ruta}
              class="enlace"
              aria-label={"#{c.nombre}: #{texto}"}
            >
              {texto}
            </.link>
          </span>
        </div>
      </div>
    </details>
    """
  end

  defp sin_fuente("isocrona"), do: "OSRM, calculada al momento"
  defp sin_fuente("meta"), do: "Varias, según la meta"
  defp sin_fuente("propios"), do: "Los archivos de tu equipo"
  defp sin_fuente(_), do: "Calculada por Mapo"

  # Con un tema elegido, las capas que leen alguna fuente de ese tema.
  defp filtrar_capas(capas, _catalogo, nil), do: capas

  defp filtrar_capas(capas, catalogo, tema),
    do:
      Enum.filter(capas, fn c ->
        Enum.any?(c.fuentes, &(catalogo.por_clave[&1]["tema"] == tema))
      end)

  ## Comunes

  @doc "Los temas a mostrar: todos o el elegido."
  def temas(catalogo, nil), do: catalogo.temas
  def temas(catalogo, tema), do: Enum.filter(catalogo.temas, &(&1 == tema))

  defp del_tema(catalogo, tema), do: Enum.filter(catalogo.fuentes, &(&1["tema"] == tema))

  defp fuentes_texto(catalogo, tema) do
    case length(del_tema(catalogo, tema)) do
      1 -> "1 fuente"
      n -> "#{n} fuentes"
    end
  end

  def slug(tema),
    do:
      tema
      |> String.normalize(:nfd)
      |> String.replace(~r/[^a-zA-Z0-9 ]/u, "")
      |> String.downcase()
      |> String.replace(" ", "-")

  defp por_clave(ficha), do: Map.new(ficha["fuentes"], &{&1["clave"], &1})

  @doc """
  Cómo se ve el renglón: `todo` (completa o capa de todo el país), `parte` (solo
  algunas AGEB, manzanas o municipios), `hay` (registros o dato sin marco) o
  `falta`.
  """
  def clase(%{"alcance" => a}, _f) when a in ["pais", "estado"], do: "todo"

  def clase(%{"alcance" => "lugar", "con" => c, "total" => t}, _f)
      when is_integer(t) and t > 0 and c < t,
      do: "parte"

  def clase(%{"alcance" => "lugar", "total" => t}, _f) when is_integer(t) and t > 0, do: "todo"
  def clase(%{"alcance" => "lugar"}, _f), do: "hay"
  def clase(_, _f), do: "falta"

  @niveles %{
    "ageb" => "AGEB",
    "manzana" => "Manzana",
    "municipio" => "Municipio",
    "estado" => "Estado",
    "registros" => "Puntos o registros",
    "nacional" => "Todo el país"
  }
  defp nivel_texto(nivel), do: Map.get(@niveles, nivel, nivel)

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

  # Los enlaces a las vistas, solo si la fuente tiene dato aquí.
  defp usos(f, por_clave, cve_ent, cve_mun) do
    if por_clave[f["clave"]]["alcance"], do: Usos.enlaces(f["clave"], cve_ent, cve_mun), else: []
  end

  defp capas_texto(capas, f),
    do: capas |> Catalogo.capas_de(f["clave"]) |> Enum.map_join(", ", & &1.nombre)

  defp calculado(%{"calculado_en" => iso}) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, dt, _} -> fecha(dt)
      _ -> nil
    end
  end

  defp calculado(_), do: nil
end
