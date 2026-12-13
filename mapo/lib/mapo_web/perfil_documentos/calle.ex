defmodule MapoWeb.PerfilDocumentos.Calle do
  @moduledoc """
  La libreta de levantamiento: cómo es caminar la zona, sin puntaje
  (docs/producto/caminabilidad.md). Lo que vio el censo en cada frente de manzana
  (Entorno Urbano 2020), la red de calles de OpenStreetMap y la mezcla de negocios
  del DENUE por AGEB, el calor, el dosel, la altura de los edificios y su sombra
  por manzana en las metrópolis con rásteres, y el viento por AGEB. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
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

  @metropolis "Guadalajara, Monterrey, Valle de México, Puebla, León, Mérida, Hermosillo, Querétaro,
               Tijuana, Juárez, San Luis Potosí, Toluca, Aguascalientes, La Laguna, Mexicali, Saltillo,
               Chihuahua, Culiacán, Cuernavaca, Morelia, Villahermosa y Cancún"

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
    "marco" => %{
      clave: "inegi_mg2020",
      autor: "INEGI",
      autor_largo: "Instituto Nacional de Estadística y Geografía",
      anio: "2020",
      titulo: "Marco Geoestadístico, Censo de Población y Vivienda 2020: frentes de manzana",
      url: "https://www.inegi.org.mx/temas/mg/"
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
    },
    "edificios" => %{
      clave: "google_open_buildings_25d",
      autor: "Google Research",
      anio: "2023",
      titulo: "Open Buildings 2.5D Temporal, altura de edificios 2023 (Sirko et al., CC BY 4.0)",
      url: "https://sites.research.google/gr/open-buildings/temporal/"
    },
    "viento" => %{
      clave: "dtu_gwa4",
      autor: "DTU",
      autor_largo: "Technical University of Denmark",
      anio: "2023",
      titulo:
        "Global Wind Atlas 4.0, velocidad media del viento a 10 m (Davis et al., BAMS, CC BY 4.0)",
      url: "https://globalwindatlas.info"
    },
    "relieve" => %{
      clave: "copernicus_glo30",
      autor: "Copernicus",
      autor_largo:
        "DLR e.V. y Airbus Defence and Space, programa Copernicus de la Unión Europea y la ESA",
      anio: "2021",
      titulo: "Copernicus DEM GLO-30, modelo de elevación de 30 m",
      url: "https://doi.org/10.5270/ESA-c5d3d65"
    },
    "overture" => %{
      clave: "overture_buildings",
      autor: "Overture Maps Foundation",
      anio: "2026",
      titulo: "Overture Maps, tema buildings, edición 2026-11-18.0 (ODbL 1.0)",
      url: "https://docs.overturemaps.org/guides/buildings/"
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

        <.edificios s={@c["sombra"]} v={@c["viento"]} metropolis={@metropolis} />
      </div>
      <p :if={is_nil(@c)} class="falta">No hay manzanas del censo en esta zona.</p>

      <p class="fuente">
        INEGI · Entorno urbano 2020 · OpenStreetMap · DENUE{@amb && " · Landsat · Meta y WRI"}{@c &&
          @c["sombra"] && " · Google Open Buildings"}{@c && @c["viento"] &&
          " · Global Wind Atlas (DTU)"}
      </p>
      {render_slot(@inner_block)}
    </article>
    """
  end

  @horas [{"9 h", "09"}, {"12 h", "12"}, {"15 h", "15"}]
  @meses [{"Junio", "jun"}, {"Diciembre", "dic"}]

  attr :s, :map, default: nil
  attr :v, :map, default: nil
  attr :metropolis, :string, required: true

  # Altura, sombra de los edificios sobre la banqueta y viento: sus propias fuentes y su nota.
  defp edificios(assigns) do
    assigns = assign(assigns, horas: @horas, meses: @meses)

    ~H"""
    <section class="anexo" aria-labelledby="t-calle-edificios">
      <h3 id="t-calle-edificios">Edificios, sombra y viento</h3>
      <%= if @s do %>
        <p>
          Parte de la banqueta a la sombra de los edificios, mediana de {cuantos(
            @s["manzanas"],
            "manzana",
            "manzanas"
          )}. Altura media de los edificios: {metros(@s["altura_m"])}.
        </p>
        <table class="calle-frentes">
          <thead>
            <tr>
              <th scope="col">Hora local</th>
              <th :for={{h, _} <- @horas} scope="col">{h}</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{mes, m} <- @meses}>
              <th scope="row">{mes}</th>
              <td :for={{_, h} <- @horas} class="num">{pct(@s["sombra_#{m}_#{h}"])}</td>
            </tr>
          </tbody>
        </table>
        <p class="falta">
          Solo la de los edificios, no la de los árboles ni la del relieve: alturas de Google de
          2023 a 4 m (error absoluto mediano de 1.2 m; subestima los de 12 a 30 m), sobre una
          franja de 4 m alrededor de la manzana.
        </p>
      <% else %>
        <p class="falta">Altura y sombra solo están para las metrópolis de {@metropolis}.</p>
      <% end %>
      <dl :if={@v} class="casillas">
        <.casilla
          titulo="Viento medio a 10 m"
          valor={"#{cifra(@v["viento_ms"] / 1, 1)} m/s"}
          nota={"mediana de #{cuantos(@v["agebs"], "AGEB", "AGEB")}, de #{cifra(@v["min_ms"] / 1, 1)} a #{cifra(@v["max_ms"] / 1, 1)}"}
        />
      </dl>
      <p :if={@v} class="falta">
        Promedio de largo plazo a cielo abierto, en celdas de unos 270 m: no ve los edificios.
        Del Global Wind Atlas 4.0, de la Universidad Técnica de Dinamarca (DTU) con el Banco
        Mundial, datos de Vortex y fondos de ESMAP.
      </p>
    </section>
    """
  end

  defp metros(nil), do: "sin dato"
  defp metros(m), do: "#{cifra(m / 1, 1)} m"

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
      si(c["ambiente"], {@refs["dosel"], nil}) ++
      si(c["sombra"], {@refs["edificios"], "2023"}) ++
      si(c["viento"], {@refs["viento"], nil})
  end

  defp si(nil, _), do: []
  defp si(_, x), do: [x]
end
