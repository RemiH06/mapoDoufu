defmodule MapoWeb.PerfilDocumentos.BitacoraGraficas do
  @moduledoc """
  Las figuras de la bitácora de campo (`MapoWeb.PerfilDocumentos.Bitacora`), en SVG
  hecho aquí, sin JavaScript: el climograma y las tiras de años de ERA5, el viento por
  mes y hora, la RENAMECA por año y las enfermedades de origen hídrico. Cada figura
  trae su texto para lector de pantalla.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos, only: [nivel: 1]

  @iniciales ~w(E F M A M J J A S O N D)
  @meses ~w(enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre)
  # Columnas del viento: cada tres horas, hora local.
  @horas [0, 3, 6, 9, 12, 15, 18, 21]

  ## ERA5 por mes

  attr :e, :map, required: true
  attr :perfil, :map, required: true

  def era5(assigns) do
    m = assigns.e["mensual"]
    assigns = assign(assigns, m: m, barras: m && climograma(m["meses"]))

    ~H"""
    <section class="apartado" id="amb-era5">
      <h3>El año, mes por mes</h3>
      <.nivel perfil={@perfil} de={if @e["nivel"] == "municipio", do: "municipios", else: "estado"} />
      <%= if @m do %>
        <p :for={h <- @m["hechos"]}>{h}</p>
        <figure class="climograma">
          <figcaption>
            Lluvia (barras, mm) y temperatura media (línea, °C) de cada mes, {@m["desde"]} a {@m[
              "hasta"
            ]}
          </figcaption>
          <svg viewBox="0 0 360 150" role="img" aria-labelledby="amb-climograma-texto">
            <rect
              :for={b <- @barras.lluvia}
              class="lluvia"
              x={b.x}
              y={b.y}
              width="22"
              height={b.alto}
            />
            <polyline class="temperatura" points={@barras.linea} />
            <text :for={b <- @barras.lluvia} class="mes" x={b.x + 11} y="146">{b.inicial}</text>
            <text class="eje" x="2" y="12">{cifra(@barras.tope)} mm</text>
            <text class="eje" x="358" y="12" text-anchor="end">
              {cifra(@barras.t_max, 1)} °C
            </text>
          </svg>
          <p id="amb-climograma-texto" class="sr-only">
            {Enum.map_join(
              @m["meses"],
              "; ",
              &"#{Enum.at(meses(), &1["mes"] - 1)}: #{&1["precipitacion"]} mm, #{&1["temperatura"]} °C"
            )}
          </p>
        </figure>

        <figure class="tiras">
          <figcaption>
            Cada raya es un año: arriba, más rojo, más cálido que el promedio de {@m["desde"]} a {@m[
              "hasta"
            ]}; abajo, más café, más seco
          </figcaption>
          <svg
            viewBox={"0 0 #{length(@m["anios"]) * 12} 52"}
            preserveAspectRatio="none"
            role="img"
            aria-labelledby="amb-tiras-texto"
          >
            <rect
              :for={{a, i} <- Enum.with_index(@m["anios"])}
              class={"t#{paso(a["dif_temperatura"], 0.4)}"}
              x={i * 12}
              y="0"
              width="12"
              height="24"
            />
            <rect
              :for={{a, i} <- Enum.with_index(@m["anios"])}
              class={"p#{paso(a["dif_precipitacion"], 12)}"}
              x={i * 12}
              y="28"
              width="12"
              height="24"
            />
          </svg>
          <p class="tiras-anios"><span>{@m["desde"]}</span><span>{@m["hasta"]}</span></p>
          <p id="amb-tiras-texto" class="sr-only">
            {Enum.map_join(
              @m["anios"],
              "; ",
              &"#{&1["anio"]}: #{&1["dif_temperatura"]} °C, #{&1["dif_precipitacion"]} % de lluvia"
            )}
          </p>
        </figure>
        <p :for={s <- @e["sesgo"]} class="aviso-sesgo">
          La lluvia de ERA5 en {s["estado"]} da {cifra(s["razon"], 2)} veces la normal 1991-2020 del SINA ({cifra(
            s["era5_mm"]
          )} contra {cifra(s["normal_mm"])} mm al año): sirve para la forma del año y para comparar años, no para milímetros.
        </p>
      <% else %>
        <p class="falta">ERA5 no está cargado para esta zona.</p>
      <% end %>
      <p class="fuente">
        Copernicus · ERA5-Land mensual, celdas de 11 km; no ve la barranca ni la isla de calor
      </p>
    </section>
    """
  end

  def meses, do: @meses

  # Escalones de -3 a 3, con `ancho` por escalón: la clase de la raya (t-3 ... t3).
  defp paso(nil, _), do: "0"
  defp paso(v, ancho), do: v |> Kernel./(ancho) |> round() |> max(-3) |> min(3) |> to_string()

  defp climograma(meses) do
    tope = meses |> Enum.map(& &1["precipitacion"]) |> Enum.max() |> max(1)
    temps = Enum.map(meses, & &1["temperatura"])
    {t_min, t_max} = {Enum.min(temps) - 2, Enum.max(temps) + 2}
    x = fn i -> 12 + i * 28.5 end

    %{
      tope: tope,
      t_max: Enum.max(temps),
      lluvia:
        for {m, i} <- Enum.with_index(meses) do
          alto = m["precipitacion"] / tope * 115
          %{x: x.(i), y: 132 - alto, alto: alto, inicial: Enum.at(@iniciales, i)}
        end,
      linea:
        Enum.map_join(Enum.with_index(temps), " ", fn {t, i} ->
          "#{x.(i) + 11},#{Float.round(132 - (t - t_min) / (t_max - t_min) * 115, 1)}"
        end)
    }
  end

  ## Viento por hora

  attr :v, :map, default: nil
  attr :t, :map, default: nil, doc: "la temperatura por mes y hora local"

  def viento(assigns) do
    assigns = assign(assigns, horas: @horas, meses: @meses)

    ~H"""
    <section class="apartado" id="amb-viento">
      <h3>Hora por hora</h3>
      <.temperaturas :if={@t} t={@t} horas={@horas} meses={@meses} />
      <%= if @v do %>
        <p :for={h <- @v["hechos"]}>{h}</p>
        <figure class="viento">
          <figcaption>
            Hacia dónde sopla a cada hora (local, UTC{@v["utc"]}), promedio de {@v["anios"]} años; más grande, más fuerte
          </figcaption>
          <table>
            <thead>
              <tr>
                <th></th>
                <th :for={h <- @horas} scope="col">{h} h</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={{fila, i} <- Enum.with_index(@v["horas"])}>
                <th scope="row">{String.slice(Enum.at(@meses, i), 0, 3)}</th>
                <td :for={h <- @horas}>
                  <.flecha c={Enum.at(fila, h)} titulo={"#{Enum.at(@meses, i)}, #{h} h"} />
                </td>
              </tr>
            </tbody>
          </table>
        </figure>
        <p class="falta">
          La velocidad es un mínimo: sale del promedio de las componentes, que se cancelan cuando el viento cambia de rumbo.
        </p>
      <% else %>
        <p class="falta">ERA5 por hora no está cargado para esta zona.</p>
      <% end %>
      <p class="fuente">Copernicus · ERA5 por hora, celdas de 28 km</p>
    </section>
    """
  end

  attr :t, :map, required: true
  attr :horas, :list, required: true
  attr :meses, :list, required: true

  # Temperatura por mes y hora: cada celda con su cifra, sobre un tono más rojo o más azul
  # que el promedio de la tabla (de -3 a 3 escalones de 2.5 °C).
  defp temperaturas(assigns) do
    ~H"""
    <p :for={h <- @t["hechos"]}>{h}</p>
    <figure class="temperaturas">
      <figcaption>
        Temperatura a cada hora (local, UTC{@t["utc"]}), °C, promedio de {@t["anios"]} años; más rojo, más cálido que el promedio de {cifra(@t["media"], 1)} °C
      </figcaption>
      <table>
        <thead>
          <tr>
            <th></th>
            <th :for={h <- @horas} scope="col">{h} h</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={{fila, i} <- Enum.with_index(@t["horas"])}>
            <th scope="row">{String.slice(Enum.at(@meses, i), 0, 3)}</th>
            <td
              :for={h <- @horas}
              class={"c#{paso(Enum.at(fila, h) && Enum.at(fila, h) - @t["media"], 2.5)}"}
            >
              {if v = Enum.at(fila, h), do: cifra(v, 0), else: "·"}
            </td>
          </tr>
        </tbody>
      </table>
    </figure>
    """
  end

  attr :c, :map, default: nil
  attr :titulo, :string, required: true

  defp flecha(%{c: nil} = assigns) do
    ~H"""
    <span title={"#{@titulo}: sin dato"}>·</span>
    """
  end

  defp flecha(assigns) do
    c = assigns.c
    escala = min(1.0, 0.45 + c["ms"] / 5)
    assigns = assign(assigns, giro: rem(c["de"] + 180, 360), escala: Float.round(escala, 2))

    ~H"""
    <svg viewBox="-10 -10 20 20" class="flecha" role="img">
      <title>{@titulo}: viene {rumbo(@c["de"])}, {cifra(@c["ms"], 1)} m/s o más</title>
      <g transform={"rotate(#{@giro}) scale(#{@escala})"}>
        <path d="M0 -9 L5 -1 L1.6 -1 L1.6 8 L-1.6 8 L-1.6 -1 L-5 -1 Z" />
      </g>
    </svg>
    """
  end

  @rumbos [
    "del norte",
    "del noreste",
    "del este",
    "del sureste",
    "del sur",
    "del suroeste",
    "del oeste",
    "del noroeste"
  ]
  defp rumbo(grados), do: Enum.at(@rumbos, rem(round(grados / 45), 8))

  ## RENAMECA

  attr :r, :map, required: true

  def renameca(assigns) do
    r = assigns.r

    anios =
      r["parametros"]
      |> Enum.flat_map(&Enum.map(&1["anios"], fn a -> a["anio"] end))
      |> Enum.uniq()
      |> Enum.sort()
      |> Enum.take(-6)

    tope = r["anios"] |> Enum.map(& &1["sitios"]) |> Enum.max(fn -> 0 end)
    assigns = assign(assigns, columnas: anios, tope: tope)

    ~H"""
    <figure :if={length(@r["anios"]) > 1} class="columnas">
      <figcaption>Sitios medidos por año</figcaption>
      <ol>
        <li
          :for={a <- @r["anios"]}
          title={"#{a["anio"]}: #{a["sitios"]} sitios, #{a["muestreos"]} muestreos"}
        >
          <i style={"height: #{if @tope > 0, do: a["sitios"] / @tope * 100, else: 0}%"}></i>
          <span>{a["anio"] |> to_string() |> String.slice(2, 2)}</span>
        </li>
      </ol>
      <p class="sr-only">
        {Enum.map_join(@r["anios"], "; ", &"#{&1["anio"]}: #{&1["sitios"]} sitios")}
      </p>
    </figure>
    <div :if={@r["parametros"] != []} class="tabla-ancha">
      <table class="libro agua" id="amb-renameca">
        <thead>
          <tr>
            <th>Mediana del año</th>
            <th :for={a <- @columnas} class="n">{a}</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={p <- @r["parametros"]}>
            <td>{p["nombre"]} <small>{p["unidad"]}</small></td>
            <td :for={a <- @columnas} class="n">
              <.mediana m={Enum.find(p["anios"], &(&1["anio"] == a))} />
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p :if={@r["parametros"] != []} class="falta">
      ● medición; ○ el valor es un límite del laboratorio («&lt;» o «&gt;»), no una medición: «&lt;10» es «menos de 10».
    </p>
    <p class="fuente">Conagua · RENAMECA, todos los monitoreos 2012-2025</p>
    """
  end

  attr :m, :map, default: nil

  defp mediana(%{m: nil} = assigns), do: ~H""

  defp mediana(assigns) do
    ~H"""
    <span
      class={["punto-agua", @m["limite"] && "limite"]}
      title={"#{@m["muestras"]} muestras, #{@m["limites"]} con límite"}
    >
      {if @m["limite"], do: "○", else: "●"}
    </span>
    {@m["signo"]}{cifra(@m["valor"], decimales(@m["valor"]))}
    """
  end

  # Lo bastante para no leer «<0.00» en un límite de 0.005.
  defp decimales(v) when v < 0.1, do: 3
  defp decimales(v) when v < 10, do: 2
  defp decimales(_v), do: 0

  ## Salud

  attr :s, :map, required: true

  def salud(assigns) do
    s = assigns.s
    assigns = assign(assigns, cortes: Enum.uniq([s["desde"], 2019, s["hasta"]]))

    ~H"""
    <h3>Enfermedades de origen hídrico</h3>
    <p class="nivel ajeno">De todo el estado: no hay cifra por municipio</p>
    <p :for={h <- @s["hechos"]}>{h}</p>
    <div class="tabla-ancha">
      <table class="libro" id="amb-salud">
        <thead>
          <tr>
            <th>Por 100 mil habitantes</th>
            <th></th>
            <th :for={a <- @cortes} class="n">{a}</th>
          </tr>
        </thead>
        <tbody>
          <%= for e <- @s["enfermedades"], {serie, i} <- Enum.with_index(e["series"]) do %>
            <tr class={i > 0 && "otra"}>
              <td title={e["enfermedad"]}>{if i == 0, do: corto(e["enfermedad"])}</td>
              <td>{serie["nombre"]}</td>
              <td :for={a <- @cortes} class="n">{tasa(serie["anios"], a)}</td>
            </tr>
          <% end %>
        </tbody>
      </table>
    </div>
    <p class="fuente">Secretaría de Salud · Anuario de Morbilidad, casos probables notificados</p>
    """
  end

  defp corto(nombre), do: nombre |> String.split(" (") |> hd()

  defp tasa(anios, a) do
    case Enum.find(anios, fn [anio, _] -> anio == a end) do
      [_, nil] -> "sin dato"
      [_, v] -> cifra(v, if(v < 10, do: 1, else: 0))
      nil -> "sin dato"
    end
  end
end
