defmodule MapoWeb.PerfilDocumentos.Calle do
  @moduledoc """
  La libreta de levantamiento: cómo es caminar la zona, sin puntaje
  (docs/producto/caminabilidad.md). Lo que vio el censo en cada frente de manzana
  (Entorno Urbano 2020), la red de calles de OpenStreetMap y la mezcla de negocios
  del DENUE por AGEB, y el calor y la sombra de árboles por manzana en las
  metrópolis con rásteres. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  @elementos [
    {"banqueta", "Banqueta"},
    {"rampa", "Rampa para silla de ruedas"},
    {"paso_peatonal", "Paso peatonal"},
    {"arboles", "Árboles"},
    {"alumbrado", "Alumbrado público"},
    {"restriccion_peatones", "Paso restringido a peatones"}
  ]

  @metropolis "Guadalajara, Monterrey, Valle de México, Puebla, León, Mérida y Hermosillo"

  @refs %{
    "entorno" => %{
      clave: "inegi_ceu2020",
      autor: "INEGI",
      autor_largo: "Instituto Nacional de Estadística y Geografía",
      anio: "2021",
      titulo:
        "Censo de Población y Vivienda 2020: características del entorno urbano, microdatos",
      url: "https://www.inegi.org.mx/programas/ccpv/2020/#microdatos"
    },
    "landsat" => %{
      clave: "usgs_landsat_c2l2",
      autor: "USGS",
      autor_largo: "U.S. Geological Survey",
      titulo: "Landsat 8 y 9 Collection 2 Level-2, temperatura de superficie",
      url: "https://www.usgs.gov/landsat-missions/landsat-collection-2-level-2-science-products"
    },
    "dosel" => %{
      clave: "meta_wri_dosel",
      autor: "Meta y World Resources Institute",
      anio: "2024",
      titulo: "High Resolution Canopy Height Maps (Tolan et al., CC BY 4.0)",
      url: "https://doi.org/10.1016/j.rse.2023.113888"
    }
  }

  @doc "Una referencia propia para `MapoWeb.Cita.armar/2` (también la usa el acetato de /mapa)."
  def ref(clave), do: @refs[clave]

  attr :perfil, :map, required: true
  slot :inner_block

  def calle(assigns) do
    c = assigns.perfil["calle"]

    assigns =
      assign(assigns,
        c: c,
        filas: filas(c && c["entorno"]),
        red: c && c["red"],
        amb: c && c["ambiente"],
        metropolis: @metropolis
      )

    ~H"""
    <article
      id="doc-calle"
      class="documento pegado d-calle"
      data-piel="movilidad"
      aria-labelledby="t-calle"
    >
      <span class="pestana-carpeta">INEGI · OSM · 2020</span>
      <header>
        <h2 id="t-calle">Calle a pie</h2>
        <span class="tipo">Libreta de levantamiento</span>
      </header>
      <.nivel perfil={@perfil} de="zona" />

      <div :if={@c} class="libreta">
        <section class="anexo" aria-labelledby="t-calle-frentes">
          <h3 id="t-calle-frentes">Lo que vio el censo en cada frente</h3>
          <%= if @filas do %>
            <p>
              Personas cuya manzana tiene cada cosa en todos, algunos o ningún frente.
              El censo recorrió las manzanas de {cifra(@c["personas_entorno"] || 0)} de {cifra(
                @c["personas"] || 0
              )} personas de la zona.
            </p>
            <table class="calle-frentes">
              <thead>
                <tr>
                  <th scope="col">En la manzana</th>
                  <th scope="col">Todos</th>
                  <th scope="col">Algunos</th>
                  <th scope="col">Ninguno</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={f <- @filas}>
                  <th scope="row">{f.nombre}</th>
                  <td class="num">{pct(f.todos)}</td>
                  <td class="num">{pct(f.algunos)}</td>
                  <td class="num">{pct(f.ninguno)}</td>
                </tr>
              </tbody>
            </table>
            <p class="falta">
              De febrero de 2020, solo en localidades de 2,500 habitantes y más y cabeceras
              municipales. Un paso restringido es una reja, pluma o caseta que impide pasar.
            </p>
          <% else %>
            <p class="falta">
              El censo no recorrió las calles de esta zona: solo levantó el entorno urbano de
              localidades de 2,500 habitantes y más y de las cabeceras municipales.
            </p>
          <% end %>
        </section>

        <section class="anexo" aria-labelledby="t-calle-red">
          <h3 id="t-calle-red">Traza y negocios</h3>
          <%= if @red do %>
            <dl class="casillas">
              <.casilla
                titulo="Cruces de calles"
                valor={
                  if @red["cruces_km2"], do: "#{cifra(@red["cruces_km2"])} por km²", else: "sin dato"
                }
              />
              <.casilla
                titulo="Calles sin salida"
                valor={pct(@red["puntas_pct"])}
                nota="de los cruces y puntas"
              />
              <.casilla
                titulo="Perímetro de manzana"
                valor={
                  if @red["perimetro_manzana_m"],
                    do: "#{cifra(@red["perimetro_manzana_m"])} m",
                    else: "sin dato"
                }
                nota="mediana"
              />
              <.casilla
                titulo="Mezcla de negocios"
                valor={dato(@red["mezcla"], 2)}
                nota={"de 0 (un solo giro) a 1, mediana de #{cuantos(@red["agebs_con_mezcla"], "AGEB", "AGEB")} con 10 negocios o más"}
              />
            </dl>
            <p class="falta">
              De las {cuantos(@red["agebs"], "AGEB urbana", "AGEB urbanas")} que toca la zona. Los cruces a 12 m o menos cuentan como uno.
            </p>
          <% else %>
            <p class="falta">Sin AGEB urbanas con red de calles en esta zona.</p>
          <% end %>
        </section>

        <section class="anexo" aria-labelledby="t-calle-calor">
          <h3 id="t-calle-calor">Calor y sombra</h3>
          <%= if @amb do %>
            <dl class="casillas">
              <.casilla
                titulo="Temperatura del suelo"
                valor={grados(@amb["temperatura_c"])}
                nota={rango(@amb)}
              />
              <.casilla
                titulo="Dosel junto a la manzana"
                valor={pct(@amb["dosel_franja_pct"])}
                nota="mediana, franja de 15 m"
              />
            </dl>
            <p class="falta">
              Temperatura de superficie, no del aire: mediana de la temporada seca de 2025 en {cuantos(
                @amb["manzanas"],
                "manzana",
                "manzanas"
              )}. Dosel: árboles de 3 m o más.
            </p>
          <% else %>
            <p class="falta">
              Calor y dosel por manzana solo están para las metrópolis de {@metropolis}.
            </p>
          <% end %>
        </section>
      </div>
      <p :if={is_nil(@c)} class="falta">No hay manzanas del censo en esta zona.</p>

      <p class="fuente">
        INEGI · Entorno urbano 2020 · OpenStreetMap · DENUE{@amb && " · Landsat · Meta y WRI"}
      </p>
      {render_slot(@inner_block)}
    </article>
    """
  end

  # % de las personas con dato de cada elemento: así "sin dato" no se cuenta como "no".
  defp filas(nil), do: nil

  defp filas(entorno) do
    por_clave = Map.new(entorno, &{&1["clave"], &1})

    for {clave, nombre} <- @elementos, e = por_clave[clave] do
      total = e["todos"] + e["algunos"] + e["ninguno"]
      parte = fn n -> if total > 0, do: n / total * 100 end

      %{
        nombre: nombre,
        todos: parte.(e["todos"]),
        algunos: parte.(e["algunos"]),
        ninguno: parte.(e["ninguno"])
      }
    end
  end

  defp grados(nil), do: "sin dato"
  defp grados(t), do: "#{cifra(t / 1, 1)} °C"

  defp rango(%{"temperatura_p10" => a, "temperatura_p90" => b})
       when is_number(a) and is_number(b),
       do: "mediana; 8 de cada 10 manzanas entre #{cifra(a / 1, 1)} y #{cifra(b / 1, 1)} °C"

  defp rango(_), do: "mediana de las manzanas"

  @doc "Lo que el papel cita: solo lo que mostró."
  def fuentes(nil), do: []

  def fuentes(c) do
    si(c["entorno"], {@refs["entorno"], "2020"}) ++
      si(c["red"], {"osm", nil}) ++
      si(c["red"], {"denue", nil}) ++
      si(c["ambiente"], {@refs["landsat"], "2025"}) ++
      si(c["ambiente"], {@refs["dosel"], nil})
  end

  defp si(nil, _), do: []
  defp si(_, x), do: [x]
end
