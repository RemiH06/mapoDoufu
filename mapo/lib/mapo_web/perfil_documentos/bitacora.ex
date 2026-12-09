defmodule MapoWeb.PerfilDocumentos.Bitacora do
  @moduledoc """
  La bitácora de campo: clima y ambiente (sesión 32). Uno de los papeles de `/perfil`
  (`MapoWeb.PerfilDocumentos`), en cinco apartados, cada uno con su fuente y su nivel:
  el clima de referencia de INEGI, ERA5 por mes y por hora
  (`MapoWeb.PerfilDocumentos.BitacoraGraficas`), el aire de SINAICA y el agua y la
  salud. Llega aparte del perfil (`perfil["ambiente"]`, de `mapo_core/ambiente.py`)
  para no hacerlo esperar; mientras, dice que se consulta.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos, only: [nivel: 1]

  alias MapoWeb.PerfilDocumentos.BitacoraGraficas, as: G
  alias MapoWeb.PerfilDocumentos.BitacoraNormales

  @c3s "Copernicus Climate Change Service"
  @refs %{
    "clima" => %{
      clave: "inegi_climas",
      autor: "INEGI",
      autor_largo: "Instituto Nacional de Estadística y Geografía",
      titulo: "Conjuntos de datos vectoriales de climas y fisiográficos, escala 1:1 000 000",
      url: nil
    },
    "era5_land" => %{
      clave: "c3s_era5_land",
      autor: @c3s,
      titulo: "ERA5-Land monthly averaged data from 1950 to present",
      url: "https://doi.org/10.24381/cds.68d2bb30"
    },
    "era5_hora" => %{
      clave: "c3s_era5_hora",
      autor: @c3s,
      titulo: "ERA5 hourly data on single levels from 1940 to present",
      url: "https://doi.org/10.24381/cds.adbb2d47"
    },
    "sina" => %{
      clave: "conagua_sina",
      autor: "Conagua",
      autor_largo: "Comisión Nacional del Agua",
      titulo: "Sistema Nacional de Información del Agua (SINA)",
      url: nil
    },
    "sinaica" => %{
      clave: "inecc_sinaica",
      autor: "INECC",
      autor_largo: "Instituto Nacional de Ecología y Cambio Climático",
      titulo: "Sistema Nacional de Información de la Calidad del Aire (SINAICA)",
      url: "https://sinaica.inecc.gob.mx/"
    },
    "morbilidad" => %{
      clave: "dge_morbilidad",
      autor: "Secretaría de Salud",
      autor_largo: "Secretaría de Salud, Dirección General de Epidemiología",
      titulo: "Anuario de Morbilidad 1984-2025",
      url: "https://epidemiologia.salud.gob.mx/anuario/html/index.html"
    }
  }

  @doc "Una referencia de las fuentes del papel, para citarla desde otra vista."
  def ref(clave), do: @refs[clave]
  @simat "http://www.aire.cdmx.gob.mx/"
  @aire [{"PM2.5", "PM2.5"}, {"PM10", "PM10"}, {"O3", "Ozono"}]
  @lineas [
    {"isoyeta", "Lluvia anual"},
    {"isoterma", "Temperatura media"},
    {"evapotranspiracion", "Evapotranspiración"}
  ]

  attr :perfil, :map, required: true
  slot :inner_block

  def bitacora(assigns) do
    assigns = assign(assigns, a: assigns.perfil["ambiente"])

    ~H"""
    <article
      id="doc-ambiente"
      class="documento pegado d-ambiente"
      data-piel="comercio"
      aria-labelledby="t-amb"
    >
      <span class="pestana-carpeta">INEGI · ERA5 · SINAICA · Conagua · Salud</span>
      <header>
        <h2 id="t-amb">Clima y ambiente</h2>
        <span class="tipo">Bitácora de campo</span>
      </header>

      <%= cond do %>
        <% is_nil(@a) -> %>
          <p class="consultando" role="status">Consultando el clima, el aire y el agua...</p>
        <% @a["error"] || is_nil(@a["clima"]) -> %>
          <p class="falta">
            No se pudo consultar el clima y el ambiente de la zona. Inténtalo de nuevo en un momento.
          </p>
        <% true -> %>
          <div class="bitacora">
            <.clima c={@a["clima"]} perfil={@perfil} de={@a["era5"]["nivel"]} />
            <G.era5 e={@a["era5"]} perfil={@perfil} />
            <G.viento v={@a["era5"]["viento"]} t={@a["era5"]["temperatura_hora"]} />
            <.aire aire={@a["aire"]} />
            <.agua agua={@a["agua"]} salud={@a["salud"]} perfil={@perfil} />
          </div>
      <% end %>
      {render_slot(@inner_block)}
    </article>
    """
  end

  attr :c, :map, required: true
  attr :perfil, :map, required: true
  attr :de, :string, default: "estado"

  defp clima(assigns) do
    assigns = assign(assigns, renglones: renglones(assigns.c))

    ~H"""
    <section class="apartado" id="amb-clima">
      <h3>Clima de referencia</h3>
      <p class="nivel">De la zona, en mapas de INEGI a 1:1 000 000 (2003 a 2008)</p>
      <dl class="fichas">
        <div :for={{titulo, texto} <- @renglones}>
          <dt>{titulo}</dt>
          <dd>{texto}</dd>
        </div>
      </dl>
      <p class="fuente">
        INEGI · climas de Köppen modificados por García, humedad del suelo, isoyetas e isotermas, fisiografía. El clima de referencia, no el de los últimos años.
      </p>
      <BitacoraNormales.normales n={@c["normales"]} perfil={@perfil} de={@de} />
      <BitacoraNormales.extremos e={@c["extremos"] || []} />
    </section>
    """
  end

  defp renglones(c) do
    canicula = c["canicula_pct"] || 0

    [
      {"Clima", clases(c["clima"], &"#{&1["nombre"]}, #{&1["clave"]}")},
      {"Humedad del suelo", clases(c["humedad_suelo"], &"#{&1["clave"]} (#{&1["nombre"]})")},
      {"Canícula",
       if(canicula > 0,
         do: "Sí, en #{cifra(canicula, 0)} % de la zona",
         else: "No: la sequía de medio verano no llega aquí"
       )},
      {"Relieve", relieve(c)}
    ] ++
      for {capa, titulo} <- @lineas, l = (c["lineas"] || %{})[capa], do: {titulo, linea(capa, l)}
  end

  defp clases(nil, _), do: "sin dato"

  defp clases(lista, texto) do
    # Lo que no llega a medio por ciento de la zona es la orilla de otra clase.
    lista
    |> Enum.reject(&(&1["pct"] < 0.5))
    |> Enum.map_join("; ", fn x ->
      nombre = if x["clave"], do: texto.(x), else: x["nombre"]
      if x["pct"] >= 99.5, do: nombre, else: "#{nombre} (#{cifra(x["pct"], 0)} %)"
    end)
  end

  defp linea(capa, %{"desde" => d, "hasta" => h, "km" => km, "unidad" => u}) do
    {d, h} = {round(d), round(h)}
    valor = if d == h, do: "#{cifra(d)} #{u}", else: "de #{cifra(d)} a #{cifra(h)} #{u}"

    nombre = %{"isoyeta" => "isoyeta", "isoterma" => "isoterma"}[capa] || "línea"

    if km,
      do: "cerca de #{valor} (la #{nombre} más cercana, a #{cifra(round(km))} km)",
      else: valor
  end

  @doc "El relieve, para la ficha y para las pruebas: provincia, subprovincia y topoformas."
  def relieve(c) do
    [c["provincia_fisiografica"], c["subprovincia_fisiografica"], c["topoforma"]]
    |> Enum.reject(&is_nil/1)
    |> Enum.map_join("; ", fn lista -> clases(nombres(lista), & &1["nombre"]) end)
  end

  defp nombres(lista), do: Enum.map(lista, &%{&1 | "nombre" => String.capitalize(&1["nombre"])})

  attr :aire, :map, required: true

  defp aire(assigns) do
    ~H"""
    <section class="apartado" id="amb-aire">
      <h3>Aire</h3>
      <%= if @aire["cdmx"] do %>
        <p class="nivel ajeno">Ciudad de México: sin cifras de SINAICA</p>
        <p>
          SINAICA no llega a los picos de ozono que activaron las contingencias de 2024. Para la Ciudad de México, la fuente es la red de la propia ciudad: <a
            href={simat()}
            rel="noopener noreferrer"
            target="_blank"
          >SIMAT</a>.
        </p>
      <% else %>
        <p class="nivel">Estaciones dentro de la zona o a menos de 5 km</p>
        <p :for={h <- @aire["hechos"]}>{h}</p>
        <div :if={@aire["estaciones"] != []} class="tabla-ancha">
          <table class="libro aire">
            <thead>
              <tr>
                <th>Estación</th>
                <th :for={{_, nombre} <- aire_cols()} class="n">{nombre}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={e <- Enum.take(@aire["estaciones"], 10)}>
                <td>{e["nombre"]}</td>
                <td :for={{p, _} <- aire_cols()} class="n">{medida_aire(e["parametros"][p])}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p :if={@aire["estaciones"] != []} class="falta">
          Promedio de los días con 18 horas o más del último año completo; abajo, el peor día. PM en µg/m³, ozono en ppm. Si más de 5 % de las horas quedó fuera de rango se avisa (*), y con más de 25 % no hay cifra.
        </p>
      <% end %>
      <p class="fuente">INECC · SINAICA, datos crudos por hora, sin validar</p>
    </section>
    """
  end

  defp simat, do: @simat
  defp aire_cols, do: @aire

  defp medida_aire(nil), do: "sin medir"

  defp medida_aire(%{"promedio" => nil, "dias" => 0} = m),
    do: con_nota("sin cifra", "#{m["anio"]}: ningún día con 18 horas")

  defp medida_aire(%{"promedio" => nil} = m),
    do: con_nota("sin cifra", "#{cifra(m["fuera_pct"], 0)} % fuera de rango")

  defp medida_aire(m) do
    d = if m["unidad"] == "ppm", do: 3, else: 1

    con_nota(
      "#{cifra(m["promedio"], d)}#{if m["aviso"], do: "*"}",
      "#{m["anio"]} · peor día #{cifra(m["peor_dia"], d)}"
    )
  end

  defp con_nota(cifra, nota) do
    assigns = %{cifra: cifra, nota: nota}

    ~H"""
    {@cifra}<small>{@nota}</small>
    """
  end

  attr :agua, :map, required: true
  attr :salud, :map, default: nil
  attr :perfil, :map, required: true

  defp agua(assigns) do
    ~H"""
    <section class="apartado" id="amb-agua">
      <h3>Agua y salud</h3>
      <p class="nivel">Calidad del agua: sitios de la RENAMECA dentro de la zona</p>
      <p :for={h <- @agua["renameca"]["hechos"]}>{h}</p>
      <G.renameca r={@agua["renameca"]} />

      <h3>Cloración</h3>
      <.nivel perfil={@perfil} de="por_municipio" />
      <table :if={@agua["cloracion"] != []} class="libro" id="amb-cloracion">
        <thead>
          <tr>
            <th>Municipio</th>
            <th class="n">2010</th>
            <th class="n">2023</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={m <- Enum.take(@agua["cloracion"], 12)}>
            <td>{m["nombre"]}</td>
            <td class="n">{pct_o_nada(m["2010"])}</td>
            <td class="n">{pct_o_nada(m["2023"])}</td>
          </tr>
        </tbody>
      </table>
      <p :if={@agua["cloracion"] == []} class="falta">
        El SINA no trae cloración de estos municipios.
      </p>
      <p class="fuente">Conagua · SINA, eficiencia de cloración del agua que se entrega</p>

      <G.salud :if={@salud} s={@salud} />
    </section>
    """
  end

  defp pct_o_nada(nil), do: "sin dato"
  defp pct_o_nada(v), do: "#{cifra(v, 1)} %"

  @doc """
  Las fuentes del papel para "Cómo citar" (`MapoWeb.PerfilLive.Citas`): solo las que
  trajeron algo para esta zona.
  """
  def fuentes(nil), do: []
  def fuentes(%{"error" => true}), do: []

  def fuentes(a) do
    e = a["era5"] || %{}
    m = e["mensual"]
    s = a["salud"]

    [{@refs["clima"], nil}] ++
      si(m, {@refs["era5_land"], m && "#{m["desde"]} a #{m["hasta"]}"}) ++
      si(e["viento"], {@refs["era5_hora"], nil}) ++
      si(e["sesgo"] not in [nil, []], {@refs["sina"], nil}) ++
      si(get_in(a, ["aire", "estaciones"]) not in [nil, []], {@refs["sinaica"], nil}) ++
      si(get_in(a, ["agua", "renameca", "sitios"]) not in [nil, 0], {"renameca", nil}) ++
      si(s, {@refs["morbilidad"], s && "#{s["desde"]} a #{s["hasta"]}"})
  end

  defp si(nil, _), do: []
  defp si(false, _), do: []
  defp si(_, x), do: [x]
end
