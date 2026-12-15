defmodule MapoWeb.RiesgosLive.Resultado do
  @moduledoc """
  El resultado de /riesgos (docs/producto/vista-riesgos.md): la lista con un
  renglón por peligro, la matriz por zona (con las zonas fijas) y los mapas
  chicos, cada peligro por separado con su fuente, su método y cómo citarlo.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]

  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.Eventos

  @orden ~w(POBTOT P_0A2 P_3A5 P_60YMAS PCON_DISC PSINDER P3YM_HLI TVIVPARHAB VPH_AGUAFV VPH_NODREN)

  attr :resultado, :map, required: true
  attr :vista, :string, required: true
  attr :peligro, :string, default: nil
  attr :fijas, :list, required: true
  attr :max_fijas, :integer, required: true
  attr :ligada, :any, default: nil, doc: "lo elegido y lo oculto de los municipios"
  attr :fijas_pendientes, :list, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :cita_enlace, :string, default: nil

  def resultado(assigns) do
    ~H"""
    <div id="riesgos-resultado" class="riesgos-resultado">
      <%= if @vista == "matriz" do %>
        <MapoWeb.Matriz.matriz
          id="matriz"
          titulo="Peligros por zona"
          ligada={@ligada}
          columnas={columnas(@resultado)}
          filas={filas(@resultado, @fijas)}
          activa={@peligro}
        />
        <.fijar fijas={@fijas} resultado={@resultado} max={@max_fijas} />
        <p :if={@fijas_pendientes != []} class="secundario" role="status">
          Consultando {length(@fijas_pendientes)} {if length(@fijas_pendientes) == 1,
            do: "zona fija",
            else: "zonas fijas"} del enlace...
        </p>
      <% end %>

      <Cotejo.mapas
        tipo="peligros"
        columnas={columnas_mapas(@resultado)}
        celdas={celdas(@resultado, "zona")}
        activa={@peligro}
        oculta={@vista != "mapas"}
      />
      <Cotejo.leyenda
        :if={@vista != "lista"}
        que={"Gente a #{cerca_texto(@resultado["cerca_m"])} o menos; en Acuífero, área sin agua disponible; en Declaratorias, cuántas, sin color"}
        sin="sin medición o sin gente"
        sequia={true}
      />
      <div :if={@vista == "lista"} class="cotejo-lista">
        <.renglon
          clave="poblacion"
          titulo={titulo_poblacion(@resultado)}
          abierto={@peligro == "poblacion"}
          cifra={cifra_o_nada(@resultado["poblacion"]["grupos"]["POBTOT"]["valor"])}
        >
          <.poblacion
            poblacion={@resultado["poblacion"]}
            metodo={@resultado["metodo_poblacion"]}
          >
            <.citar clave="poblacion" citando={@citando} citas={@citas} enlace={@cita_enlace} />
          </.poblacion>
        </.renglon>
        <%= for {grupo, bloques} <- grupos(@resultado) do %>
          <h2 class="cotejo-grupo">{grupo}</h2>

          <.renglon
            :for={b <- bloques}
            clave={b["clave"]}
            titulo={b["titulo"]}
            abierto={@peligro == b["clave"]}
            celda={celda(@resultado, b["clave"], "zona")}
            cifra={b["resumen"]}
          >
            <.detalle bloque={b} citando={@citando} citas={@citas} enlace={@cita_enlace} />
          </.renglon>
        <% end %>
      </div>

      <article
        :if={@vista != "lista" and bloque(@resultado, @peligro)}
        id="detalle"
        class="bloque"
        aria-live="polite"
      >
        <h2><.icono nombre={@peligro} /> {bloque(@resultado, @peligro)["titulo"]}</h2>
        <.detalle
          bloque={bloque(@resultado, @peligro)}
          citando={@citando}
          citas={@citas}
          enlace={@cita_enlace}
        />
      </article>

      <p :if={@vista != "lista" and is_nil(bloque(@resultado, @peligro))} class="secundario">
        Elige un peligro para verlo solo en el plano, con sus hechos, su fuente y su método.
      </p>
    </div>
    """
  end

  attr :fijas, :list, required: true
  attr :resultado, :map, required: true
  attr :max, :integer, required: true

  defp fijar(assigns) do
    ~H"""
    <div class="cotejo-acciones">
      <button
        type="button"
        id="fijar"
        class="enlace"
        phx-click="fijar"
        disabled={fija?(@fijas, @resultado) or length(@fijas) >= @max}
      >
        {if fija?(@fijas, @resultado),
          do: "Fija: elige otra zona para comparar",
          else: "Dejarla fija para comparar con otra zona"}
      </button>
    </div>
    """
  end

  attr :clave, :string, required: true
  attr :titulo, :string, required: true
  attr :abierto, :boolean, required: true
  attr :celda, :map, default: nil
  attr :cifra, :string, default: nil
  slot :inner_block, required: true

  # Un peligro en un renglón: ícono, nombre y su cifra. Al abrirlo se ve solo en el
  # plano, con sus hechos, su fuente y su método.
  defp renglon(assigns) do
    ~H"""
    <article id={"bloque-#{@clave}"} class={["cotejo-renglon", @abierto && "abierto"]}>
      <h3>
        <button
          type="button"
          id={"ver-#{@clave}"}
          phx-click="ver"
          phx-value-clave={@clave}
          aria-expanded={to_string(@abierto)}
        >
          <.icono nombre={@clave} /> <span class="cotejo-nombre">{@titulo}</span>
          <Cotejo.ficha :if={@celda} celda={@celda} />
          <span :if={@cifra} class="cotejo-ficha"><b class="num">{@cifra}</b></span>
        </button>
      </h3>

      <div :if={@abierto} class="bloque">{render_slot(@inner_block)}</div>
    </article>
    """
  end

  attr :bloque, :map, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :enlace, :string, default: nil

  defp detalle(assigns) do
    ~H"""
    <p class="procedencia">
      {@bloque["fuente"]}<span :if={@bloque["fecha_dato"] not in [nil, ""]}> · {@bloque["fecha_dato"]}</span>
      · {@bloque["nivel"]}<span :if={@bloque["alrededor_km"]}> · a menos de {@bloque["alrededor_km"]} km</span>
    </p>

    <p :if={cerca = @bloque["poblacion_cerca"]} class="cerca">
      {cifra_o_nada(cerca["grupos"]["POBTOT"]["valor"])} personas de la zona {cerca["frase"]}{detalle_grupos(
        cerca["grupos"]
      )}.
    </p>

    <ul>
      <li :for={h <- @bloque["hechos"]}>{h}</li>
    </ul>

    <p :if={recorte = recortada(@bloque["capa"])} class="secundario">{recorte}</p>

    <details
      :if={@bloque["lista"] not in [nil, []]}
      id={"lista-#{@bloque["clave"]}"}
      class="eventos-lista"
    >
      <summary>Cada una, con su publicación en el DOF ({length(@bloque["lista"])})</summary>
      <ol>
        <li :for={d <- @bloque["lista"]}>
          {d["texto"]}
          <a :if={d["url"]} href={d["url"]} rel="noopener noreferrer" target="_blank">
            DOF{if d["fecha"], do: " #{d["fecha"]}"}
          </a>
        </li>
      </ol>
    </details>

    <details
      id={"metodo-#{@bloque["clave"]}"}
      class="metodo"
      phx-mounted={JS.ignore_attributes("open")}
    >
      <summary>Método</summary>
      {@bloque["metodo"]}
    </details>
    <.citar clave={@bloque["clave"]} citando={@citando} citas={@citas} enlace={@enlace} />
    """
  end

  attr :poblacion, :map, required: true
  attr :metodo, :string, required: true
  slot :inner_block

  defp poblacion(assigns) do
    ~H"""
    <p class="procedencia">INEGI, censo 2020 · AGEB urbano y localidad</p>

    <ul>
      <li :for={{clave, g} <- grupos_ordenados(@poblacion["grupos"])}>
        <span class="num">{cifra_o_nada(g["valor"])}</span> {g["etiqueta"]}{donde(clave, @poblacion)}
      </li>
    </ul>

    <p :if={reservados(@poblacion) > 0} class="cerca">
      INEGI reserva los datos de lugares con pocas viviendas: en {cifra(reservados(@poblacion))} de los {cifra(
        @poblacion["agebs"] + @poblacion["localidades"]
      )} lugares falta algún grupo. No se cuentan como cero, así que los grupos pueden quedar cortos.
    </p>

    <p :if={(@poblacion["urbanas_por_punto"] || 0) > 0} class="cerca">
      {cifra(@poblacion["pob_urbanas_por_punto"])} personas son de {cifra(
        @poblacion["urbanas_por_punto"]
      )} {if @poblacion[
               "urbanas_por_punto"
             ] == 1,
             do: "localidad urbana que cuenta",
             else: "localidades urbanas que cuentan"} entera por su punto: Mapo no tiene sus AGEB cargados, así que cuenta a toda la ciudad aunque la zona toque solo una parte.
    </p>

    <details id="metodo-poblacion" class="metodo" phx-mounted={JS.ignore_attributes("open")}>
      <summary>Método</summary>
      {@metodo}
    </details>
    {render_slot(@inner_block)}
    """
  end

  attr :clave, :string, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :enlace, :string, default: nil

  defp citar(assigns) do
    ~H"""
    <div class="cinta-citar">
      <button
        type="button"
        id={"citar-#{@clave}"}
        class="enlace"
        phx-click="citar"
        phx-value-clave={@clave}
        aria-expanded={to_string(@citando == @clave)}
      >
        {if @citando == @clave, do: "Cerrar la cita", else: "Cómo citar"}
      </button>
      <Cita.como_citar :if={@citando == @clave} id={"cita-#{@clave}"} citas={@citas} enlace={@enlace} />
    </div>
    """
  end

  defp grupos_ordenados(grupos), do: for(c <- @orden, g = grupos[c], do: {c, g})

  defp donde("POBTOT", p),
    do: " en #{cifra(p["agebs"])} AGEB urbanos y #{cifra(p["localidades"])} localidades"

  defp donde(_clave, _p), do: ""

  defp reservados(%{"grupos" => grupos}) do
    grupos |> Map.values() |> Enum.map(&(&1["reservados"] || 0)) |> Enum.max(fn -> 0 end)
  end

  defp cifra_o_nada(nil), do: "sin dato"
  defp cifra_o_nada(v) when is_binary(v), do: v |> String.to_integer() |> cifra()
  defp cifra_o_nada(v), do: cifra(v)

  defp detalle_grupos(grupos) do
    partes =
      for c <- ~w(P_0A2 P_3A5 P_60YMAS PCON_DISC),
          g = grupos[c],
          g["valor"] not in [nil, 0, "0"] do
        "#{cifra_o_nada(g["valor"])} #{g["etiqueta"]}"
      end

    if partes == [], do: "", else: "; entre ellas, " <> Enum.join(partes, ", ")
  end

  def titulo_poblacion(resultado), do: "Quién vive en #{lugar(resultado)}"

  def bloque(resultado, clave), do: Enum.find(resultado["bloques"], &(&1["clave"] == clave))

  # Peligros, lo que ha pasado cerca (MapoWeb.Eventos) y contexto, en ese orden.
  defp grupos(resultado) do
    de = fn b ->
      cond do
        b["clave"] in Cotejo.contexto() -> 2
        b["clave"] in Eventos.claves() -> 1
        true -> 0
      end
    end

    por = Enum.group_by(resultado["bloques"], de)

    for {i, titulo} <- [{0, "Peligros"}, {1, "Lo que ha pasado cerca"}, {2, "Contexto"}],
        por[i],
        do: {titulo, por[i]}
  end

  # Sismos, volcanes y ciclones no van en la matriz: a decenas de kilómetros todos
  # los municipios de una metrópoli darían lo mismo.
  defp columnas(resultado) do
    for {clave, corto, unidad} <- Cotejo.peligros() ++ Eventos.matriz(),
        b = bloque(resultado, clave) do
      %{clave: clave, corto: corto, unidad: unidad, titulo: b["titulo"]}
    end
  end

  # Los mapas chicos llevan además las ANP, que no tienen clase, y lo de alrededor.
  defp columnas_mapas(resultado) do
    extra =
      for clave <- ["anp" | Eventos.alrededor()], b = bloque(resultado, clave) do
        %{clave: clave, corto: b["titulo"], titulo: b["titulo"]}
      end

    columnas(resultado) ++ extra
  end

  # `de` es "zona" o la clave de un municipio.
  defp celda(resultado, clave, de) do
    case bloque(resultado, clave) do
      %{"medida" => %{"tipo" => "conteo"} = m} ->
        medida = if de == "zona", do: m["zona"], else: m["municipios"][de]
        if medida, do: Eventos.celda(medida), else: Cotejo.celda_peligro(nil, nil, nil)

      %{"medida" => %{"tipo" => tipo} = m} ->
        medida = if de == "zona", do: m["zona"], else: m["municipios"][de]
        Cotejo.celda_peligro(tipo, medida, resultado["cerca_m"])

      _ ->
        unless clave in Cotejo.contexto() or Eventos.alrededor?(clave),
          do: Cotejo.celda_peligro(nil, nil, nil)
    end
  end

  defp celdas(resultado, de) do
    for {clave, _, _} <- Cotejo.peligros() ++ Eventos.matriz(),
        into: %{},
        do: {clave, celda(resultado, clave, de)}
  end

  defp filas(resultado, fijas) do
    municipios = resultado["zona"]["municipios"]

    de_municipios =
      if varios?(resultado) do
        for m <- municipios do
          %{
            id: m["cvegeo"],
            nombre: m["nombre"] || m["cvegeo"],
            nota: nil,
            gente: m["poblacion"],
            celdas: celdas(resultado, m["cvegeo"])
          }
        end
      else
        []
      end

    [fila_zona(resultado) | de_municipios] ++
      Enum.reject(fijas, &(&1.fija == resultado["zona"]["clave"]))
  end

  def fila_zona(resultado) do
    %{
      id: "zona",
      nombre: lugar(resultado),
      nota: if(varios?(resultado), do: "toda la zona"),
      gente: entero(resultado["poblacion"]["grupos"]["POBTOT"]["valor"]),
      celdas: celdas(resultado, "zona")
    }
  end

  def varios?(resultado), do: match?([_, _ | _], resultado["zona"]["municipios"])

  def fija?(fijas, resultado), do: Enum.any?(fijas, &(&1.fija == resultado["zona"]["clave"]))

  defp entero(v) when is_binary(v), do: String.to_integer(v)
  defp entero(v), do: v

  defp cerca_texto(m) when m >= 1000, do: "#{div(m, 1000)} km"
  defp cerca_texto(m), do: "#{m} m"

  defp recortada(%{"total" => total, "features" => f}) when total > length(f),
    do: "En el plano van #{cifra(length(f))} de #{cifra(total)}."

  defp recortada(_capa), do: nil

  # Cómo se nombra la zona consultada en una frase.
  def lugar(%{"zona" => %{"tipo" => "circulo"} = z}),
    do: "el círculo de #{cifra(z["radio_m"] / 1000, 1)} km"

  def lugar(%{"nombre_zona" => nombre}) when is_binary(nombre), do: nombre
  def lugar(_resultado), do: "la zona"
end
