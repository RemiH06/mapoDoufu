defmodule MapoWeb.PerfilDocumentos.HojaRuta do
  @moduledoc """
  La hoja de ruta: cuánta gente vive a más de N minutos a pie de cada servicio. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def hoja_ruta(assigns) do
    servicios = assigns.perfil["servicios"] || []

    assigns =
      assign(assigns,
        calculados: Enum.filter(servicios, & &1["calculado"]),
        sin: Enum.reject(servicios, & &1["calculado"])
      )

    ~H"""
    <article
      id="doc-servicios"
      class="documento pegado d-servicios"
      data-piel="movilidad"
      aria-labelledby="t-ser"
    >
      <header>
        <h2 id="t-ser">Servicios a pie</h2>
        <span class="tipo">Hoja de ruta</span>
      </header>
      <.nivel perfil={@perfil} de="zona" />

      <%= if @calculados != [] do %>
        <ul class="ruta-leyenda" aria-hidden="true">
          <li><span class="muestra" data-i="0"></span> 15 min o menos</li>
          <li><span class="muestra" data-i="1"></span> de 15 a 30</li>
          <li><span class="muestra" data-i="2"></span> más de 30</li>
        </ul>
        <ul class="rutas">
          <li :for={s <- @calculados} title={titulo_servicio(s)}>
            <.icono nombre={s["clave"]} />
            <span class="ruta-nombre">
              {s["titulo"]}
              <small :if={s["grupo_etiqueta"] != "personas"}>{s["grupo_etiqueta"]}</small>
              <small :if={falta_calcular(s)}>{falta_calcular(s)}</small>
            </span>
            <span :if={s["cerca_pct"]} class="tramos" role="img" aria-label={titulo_servicio(s)}>
              <i
                :for={{n, i} <- Enum.with_index(s["tramos"])}
                :if={n > 0}
                data-i={i}
                style={"width: #{n / s["con_ruta"] * 100}%"}
              ></i>
            </span>
            <b :if={s["cerca_pct"]} class="num">{pct(s["cerca_pct"])}</b>
            <span :if={!s["cerca_pct"]} class="falta">{sin_servicio(s)}</span>
          </li>
        </ul>
        <p class="falta">
          La cifra es la gente de su grupo a 15 minutos o menos, por calle. Lo que no tiene ruta o no se calcula no cuenta ni cerca ni lejos.
        </p>
      <% else %>
        <p class="falta">Los minutos a pie todavía no se calculan para este estado.</p>
      <% end %>

      <p :if={@calculados != [] and @sin != []} class="falta">
        Aquí no se calcula: {Enum.map_join(@sin, ", ", &String.downcase(&1["titulo"], :default))}.
      </p>

      <p class="fuente">CLUES, DENUE, GTFS y OSM · OSRM a pie, sobre el censo 2020</p>
      {render_slot(@inner_block)}
    </article>
    """
  end

  defp titulo_servicio(%{"cerca_pct" => nil} = s), do: s["titulo"]

  defp titulo_servicio(s) do
    [a, b, c] = s["tramos"]

    "#{s["titulo"]}: #{cifra(a)} #{s["grupo_etiqueta"]} a 15 minutos o menos, #{cifra(b)} de 15 a 30 y #{cifra(c)} a más de 30" <>
      if(s["sin_ruta"] > 0, do: "; #{cifra(s["sin_ruta"])} sin ruta", else: "") <>
      if(s["sin_calcular"] > 0, do: "; #{cifra(s["sin_calcular"])} sin calcular", else: "")
  end

  # La cifra es de lo calculado: si falta más de 1 de cada 20, se dice de cuántos es.
  defp falta_calcular(%{"cerca_pct" => c, "sin_calcular" => x, "con_ruta" => r} = s)
       when is_number(c) do
    todos = r + s["sin_ruta"] + x
    if x * 20 > todos, do: "calculado para #{cifra(r)} de #{cifra(todos)}"
  end

  defp falta_calcular(_s), do: nil

  defp sin_servicio(%{"parcial" => true} = s),
    do:
      "solo se calcula para #{cifra(s["con_ruta"])} de #{cifra(s["con_ruta"] + s["sin_calcular"])}"

  defp sin_servicio(_s), do: "sin gente de este grupo"
end
