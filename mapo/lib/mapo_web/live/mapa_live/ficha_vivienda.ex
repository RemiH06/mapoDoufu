defmodule MapoWeb.MapaLive.FichaVivienda do
  @moduledoc """
  La ficha de un municipio en la cinta de vivienda (docs/producto/vista-vivienda.md):
  una columna por fuente (SHF, SNIIV, Intercensal y ENVI) con su nivel, y la
  serie del índice SHF dibujada en SVG.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  attr :ficha, :map, required: true

  def ficha_vivienda(assigns) do
    ~H"""
    <div id="ficha-vivienda" class="cinta-ficha">
      <div class="cinta-ficha-titulo">
        <h3>{@ficha["nombre"]}</h3>
        <button type="button" phx-click="cerrar_ficha_vivienda" class="enlace">Cerrar</button>
      </div>

      <div class="fuentes">
        <section aria-label="Índice SHF">
          <h4>Índice SHF de precios</h4>

          <%= if shf = @ficha["shf"] do %>
            <p class="nivel">
              {nivel_shf(shf)} · 2018 = 100
            </p>

            <dl class="ficha-datos">
              <dt>{shf["ultimo"]["anio"]} T{shf["ultimo"]["trimestre"]}</dt>

              <dd>{cifra(shf["ultimo"]["indice"] * 1.0)}</dd>

              <dt>Cambio en un año</dt>

              <dd>{con_unidad(shf["variacion_anual"], "%")}</dd>

              <%= if av = shf["avaluos"] do %>
                <dt>Avalúos en {av["anio"]}</dt>

                <dd>{cifra(av["total"])}</dd>

                <dt>Menos avalúos, {av["minimo"]["anio"]}</dt>

                <dd>{cifra(av["minimo"]["total"])}</dd>
              <% end %>
            </dl>

            <p :if={texto = avaluos_sin_indice(shf["avaluos"])} class="nivel">{texto}</p>
            <.serie_shf serie={shf["serie"]} nombre={shf["nombre"]} />
          <% else %>
            <p class="nivel">Sin serie cargada.</p>
          <% end %>
        </section>

        <section aria-label="SNIIV">
          <h4>Créditos y subsidios (SNIIV)</h4>

          <%= if sniiv = @ficha["sniiv"] do %>
            <p class="nivel">
              Del municipio, {sniiv["anio"]}. Lo prestado, no el precio. Acciones · monto promedio.
            </p>

            <dl class="ficha-datos">
              <%= for s <- sniiv["segmentos"] do %>
                <dt>{s["segmento"]}</dt>

                <dd>
                  {cifra(s["acciones"])} · {pesos(s["promedio"])}{con_monto(s)}
                </dd>
              <% end %>
            </dl>

            <p class="nivel">
              Destinos: {Enum.map_join(sniiv["destinos"], ", ", fn [d, n] -> "#{d} (#{cifra(n)})" end)}
            </p>
          <% else %>
            <p class="nivel">Sin registros completos en el SNIIV.</p>
          <% end %>
        </section>

        <section aria-label="Intercensal 2025">
          <h4>Tenencia (Intercensal 2025)</h4>

          <%= if eic = @ficha["eic"] do %>
            <p class="nivel">Del municipio, por muestra. CV: coeficiente de variación.</p>

            <dl class="ficha-datos">
              <%= for e <- eic do %>
                <dt>{e["etiqueta"]}</dt>

                <dd>{valor_eic(e)}</dd>
              <% end %>
            </dl>
          <% else %>
            <p class="nivel">Sin dato de la Intercensal.</p>
          <% end %>
        </section>

        <section aria-label="ENVI 2020">
          <h4>Renta y valor (ENVI 2020)</h4>

          <%= if envi = @ficha["envi"] do %>
            <p class="nivel">Del estado: la ENVI no llega a municipio.</p>

            <dl class="ficha-datos">
              <%= for e <- envi do %>
                <dt>{e["etiqueta"]}</dt>

                <dd>{valor_envi(e)}</dd>
              <% end %>
            </dl>
          <% else %>
            <p class="nivel">Sin dato de la ENVI.</p>
          <% end %>
        </section>
      </div>
    </div>
    """
  end

  defp nivel_shf(%{"nivel" => "municipio"}), do: "Del municipio"

  defp nivel_shf(%{"nivel" => "zm", "nombre" => nombre}),
    do: "De la zona metropolitana de #{nombre} (SUN 2018): SHF no lo publica para este municipio"

  defp nivel_shf(_shf), do: "Del estado: SHF no lo publica para este municipio"

  # Cuánto de la serie de una zona sale de municipios como este, los que no
  # tienen índice propio (docs/fuentes/shf.md).
  defp avaluos_sin_indice(%{"sin_indice" => %{"municipios" => 1, "total" => n}, "total" => total}),
    do:
      "#{cifra(n)} de los #{cifra(total)} avalúos de la zona son de este municipio, el único sin índice propio."

  defp avaluos_sin_indice(%{"sin_indice" => %{"municipios" => m, "total" => n}, "total" => total}),
    do:
      "#{cifra(n)} de los #{cifra(total)} avalúos de la zona son de sus #{m} municipios sin índice propio, este entre ellos."

  defp avaluos_sin_indice(_avaluos), do: nil

  # Serie trimestral del índice SHF: una línea, sin leyenda (el título la
  # nombra), con la base 2018 = 100 punteada. Cada trimestre lleva su <title>
  # para leer el valor al pasar el cursor, y la tabla completa va plegada.
  defp serie_shf(assigns) do
    assigns = assign(assigns, :g, geometria_serie(assigns.serie))

    ~H"""
    <figure class="serie-shf">
      <div class="serie-eje">
        <span>{cifra(@g.hi * 1.0)}</span>
      </div>

      <svg
        viewBox={"0 0 #{@g.ancho} #{@g.alto}"}
        preserveAspectRatio="none"
        role="img"
        aria-label={"Índice SHF de #{@nombre}: #{@g.resumen}"}
      >
        <line
          x1="0"
          x2={@g.ancho}
          y1={@g.y100}
          y2={@g.y100}
          class="serie-base"
          vector-effect="non-scaling-stroke"
        /> <polyline points={@g.puntos} class="serie-linea" vector-effect="non-scaling-stroke" />
        <rect
          :for={h <- @g.huecos}
          x={h.x}
          y="0"
          width={h.ancho}
          height={@g.alto}
          class="serie-hueco"
        >
          <title>{h.texto}</title>
        </rect>
      </svg>

      <div class="serie-eje">
        <span>{cifra(@g.lo * 1.0)}</span>
      </div>

      <figcaption class="serie-eje">
        <span>{@g.desde}</span> <span>base 2018 = 100</span> <span>{@g.hasta}</span>
      </figcaption>

      <details class="serie-tabla">
        <summary>Ver la serie</summary>

        <table>
          <thead>
            <tr>
              <th scope="col">Trimestre</th><th scope="col">Índice</th>
            </tr>
          </thead>

          <tbody>
            <tr :for={[a, t, v] <- Enum.reverse(@serie)}>
              <td>{a} T{t}</td>

              <td>{cifra(v * 1.0)}</td>
            </tr>
          </tbody>
        </table>
      </details>
    </figure>
    """
  end

  # Coordenadas en un lienzo de 300 x 64; el dominio incluye 100 para que la
  # base siempre se vea. El SVG se estira a lo ancho y el trazo no se deforma.
  defp geometria_serie(serie) do
    {ancho, alto, margen} = {300, 64, 3}
    valores = Enum.map(serie, fn [_a, _t, v] -> v end)
    lo = min(Enum.min(valores), 100)
    hi = max(Enum.max(valores), 100)
    n = length(serie)
    paso = if n > 1, do: ancho / (n - 1), else: ancho
    x = fn i -> if n > 1, do: i * paso, else: ancho / 2 end
    y = fn v -> margen + (hi - v) / max(hi - lo, 1.0e-9) * (alto - 2 * margen) end
    [[a0, t0, v0] | _] = serie
    [an, tn, vn] = List.last(serie)

    %{
      ancho: ancho,
      alto: alto,
      lo: lo,
      hi: hi,
      y100: Float.round(y.(100) * 1.0, 2),
      puntos:
        serie
        |> Enum.with_index()
        |> Enum.map_join(" ", fn {[_a, _t, v], i} ->
          "#{Float.round(x.(i) * 1.0, 2)},#{Float.round(y.(v) * 1.0, 2)}"
        end),
      huecos:
        serie
        |> Enum.with_index()
        |> Enum.map(fn {[a, t, v], i} ->
          %{
            x: Float.round(max(x.(i) - paso / 2, 0) * 1.0, 2),
            ancho: Float.round(paso * 1.0, 2),
            texto: "#{a} T#{t}: #{cifra(v * 1.0)}"
          }
        end),
      desde: "#{a0} T#{t0}",
      hasta: "#{an} T#{tn}",
      resumen: "de #{cifra(v0 * 1.0)} en #{a0} T#{t0} a #{cifra(vn * 1.0)} en #{an} T#{tn}"
    }
  end

  def sniiv?(form), do: String.starts_with?(form[:indicador].value || "", "sniiv_")

  defp con_unidad(nil, _unidad), do: "sin dato"
  defp con_unidad(v, "%"), do: "#{cifra(v * 1.0)} %"

  # El promedio sale solo de las acciones con monto; si no son todas, se dice.
  defp con_monto(%{"con_monto" => c, "acciones" => a}) when is_integer(c) and c < a,
    do: " (#{cifra(c)} con monto)"

  defp con_monto(_segmento), do: ""

  defp valor_eic(%{"valor" => nil, "nota" => nota}), do: "sin dato (#{nota || "no publicado"})"
  defp valor_eic(%{"unidad" => "viviendas", "valor" => v}), do: cifra(round(v))

  defp valor_eic(%{"valor" => v, "cv" => cv}) when is_number(cv),
    do: "#{cifra(v * 1.0)} % · CV #{cifra(cv * 1.0)}"

  defp valor_eic(%{"valor" => v}), do: "#{cifra(v * 1.0)} %"

  defp valor_envi(%{"valor" => nil}), do: "sin dato"
  defp valor_envi(%{"unidad" => "pesos", "valor" => v}), do: pesos(v)

  defp valor_envi(%{"valor" => v, "error_estandar" => ee}) when is_number(ee),
    do: "#{cifra(v * 1.0)} % ± #{cifra(ee * 1.0)}"

  defp valor_envi(%{"valor" => v}), do: "#{cifra(v * 1.0)} %"
end
