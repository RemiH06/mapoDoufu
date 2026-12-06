defmodule MapoWeb.MapaLive.Calle do
  @moduledoc """
  El acetato "Calle a pie" de /mapa (docs/producto/caminabilidad.md): un
  indicador a la vez, por manzana (lo que vio el censo en sus frentes, el calor y
  el dosel) o por AGEB (la traza y la mezcla de negocios). Nunca un puntaje que
  los junte. Lo de los frentes va en tres clases fijas (ningún frente, algunos,
  todos), las mismas en todo el país; lo demás, en cuantiles de la zona. Los
  eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras, only: [cifra: 1]
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Escala

  # {clave, nombre, unidad, tipo}: :frentes es el % de los frentes de la manzana.
  @indicadores [
    {"banqueta", "Banqueta", "%", :frentes},
    {"rampa", "Rampa para silla de ruedas", "%", :frentes},
    {"paso_peatonal", "Paso peatonal", "%", :frentes},
    {"arboles", "Árboles", "%", :frentes},
    {"alumbrado", "Alumbrado público", "%", :frentes},
    {"restriccion_peatones", "Paso restringido a peatones", "%", :frentes},
    {"recubrimiento", "Calle pavimentada o empedrada", "%", :frentes},
    {"temperatura", "Temperatura del suelo", "°C", :manzana},
    {"dosel", "Dosel junto a la manzana", "%", :manzana},
    {"cruces", "Cruces de calles por km²", "", :ageb},
    {"puntas", "Calles sin salida", "%", :ageb},
    {"perimetro", "Perímetro de manzana", "m", :ageb},
    {"mezcla", "Mezcla de negocios (0 a 1)", "", :ageb}
  ]
  @claves Enum.map(@indicadores, &elem(&1, 0))
  @frentes ["Ningún frente", "Algunos frentes", "Todos los frentes"]

  # Frentes: 0, de 1 a 99 y 100, en amarillo a azul. El calor, de naranja a rojo; el
  # dosel, en verdes; lo de AGEB, en cividis. Con paleta, la leyenda lleva el color del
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
    "ageb" => %{paleta: "cividis", metodo: "cuantiles", clases: 5, invertir: false, cortes: []}
  }

  def claves, do: @claves

  @doc "`{nombre, unidad, tipo}` de un indicador."
  def indicador(clave) do
    {_, nombre, unidad, tipo} = List.keyfind(@indicadores, clave, 0)
    {nombre, unidad, tipo}
  end

  attr :form, :any, required: true
  attr :puesto, :string, default: nil
  attr :resumen, :map, default: nil

  def cinta_calle(assigns) do
    assigns = assign(assigns, opciones: Enum.map(@indicadores, fn {c, n, _, _} -> {n, c} end))

    ~H"""
    <.form for={@form} id="calle_capa_form" phx-submit="mostrar_calle" class="cinta-campos">
      <.input
        field={@form[:indicador]}
        type="select"
        label="Qué"
        options={@opciones}
        class="cinta-control"
      />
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
      2020 (solo en localidades de 2,500 habitantes y más); el calor y el dosel, por manzana en
      siete metrópolis; la traza y la mezcla, por AGEB.
    </p>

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
    """
  end

  defp personas(nil), do: ""
  defp personas(p), do: ", #{cifra(p)} personas"

  def evento("mostrar_calle", %{"calle_capa" => %{"indicador" => i}}, socket),
    do: {:noreply, socket |> poner_calle(i) |> sincronizar_url()}

  def evento("quitar_calle", _params, socket) do
    {:noreply,
     socket
     |> assign(calle_indicador: nil, calle_resumen: nil)
     |> push_event("capa_calle", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  def poner_calle(socket, clave) when clave in @claves do
    socket = assign(socket, calle_form: to_form(%{"indicador" => clave}, as: "calle_capa"))
    {nombre, unidad, tipo} = indicador(clave)

    case socket.assigns.zona do
      nil ->
        put_flash(socket, :error, "Elige una zona primero.")

      zona ->
        case MapoCore.caminabilidad(clave, zona["clave"]) do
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
              calle_resumen: resumen(features, escala, tipo, unidad)
            )
            |> push_event("capa_calle", %{
              activa: true,
              titulo: nombre,
              unidad: if(tipo == :frentes, do: "% de los frentes", else: unidad),
              geojson: geojson,
              escala: Escala.para_plano(escala || %{cortes: [], colores: nil, opacidades: nil})
            })
            |> actualizar_mesa()

          error ->
            error_de_zona(socket, "Calle a pie", error)
        end
    end
  end

  def poner_calle(socket, _clave), do: socket

  defp escala_de(_clave, :frentes), do: "frentes"
  defp escala_de(_clave, :ageb), do: "ageb"
  defp escala_de(clave, :manzana), do: clave

  def calle_de_url(socket, clave) when clave in @claves, do: poner_calle(socket, clave)
  def calle_de_url(socket, _), do: socket

  @doc """
  Cuántas manzanas o AGEB hay en cada clase, con su color y, por manzana, su
  gente; y cuántas no traen dato. Las clases de frentes llevan su nombre; las de
  cuantiles, su rango.
  """
  def resumen(features, escala, tipo, unidad) do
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
          nombre: nombre_clase(tipo, i, escala, unidad),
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

  @doc "La fuente de cada indicador para la cita: una del catálogo o una referencia del papel."
  def cita(clave) do
    case indicador(clave) do
      {_, _, :frentes} -> MapoWeb.PerfilDocumentos.Calle.ref("entorno")
      _ when clave == "temperatura" -> MapoWeb.PerfilDocumentos.Calle.ref("landsat")
      _ when clave == "dosel" -> MapoWeb.PerfilDocumentos.Calle.ref("dosel")
      _ when clave == "mezcla" -> "denue"
      _ -> "osm"
    end
  end

  @doc "La tabla de Mapo de la que sale el indicador, para la fecha de carga."
  def tabla(clave) do
    case indicador(clave) do
      {_, _, :frentes} -> "entorno"
      {_, _, :manzana} -> "ambiente_manzana"
      _ -> "caminabilidad"
    end
  end
end
