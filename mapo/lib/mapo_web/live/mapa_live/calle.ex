defmodule MapoWeb.MapaLive.Calle do
  @moduledoc """
  El acetato "Calle a pie" de /mapa (docs/producto/caminabilidad.md): un
  indicador a la vez, por manzana (lo que vio el censo en sus frentes, el calor y
  el dosel, la altura de los edificios y su sombra) o por AGEB (la traza, la mezcla
  de negocios y el viento). Nunca un puntaje que los junte. Lo de los frentes va en
  tres clases fijas (ningún frente, algunos, todos), y la sombra en cortes fijos,
  los mismos en todo el país y a toda hora; lo demás, en cuantiles de la zona.
  Aparte, los edificios en 3D (`MapoWeb.MapaLive.Edificios3d`), que no dependen de la
  zona. Los eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras, only: [cifra: 1]
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Escala
  alias MapoWeb.MapaLive.Edificios3d
  alias MapoWeb.MapaLive.Medidas

  # {clave, nombre, unidad, tipo}: :frentes es el % de los frentes de la manzana.
  @indicadores [
    {"banqueta", "Banqueta", "%", :frentes},
    {"rampa", "Rampa para silla de ruedas", "%", :frentes},
    {"paso_peatonal", "Paso peatonal", "%", :frentes},
    {"arboles", "Árboles", "%", :frentes},
    {"alumbrado", "Alumbrado público", "%", :frentes},
    {"restriccion_peatones", "Paso restringido a peatones", "%", :frentes},
    {"recubrimiento", "Calle pavimentada o empedrada", "%", :frentes},
    {"alumbrado_calle", "Alumbrado en la calle, de cualquier lado", "%", :metros},
    {"banqueta_metros", "Banqueta, de su lado", "%", :metros},
    {"rampa_metros", "Rampa para silla de ruedas, de su lado", "%", :metros},
    {"paso_peatonal_metros", "Paso peatonal, de su lado", "%", :metros},
    {"arboles_metros", "Árboles, de su lado", "%", :metros},
    {"restriccion_peatones_metros", "Paso restringido a peatones, de su lado", "%", :metros},
    {"temperatura", "Temperatura del suelo", "°C", :manzana},
    {"dosel", "Dosel junto a la manzana", "%", :manzana},
    {"copa", "Banqueta bajo copa de árboles", "%", :manzana},
    {"altura", "Altura media de los edificios", "m", :manzana},
    {"sombra_jun_09", "Sombra en la banqueta, junio, 9 h", "%", :manzana},
    {"sombra_jun_12", "Sombra en la banqueta, junio, 12 h", "%", :manzana},
    {"sombra_jun_15", "Sombra en la banqueta, junio, 15 h", "%", :manzana},
    {"sombra_dic_09", "Sombra en la banqueta, diciembre, 9 h", "%", :manzana},
    {"sombra_dic_12", "Sombra en la banqueta, diciembre, 12 h", "%", :manzana},
    {"sombra_dic_15", "Sombra en la banqueta, diciembre, 15 h", "%", :manzana},
    {"cruces", "Cruces de calles por km²", "", :ageb},
    {"puntas", "Calles sin salida", "%", :ageb},
    {"perimetro", "Perímetro de manzana", "m", :ageb},
    {"mezcla", "Mezcla de negocios (0 a 1)", "", :ageb},
    {"viento", "Viento medio a 10 m", "m/s", :ageb}
  ]
  # La sombra de cada hora se pide de algo: los edificios solos (la clave sin más, la de
  # antes de la sesión 41), los árboles, el relieve o todo junto.
  @de_que [
    {"Todo junto: edificios, árboles y relieve", "total"},
    {"Solo los edificios", "edificios"},
    {"Solo los árboles", "arboles"},
    {"Solo el relieve", "relieve"}
  ]
  @nombre_de %{"total" => "de todo", "arboles" => "de los árboles", "relieve" => "del relieve"}
  # En "Qué" la sombra es una sola opción; su hora (una de las seis calculadas) va aparte.
  @horas_sombra for {"sombra_" <> hora, nombre, _, _} <- @indicadores,
                    do:
                      {String.replace(nombre, "Sombra en la banqueta, ", "")
                       |> String.capitalize(), hora}
  @sombras (for {_, de} <- @de_que,
                de != "edificios",
                {"sombra_" <> hora, nombre, u, t} <- @indicadores do
              {"sombra_#{de}_#{hora}",
               String.replace(nombre, "Sombra", "Sombra #{@nombre_de[de]}"), u, t}
            end)
  @claves Enum.map(@indicadores ++ @sombras, &elem(&1, 0))
  @de_sombra_total ["copa" | Enum.map(@sombras, &elem(&1, 0))]
  @frentes ["Ningún frente", "Algunos frentes", "Todos los frentes"]
  # Los de metros y la copa van en clases con nombre: lo que dicen se lee sin la leyenda. La
  # copa es la parte de la franja de banqueta bajo árboles: metros de cada 100.
  @de_su_lado [
    "En nada de su frente",
    "En menos de la mitad",
    "En la mitad o más",
    "En todo su frente"
  ]
  @nombres %{
    "banqueta_metros" => @de_su_lado,
    "rampa_metros" => @de_su_lado,
    "paso_peatonal_metros" => @de_su_lado,
    "arboles_metros" => @de_su_lado,
    "restriccion_peatones_metros" => @de_su_lado,
    "alumbrado_calle" => [
      "Ninguna de sus calles",
      "Menos de la mitad",
      "La mitad o más",
      "Todas sus calles"
    ],
    "copa" => [
      "Sin copa",
      "Menos de 10 m de cada 100",
      "10 a 25 m de cada 100",
      "25 a 50 m de cada 100",
      "Más de la mitad"
    ]
  }
  @unidad_plano %{
    "alumbrado_calle" => "% de los metros de calle",
    "banqueta_metros" => "% de los metros de frente",
    "rampa_metros" => "% de los metros de frente",
    "paso_peatonal_metros" => "% de los metros de frente",
    "arboles_metros" => "% de los metros de frente",
    "restriccion_peatones_metros" => "% de los metros de frente",
    "copa" => "m de cada 100 m de banqueta bajo copa"
  }
  @grupos [
    metros: "Calles en metros (censo 2020 y Marco Geoestadístico)",
    frentes: "Frentes de manzana (censo 2020)",
    manzana: "Calor, árboles y edificios (solo en metrópolis medidas)",
    ageb: "Traza, negocios y viento (por AGEB)"
  ]

  # Frentes: 0, de 1 a 99 y 100, en amarillo a azul; en metros, lo mismo con la mitad
  # partiendo lo de en medio. El calor, de naranja a rojo; el
  # dosel, en verdes; la altura, en viridis; la sombra, en cortes fijos para comparar
  # horas y meses; lo de AGEB, en cividis. Con paleta, la leyenda lleva el color del
  # plano (con la tinta de la capa saldría en blanco).
  @escalas %{
    "frentes" => %{
      paleta: "ylgnbu",
      metodo: "manual",
      clases: 3,
      invertir: false,
      cortes: [0.5, 99.5]
    },
    "temperatura" => %{
      paleta: "orrd",
      metodo: "cuantiles",
      clases: 5,
      invertir: false,
      cortes: []
    },
    "dosel" => %{paleta: "ylgnbu", metodo: "cuantiles", clases: 5, invertir: false, cortes: []},
    "metros" => %{
      paleta: "ylgnbu",
      metodo: "manual",
      clases: 4,
      invertir: false,
      cortes: [0.5, 49.5, 99.5]
    },
    "copa" => %{
      paleta: "ylgnbu",
      metodo: "manual",
      clases: 5,
      invertir: false,
      cortes: [0.5, 10, 25, 50]
    },
    "altura" => %{paleta: "viridis", metodo: "cuantiles", clases: 5, invertir: false, cortes: []},
    "sombra" => %{
      paleta: "cividis",
      metodo: "manual",
      clases: 5,
      invertir: false,
      cortes: [10, 25, 50, 75]
    },
    "ageb" => %{paleta: "cividis", metodo: "cuantiles", clases: 5, invertir: false, cortes: []}
  }

  def claves, do: @claves

  @doc "`{nombre, unidad, tipo}` de un indicador."
  def indicador(clave) do
    {_, nombre, unidad, tipo} = List.keyfind(@indicadores ++ @sombras, clave, 0)
    {nombre, unidad, tipo}
  end

  attr :form, :any, required: true
  attr :puesto, :string, default: nil
  attr :resumen, :map, default: nil
  attr :edificios, :boolean, default: false
  attr :sol, :string, default: "dic_09"

  attr :extras, :map,
    default: %{viento: false, noche: false, medidas: nil},
    doc: "lo prendido del 3D y la lista de metrópolis, si se pidió"

  attr :clima, :map, default: nil

  def cinta_calle(assigns) do
    opciones =
      for {tipo, grupo} <- @grupos,
          do:
            {grupo,
             for({c, n, _, ^tipo} <- @indicadores, !String.starts_with?(c, "sombra_"), do: {n, c}) ++
               if(tipo == :manzana, do: [{"Sombra en la banqueta", "sombra"}], else: [])}

    assigns =
      assign(assigns,
        opciones: opciones,
        de_que: @de_que,
        sombra?: String.starts_with?(assigns.form[:indicador].value || "", "sombra")
      )

    ~H"""
    <.form
      for={@form}
      id="calle_capa_form"
      phx-change="cambiar_calle"
      phx-submit="mostrar_calle"
      class="cinta-campos"
    >
      <.input
        field={@form[:indicador]}
        type="select"
        label="Qué"
        options={@opciones}
        class="cinta-control"
      />
      <.input
        :if={@sombra?}
        field={@form[:de]}
        type="select"
        label="Sombra de"
        options={@de_que}
        class="cinta-control"
      />
      <%!-- La hora de la sombra la elige la barra de la temporada (Edificios3d.cinta_3d). --%>
      <input :if={@sombra?} type="hidden" name={@form[:hora].name} value={@form[:hora].value} />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @puesto, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@puesto} type="button" phx-click="quitar_calle" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p class="cinta-texto">
      Uno a la vez y sin juntarlos en un puntaje. Los frentes son lo que vio el censo en
      2020 (solo en localidades de 2,500 habitantes y más), y en metros con las líneas del
      Marco Geoestadístico; el calor, el dosel y los edificios, por manzana en las
      metrópolis ya medidas (<Medidas.cuales medidas={@extras.medidas} />); la traza, la mezcla y el viento, por AGEB.
    </p>
    <Medidas.lista medidas={@extras.medidas} />

    <ul :if={@resumen} class="cinta-clases" aria-label="Clases">
      <li :for={c <- @resumen.clases}>
        <span class="muestra-grado" style={"--c: #{c.claro}; --c-osc: #{c.oscuro}"} aria-hidden="true"></span>
        {c.nombre}: {cifra(c.n)} {@resumen.unidades}{personas(c.personas)}
      </li>
      <li :if={@resumen.sin_dato > 0}>
        <span class="muestra-grado sin-dato" aria-hidden="true"></span>
        Sin dato: {cifra(@resumen.sin_dato)} {@resumen.unidades}
      </li>
    </ul>

    <Edificios3d.cinta_3d
      edificios={@edificios}
      sol={@sol}
      viento={@extras.viento}
      noche={@extras.noche}
      clima={@clima}
      indicador={@puesto}
    />
    """
  end

  defp personas(nil), do: ""
  defp personas(p), do: ", #{cifra(p)} personas"

  def evento("mostrar_calle", %{"calle_capa" => %{"indicador" => i} = p}, socket) do
    hora = Edificios3d.hora_para_sombra(socket.assigns, p["hora"])
    {:noreply, socket |> poner_calle(clave(con_hora(i, hora), p["de"])) |> sincronizar_url()}
  end

  # Al elegir la sombra, la hora de entrada es diciembre a las 9 h, la de más sombra.
  def evento("cambiar_calle", %{"calle_capa" => p}, socket),
    do:
      {:noreply,
       assign(socket, calle_form: to_form(Map.put_new(p, "hora", "dic_09"), as: "calle_capa"))}

  def evento("quitar_calle", _params, socket) do
    {:noreply,
     socket
     |> assign(calle_indicador: nil, calle_resumen: nil)
     |> push_event("capa_calle", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  # `encuadrar: false` cuando solo cambia la hora de la sombra (la barra del 3D): el plano se
  # queda donde está en vez de volver a la zona entera.
  def poner_calle(socket, clave, opciones \\ [])

  def poner_calle(socket, clave, opciones) when clave in @claves do
    socket = assign(socket, calle_form: to_form(formulario(clave), as: "calle_capa"))
    {nombre, unidad, tipo} = indicador(clave)

    case socket.assigns.zona do
      nil ->
        put_flash(socket, :error, "Elige una zona primero.")

      zona ->
        case MapoCore.Calle.caminabilidad(clave, zona["clave"]) do
          {:ok, %{"features" => []}} ->
            put_flash(
              socket,
              :error,
              "Mapo no tiene manzanas ni AGEB cargadas en esa zona todavía."
            )

          {:ok, %{"features" => features} = geojson} ->
            valores = Enum.map(features, & &1["properties"]["valor_choropleth"])
            escala = Escala.construir(valores, @escalas[escala_de(clave, tipo)])

            socket
            |> assign(
              calle_indicador: clave,
              calle_resumen: resumen(features, escala, tipo, unidad, @nombres[clave])
            )
            |> push_event("capa_calle", %{
              activa: true,
              titulo: nombre,
              unidad: unidad_plano(clave, tipo, unidad),
              geojson: geojson,
              escala: Escala.para_plano(escala || %{cortes: [], colores: nil, opacidades: nil}),
              encuadrar: Keyword.get(opciones, :encuadrar, true),
              # A donde vive la mayoría (donde_vive.js); un estado elegido se ve completo.
              acercar: not String.starts_with?(zona["clave"], "ent:")
            })
            |> actualizar_mesa()

          error ->
            error_de_zona(socket, "Calle a pie", error)
        end
    end
  end

  def poner_calle(socket, _clave, _opciones), do: socket

  # "sombra" y su hora del formulario → "sombra_dic_09"; los enlaces y eventos viejos ya la traen.
  defp con_hora("sombra", hora) do
    if List.keymember?(@horas_sombra, hora, 1), do: "sombra_" <> hora, else: "sombra_dic_09"
  end

  defp con_hora(indicador, _hora), do: indicador

  @doc "La clave del indicador desde el formulario: la hora de la sombra y de qué."
  def clave("sombra_" <> _ = hora, de) when de in ["total", "arboles", "relieve"],
    do: String.replace(hora, "sombra_", "sombra_#{de}_")

  def clave(indicador, _de), do: indicador

  # Al revés, para que el formulario diga lo puesto. Sin "de", la sombra es de todo.
  defp formulario("sombra_" <> resto) do
    case String.split(resto, "_", parts: 2) do
      [de, hora] when de in ["total", "arboles", "relieve"] ->
        %{"indicador" => "sombra", "hora" => hora, "de" => de}

      _ ->
        %{"indicador" => "sombra", "hora" => resto, "de" => "edificios"}
    end
  end

  defp formulario(clave), do: %{"indicador" => clave, "de" => "total", "hora" => "dic_09"}

  defp unidad_plano(_clave, :frentes, _unidad), do: "% de los frentes"
  defp unidad_plano(clave, _tipo, unidad), do: Map.get(@unidad_plano, clave, unidad)

  defp escala_de(_clave, :frentes), do: "frentes"
  defp escala_de(_clave, :ageb), do: "ageb"
  defp escala_de(_clave, :metros), do: "metros"
  defp escala_de("sombra_" <> _, :manzana), do: "sombra"
  defp escala_de(clave, :manzana), do: clave

  def calle_de_url(socket, clave) when clave in @claves, do: poner_calle(socket, clave)
  def calle_de_url(socket, _), do: socket

  @doc """
  Cuántas manzanas o AGEB hay en cada clase, con su color y, por manzana, su
  gente; y cuántas no traen dato. Las clases de frentes llevan su nombre; las de
  cuantiles, su rango.
  """
  def resumen(features, escala, tipo, unidad, nombres \\ nil) do
    props = Enum.map(features, & &1["properties"])
    cortes = (escala && escala.cortes) || []
    n = length(cortes) + 1

    colores =
      (escala && escala.colores) ||
        %{claro: List.duplicate(nil, n), oscuro: List.duplicate(nil, n)}

    clases =
      for i <- 0..(n - 1),
          de_esta =
            Enum.filter(
              props,
              &(&1["valor_choropleth"] && clase(&1["valor_choropleth"], cortes) == i)
            ),
          de_esta != [] do
        gente = de_esta |> Enum.map(& &1["pobtot"]) |> Enum.reject(&is_nil/1)

        %{
          nombre:
            if(nombres, do: Enum.at(nombres, i), else: nombre_clase(tipo, i, escala, unidad)),
          n: length(de_esta),
          personas: if(tipo != :ageb and gente != [], do: Enum.sum(gente)),
          claro: Enum.at(colores.claro, i),
          oscuro: Enum.at(colores.oscuro, i)
        }
      end

    %{
      clases: clases,
      sin_dato: Enum.count(props, &is_nil(&1["valor_choropleth"])),
      unidades: if(tipo == :ageb, do: "AGEB", else: "manzanas")
    }
  end

  # Como en el plano (mapa_tecnico.js): cuántos cortes deja abajo.
  defp clase(v, cortes), do: Enum.count(cortes, &(v > &1))

  defp nombre_clase(:frentes, i, _escala, _unidad), do: Enum.at(@frentes, i)

  defp nombre_clase(_tipo, i, escala, unidad) do
    [de, a] = Enum.slice(escala.limites, i, 2)
    "#{numero(de)} a #{numero(a)}#{if unidad != "", do: " #{unidad}"}"
  end

  defp numero(v) when is_float(v) and v == round(v), do: cifra(round(v))
  defp numero(v) when is_float(v) and abs(v) < 10, do: MapoWeb.Cifras.cifra(v, 2)
  defp numero(v), do: cifra(v)

  @doc """
  Las fuentes de cada indicador para la cita: del catálogo o referencias del papel. La
  sombra de todo junto lleva las tres.
  """
  def citas(clave) do
    ref = &MapoWeb.PerfilDocumentos.Calle.ref/1

    case indicador(clave) do
      {_, _, :frentes} -> [ref.("entorno")]
      {_, _, :metros} -> [ref.("entorno"), ref.("marco")]
      _ when clave == "temperatura" -> [ref.("landsat")]
      _ when clave in ["dosel", "copa"] -> [ref.("dosel")]
      _ when clave == "viento" -> [ref.("viento")]
      _ when clave == "mezcla" -> ["denue"]
      {_, _, :ageb} -> ["osm"]
      _ -> citas_sombra(clave, ref)
    end
  end

  defp citas_sombra("sombra_arboles_" <> _, ref), do: [ref.("dosel")]
  defp citas_sombra("sombra_relieve_" <> _, ref), do: [ref.("relieve")]
  defp citas_sombra("sombra_total_" <> _, ref), do: Enum.map(~w(edificios dosel relieve), ref)
  defp citas_sombra(_clave, ref), do: [ref.("edificios")]

  @doc "La tabla de Mapo de la que sale el indicador, para la fecha de carga."
  def tabla(clave) do
    case indicador(clave) do
      {_, _, :frentes} -> "entorno"
      {_, _, :metros} -> "frentes"
      _ when clave == "viento" -> "viento"
      _ when clave in ~w(temperatura dosel) -> "ambiente_manzana"
      _ when clave in @de_sombra_total -> "sombra_total"
      {_, _, :manzana} -> "sombra"
      _ -> "caminabilidad"
    end
  end
end
