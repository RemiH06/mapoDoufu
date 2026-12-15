defmodule MapoWeb.AccesibilidadLive.Resultado do
  @moduledoc """
  Lo que se ve de una zona en la tabla de Servicios de /mapa (lo que era la vista
  /accesibilidad; docs/producto/accesibilidad.md): la lista con un renglón por
  servicio, la matriz por municipio con las zonas fijas, los mapas chicos y el
  detalle del servicio puesto, con cómo citarlo. Nunca un índice: cada servicio
  va por separado, con su grupo de población. `resultado` es lo que mandó
  mapo_core (`/accesibilidad/zona`), sin el plano.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]

  alias MapoWeb.Accesibilidad
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo

  attr :resultado, :map, required: true
  attr :vista, :string, required: true
  attr :servicio, :string, default: nil
  attr :umbral, :integer, required: true
  attr :fijas, :list, default: []
  attr :max_fijas, :integer, required: true
  attr :ligada, :any, default: nil, doc: "lo elegido y lo oculto de los municipios"
  attr :fijas_pendientes, :list, default: []
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :cita_enlace, :string, default: nil

  def resultado(assigns) do
    assigns = assign(assigns, frase: Accesibilidad.frase_modo(assigns.resultado["modo"]))

    ~H"""
    <div id="accesibilidad-resultado" class="riesgos-resultado">
      <%= if @vista == "matriz" do %>
        <MapoWeb.Matriz.matriz
          id="matriz"
          titulo="Servicios por zona"
          ligada={@ligada}
          columnas={columnas(@resultado)}
          filas={filas(@resultado, @umbral, @fijas)}
          activa={@servicio}
        />
        <div class="cotejo-acciones">
          <button
            type="button"
            id="fijar"
            class="enlace"
            phx-click="fijar"
            disabled={fija?(@fijas, @resultado) or length(@fijas) >= @max_fijas}
          >
            {if fija?(@fijas, @resultado),
              do: "Fija: elige otra zona para comparar",
              else: "Dejarla fija para comparar con otra zona"}
          </button>
        </div>
        <p :if={@fijas_pendientes != []} class="secundario" role="status">
          Consultando {length(@fijas_pendientes)} {if length(@fijas_pendientes) == 1,
            do: "zona fija",
            else: "zonas fijas"} del enlace...
        </p>
      <% end %>

      <Cotejo.mapas
        tipo="servicios"
        columnas={columnas(@resultado)}
        celdas={celdas(@resultado["servicios"], "zona", @umbral)}
        activa={@servicio}
        oculta={@vista != "mapas"}
      />
      <Cotejo.leyenda
        :if={@vista == "matriz"}
        que={"Su grupo a más de #{@umbral} minutos #{@frase}"}
        sin="no se calcula o sin gente"
      />
      <p :if={@vista == "mapas"} class="secundario">
        Más tinta, más minutos: hasta {cifra(@umbral / 2)}, hasta {@umbral}, hasta {@umbral * 2} y más. Sin tinta, sin dato. La cifra es su grupo a más de {@umbral} minutos.
      </p>
      <.lista :if={@vista == "lista"} {Map.drop(assigns, [:__changed__])} />

      <article
        :for={s <- Enum.filter(@resultado["servicios"], &(&1["clave"] == @servicio)) |> Enum.take(1)}
        :if={@vista != "lista"}
        id="detalle"
        class="bloque"
        aria-live="polite"
      >
        <h2><.icono nombre={s["clave"]} /> {s["titulo"]}</h2>
        <.detalle {detalle_de(assigns, s)} />
      </article>
    </div>
    """
  end

  defp lista(assigns) do
    ~H"""
    <div class="cotejo-lista">
      <p class="secundario">
        A más de {@umbral} minutos {@frase}, en {cifra(@resultado["agebs"])} AGEB urbanos y {cifra(
          (@resultado["lugares"] || 0) - (@resultado["agebs"] || 0)
        )} localidades sin AGEB.
      </p>

      <article
        :for={s <- @resultado["servicios"]}
        id={"servicio-#{s["clave"]}"}
        class={["cotejo-renglon", @servicio == s["clave"] && "abierto activo"]}
      >
        <h3>
          <button
            type="button"
            id={"ver-#{s["clave"]}"}
            phx-click="ver"
            phx-value-clave={s["clave"]}
            aria-expanded={to_string(@servicio == s["clave"])}
            disabled={!s["calculado"]}
          >
            <.icono nombre={s["clave"]} /> <span class="cotejo-nombre">{s["titulo"]}</span>
            <Cotejo.ficha celda={celda(s, "zona", @umbral)} />
          </button>
        </h3>

        <p :if={!s["calculado"]} class="secundario">{por_que_no(s, @resultado)}</p>

        <div :if={@servicio == s["clave"]} class="bloque">
          <.detalle {detalle_de(assigns, s)} />
        </div>
      </article>
    </div>
    """
  end

  defp detalle_de(a, s),
    do:
      a
      |> Map.take([:umbral, :citando, :citas, :cita_enlace, :resultado, :frase])
      |> Map.put(:s, s)

  attr :s, :map, required: true
  attr :umbral, :integer, required: true
  attr :frase, :string, required: true
  attr :resultado, :map, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :cita_enlace, :string, default: nil

  defp detalle(assigns) do
    assigns = assign(assigns, r: Cotejo.resumen(assigns.s, assigns.umbral))

    ~H"""
    <p class="procedencia">{@s["fuente"]}</p>

    <p class="cerca">
      <span class="num">{cifra(@r.fuera)}</span> {@s["grupo_etiqueta"]}{porcentaje(@r)} viven a más de {@umbral} minutos {@frase}.
    </p>

    <ul>
      <li>
        <span class="num">{cifra(@r.dentro)}</span> a {@umbral} minutos o menos.
      </li>

      <li :if={@s["sin_ruta"] > 0}>
        <span class="num">{cifra(@s["sin_ruta"])}</span>
        sin ruta por calle a los más cercanos: no se cuentan ni cerca ni lejos.
      </li>

      <li :if={(@s["sin_calcular_lugares"] || 0) > 0}>
        <span class="num">{cifra(@s["sin_calcular"])}</span>
        viven en {cifra(@s["sin_calcular_lugares"])} {if @s["sin_calcular_lugares"] == 1,
          do: "lugar que no se calcula",
          else: "lugares que no se calculan"}: {sin_calcular_por_que(@s)}.
      </li>

      <li :if={@s["reservados"] > 0}>
        INEGI reserva el dato en {cifra(@s["reservados"])} {if @s["reservados"] == 1,
          do: "lugar",
          else: "lugares"} con pocas viviendas: no se cuentan como cero.
      </li>

      <li>
        {cifra(@s["destinos_zona"])} en la zona, {cifra(@s["destinos_estado"])} en {el_estado(
          @resultado
        )}.
      </li>
    </ul>

    <details id={"metodo-#{@s["clave"]}"} class="metodo" phx-mounted={JS.ignore_attributes("open")}>
      <summary>Método</summary>
      Red: {@s["red"]}. {@s["metodo"]} Calculado el {@s["fecha"]}.
    </details>

    <div class="cinta-citar">
      <button
        type="button"
        id={"citar-#{@s["clave"]}"}
        class="enlace"
        phx-click="citar"
        phx-value-clave={@s["clave"]}
        aria-expanded={to_string(@citando == @s["clave"])}
      >
        {if @citando == @s["clave"], do: "Cerrar la cita", else: "Cómo citar"}
      </button>

      <Cita.como_citar
        :if={@citando == @s["clave"]}
        id={"cita-#{@s["clave"]}"}
        citas={@citas}
        enlace={@cita_enlace}
      />
    </div>
    """
  end

  defp varios_estados?(resultado), do: length(resultado["zona"]["estados"] || []) > 1

  defp el_estado(resultado),
    do: if(varios_estados?(resultado), do: "los estados", else: "el estado")

  defp por_que_no(%{"sin_cobertura" => true}, _resultado),
    do:
      "Ningún GTFS cargado tiene paradas en los municipios de esta zona: no se calcula. Fuera de las ciudades con GTFS sí hay camiones, pero nadie publica sus paradas."

  defp por_que_no(_s, resultado) do
    estados = if varios_estados?(resultado), do: "estos estados", else: "este estado"
    "Todavía no se calcula #{Accesibilidad.frase_modo(resultado["modo"])} para #{estados}."
  end

  defp sin_calcular_por_que(%{"estados_sin_calcular" => [_ | _]} = s) do
    if s["solo_agebs"],
      do:
        "de un estado sin calcular, o localidades sin AGEB (DENUE casi no registra las escuelas del campo)",
      else: "de un estado que todavía no se calcula"
  end

  defp sin_calcular_por_que(_s),
    do: "localidades sin AGEB, porque DENUE casi no registra las escuelas del campo"

  defp porcentaje(%{con_ruta: 0}), do: ""

  defp porcentaje(%{fuera: f, con_ruta: c}),
    do: ", el #{cifra(f * 100 / c, 1)} % de #{cifra(c)} con ruta,"

  ## Lista, matriz y mapas (MapoWeb.Cotejo).

  defp columnas(resultado) do
    for {clave, corto, _} <- Cotejo.servicios(resultado["modo"]),
        s = Enum.find(resultado["servicios"], &(&1["clave"] == clave)) do
      %{clave: clave, corto: corto, titulo: s["titulo"], inactiva: !s["calculado"]}
    end
  end

  # `de` es "zona" o la clave de un municipio.
  defp celda(%{"calculado" => false}, _de, _umbral), do: Cotejo.celda_servicio(nil, nil, nil)
  defp celda(s, "zona", umbral), do: Cotejo.celda_servicio(s, umbral, s["grupo_etiqueta"])

  defp celda(s, de, umbral),
    do: Cotejo.celda_servicio(s["municipios"][de], umbral, s["grupo_etiqueta"])

  defp celdas(servicios, de, umbral),
    do: Map.new(servicios, &{&1["clave"], celda(&1, de, umbral)})

  defp filas(resultado, umbral, fijas) do
    zona = resultado["zona"]

    de_municipios =
      if varios?(resultado) do
        for m <- zona["municipios"] do
          %{
            id: m["cvegeo"],
            nombre: m["nombre"],
            nota: nil,
            gente: m["poblacion"],
            celdas: celdas(resultado["servicios"], m["cvegeo"], umbral)
          }
        end
      else
        []
      end

    fila = %{
      id: "zona",
      nombre: zona["nombre"],
      nota: if(varios?(resultado), do: "toda la zona"),
      gente: zona["poblacion"],
      celdas: celdas(resultado["servicios"], "zona", umbral)
    }

    # Las fijas guardan sus curvas: el umbral las mueve igual que a las demás.
    de_fijas =
      for f <- fijas, f.clave != zona["clave"] do
        %{
          id: "fija-#{:erlang.phash2(f.clave)}",
          nombre: f.nombre,
          nota: "fija",
          gente: f.gente,
          fija: f.clave,
          celdas: celdas(f.servicios, "zona", umbral)
        }
      end

    [fila | de_municipios] ++ de_fijas
  end

  @doc "Varios municipios se comparan en matriz; uno solo se lee en lista."
  def varios?(resultado), do: match?([_, _ | _], resultado["zona"]["municipios"])

  @doc "La zona de un resultado, como fila fija de la matriz."
  def fila_fija(resultado) do
    zona = resultado["zona"]

    %{
      clave: zona["clave"],
      nombre: zona["nombre"],
      gente: zona["poblacion"],
      servicios: Enum.map(resultado["servicios"], &Map.delete(&1, "municipios"))
    }
  end

  def fija?(fijas, resultado), do: Enum.any?(fijas, &(&1.clave == resultado["zona"]["clave"]))
end
