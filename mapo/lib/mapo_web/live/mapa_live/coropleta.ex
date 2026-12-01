defmodule MapoWeb.MapaLive.Coropleta do
  @moduledoc """
  El acetato "Censo por AGEB" de /mapa (docs/producto/escalas.md): una o dos
  lecturas del censo, en color, círculos, 3x3 o altura, con su escala, su
  leyenda y su parte del enlace permanente. Los eventos le llegan de
  `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Escalas
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Escala
  alias MapoWeb.LecturaCenso
  alias MapoWeb.Leyenda

  attr :form, :any, required: true
  attr :indicadores, :list, required: true
  attr :activa?, :boolean, required: true
  attr :leyenda, :map, default: nil
  attr :opciones, :map, required: true

  # Qué se lee (indicador, cómo, segundo indicador) se aplica con el botón: pide
  # datos nuevos. Cómo se pinta (la escala) se aplica al cambiarla, sin pedir nada.
  def cinta_coropleta(assigns) do
    l = LecturaCenso.normalizar(assigns.form.params)
    {_modo, aviso} = LecturaCenso.modo(l)
    assigns = assign(assigns, l: l, aviso: aviso, dos_tasas?: LecturaCenso.dos_tasas?(l))

    ~H"""
    <.form
      for={@form}
      id="coropleta_capa_form"
      phx-change="cambiar_coropleta"
      phx-submit="mostrar_coropleta"
      class="cinta-campos cinta-lectura"
    >
      <.input
        field={@form[:indicador]}
        type="select"
        label="Indicador"
        options={@indicadores}
        class="cinta-control"
      />
      <.input
        field={@form[:como]}
        type="select"
        label="Cómo se lee"
        options={LecturaCenso.lecturas(@l["indicador"])}
        class="cinta-control"
      />
      <.input
        :if={@l["b"]}
        field={@form[:b]}
        type="select"
        label="B"
        options={LecturaCenso.conteos_menos(@l["indicador"])}
        class="cinta-control"
      />
      <.input
        field={@form[:indicador2]}
        type="select"
        label="Segundo indicador"
        prompt="Ninguno"
        options={@indicadores}
        class="cinta-control"
      />
      <.input
        :if={@l["indicador2"]}
        field={@form[:como2]}
        type="select"
        label="El segundo, cómo"
        options={LecturaCenso.lecturas(@l["indicador2"], false)}
        class="cinta-control"
      />
      <.input
        :if={@dos_tasas?}
        field={@form[:modo2]}
        type="select"
        label="Dos tasas"
        options={[{"En 3x3", "bivariado"}, {"La segunda como altura", "altura"}]}
        class="cinta-control"
      />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @activa?, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@activa?} type="button" phx-click="quitar_coropleta" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <p :if={@aviso} class="cinta-texto">{@aviso}</p>

    <%!-- Leyenda, fórmula y escala en un solo bloque: separados, la cinta
         crecía hasta tapar el plano. --%>
    <div :if={@activa? and @leyenda} class="cinta-leyendas">
      <.leyenda_coropleta leyenda={@leyenda} />
      <.form_escala
        :if={@leyenda.modo != "circulos"}
        id="coropleta_escala"
        evento="escala_coropleta"
        tinta="demografia"
        opciones={@opciones}
        tres?={@leyenda.modo == "bivariado"}
      />
    </div>
    """
  end

  attr :leyenda, :map, required: true

  defp leyenda_coropleta(assigns) do
    ~H"""
    <div :if={@leyenda.formulas != []} class="escala-formulas">
      <p :for={t <- @leyenda.formulas}>{t.formula}</p>
    </div>

    <Leyenda.clases
      :if={@leyenda.escala}
      escala={@leyenda.escala}
      tinta="demografia"
      titulo={@leyenda.textos.v.nombre}
      unidad={@leyenda.textos.v.unidad}
    />
    <Leyenda.bivariado
      :if={@leyenda.bivariado}
      bivariado={@leyenda.bivariado}
      a={@leyenda.textos.v}
      b={@leyenda.textos.w}
    /> <Leyenda.altura :if={@leyenda.altura} altura={@leyenda.altura} texto={@leyenda.textos.h} />
    <Leyenda.circulos
      :if={@leyenda.circulos}
      circulos={@leyenda.circulos}
      titulo={@leyenda.textos.s.nombre}
      unidad={@leyenda.textos.s.unidad}
    />
    """
  end

  # Lo que se ve en la cinta sigue a lo elegido (B, el segundo, dos tasas),
  # pero el plano cambia hasta "Poner" o "Actualizar".
  def evento("cambiar_coropleta", %{"coropleta_capa" => params}, socket) do
    l = LecturaCenso.normalizar(params)

    {:noreply,
     assign(socket, coropleta_form: to_form(LecturaCenso.params(l), as: "coropleta_capa"))}
  end

  def evento("mostrar_coropleta", %{"coropleta_capa" => params}, socket) do
    {:noreply, socket |> poner_coropleta(params) |> sincronizar_url()}
  end

  # La escala se repinta con los valores que ya están: no se pide nada.
  def evento("escala_coropleta", %{"escala" => params}, socket) do
    opciones = Escala.opciones(params)
    socket = assign(socket, coropleta_opciones: opciones)

    socket =
      case socket.assigns do
        %{coropleta_activa?: true, coropleta_leyenda: %{} = l, coropleta_valores: valores} ->
          leyenda = leyenda_coropleta(l.modo, l.textos, valores, opciones)

          socket
          |> assign(coropleta_leyenda: leyenda)
          |> push_event("escala_coropleta", estilo_coropleta(leyenda))

        _ ->
          socket
      end

    {:noreply, sincronizar_url(socket)}
  end

  def evento("quitar_coropleta", _params, socket) do
    {:noreply,
     socket
     |> assign(
       coropleta_activa?: false,
       coropleta_leyenda: nil,
       coropleta_valores: nil,
       coropleta_lectura: nil
     )
     |> push_event("capa_coropleta", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  # La lectura se calcula aquí (MapoWeb.LecturaCenso) con las columnas que manda
  # mapo_core; al hook viajan solo el polígono, su punto de dentro y el valor
  # de cada canal: `v` color, `s` círculo, `w` el segundo color del 3x3 y `h`
  # la altura.
  def poner_coropleta(socket, params) do
    zona = socket.assigns.zona
    l = LecturaCenso.normalizar(params)
    socket = assign(socket, coropleta_form: to_form(LecturaCenso.params(l), as: "coropleta_capa"))

    if is_nil(zona) do
      put_flash(socket, :error, "Elige una zona primero.")
    else
      case MapoCore.coropleta_censo_poblacion(
             l["indicador"],
             zona["clave"],
             LecturaCenso.extras(l)
           ) do
        {:ok, %{"features" => []}} ->
          put_flash(socket, :error, "Mapo no tiene AGEB o censo cargados en esa zona todavía.")

        {:ok, %{"features" => features}} ->
          {modo, _aviso} = LecturaCenso.modo(l)
          {valores, textos} = canales_coropleta(l, modo, features)
          leyenda = leyenda_coropleta(modo, textos, valores, socket.assigns.coropleta_opciones)

          socket
          |> assign(
            coropleta_activa?: true,
            coropleta_lectura: l,
            coropleta_valores: valores,
            coropleta_leyenda: leyenda
          )
          |> push_event(
            "capa_coropleta",
            Map.merge(
              %{
                activa: true,
                modo: modo,
                textos: textos,
                geojson: %{
                  "type" => "FeatureCollection",
                  "features" => features_coropleta(features, valores)
                }
              },
              estilo_coropleta(leyenda)
            )
          )
          |> actualizar_mesa()

        {:error, _} ->
          put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
      end
    end
  end

  # Qué valor va en cada canal según el modo, con su nombre y su unidad.
  defp canales_coropleta(l, modo, features) do
    valores = fn a, como, b ->
      Enum.map(features, &redondear(LecturaCenso.valor(&1["properties"], a, como, b)))
    end

    primero =
      {valores.(l["indicador"], l["como"], l["b"]),
       LecturaCenso.describir(l["indicador"], l["como"], l["b"])}

    segundo =
      l["indicador2"] &&
        {valores.(l["indicador2"], l["como2"], nil),
         LecturaCenso.describir(l["indicador2"], l["como2"], nil)}

    canales =
      case modo do
        "color" ->
          %{v: primero}

        "circulos" ->
          %{s: primero}

        "bivariado" ->
          %{v: primero, w: segundo}

        "altura" ->
          %{v: primero, h: segundo}

        "color_circulos" ->
          if LecturaCenso.tipo(l["como"]) == :tasa,
            do: %{v: primero, s: segundo},
            else: %{v: segundo, s: primero}
      end

    {Map.new(canales, fn {k, {vals, _}} -> {k, vals} end),
     Map.new(canales, fn {k, {_, d}} -> {k, d} end)}
  end

  defp redondear(v) when is_float(v), do: Float.round(v, 4)
  defp redondear(v), do: v

  defp features_coropleta(features, valores) do
    claves = Map.keys(valores)
    filas = Enum.zip_with(Enum.map(claves, &valores[&1]), & &1)

    Enum.zip_with(features, filas, fn f, fila ->
      props = Map.new(Enum.zip(Enum.map(claves, &Atom.to_string/1), fila))

      %{
        "type" => "Feature",
        "geometry" => f["geometry"],
        "properties" => Map.merge(Map.take(f["properties"] || %{}, ~w(cvegeo centro)), props)
      }
    end)
  end

  defp leyenda_coropleta(modo, textos, valores, opciones) do
    %{
      modo: modo,
      textos: textos,
      formulas: textos |> Map.values() |> Enum.reject(&(&1.formula == &1.nombre)) |> Enum.uniq(),
      escala: if(valores[:v] && modo != "bivariado", do: Escala.construir(valores.v, opciones)),
      bivariado: if(modo == "bivariado", do: Escala.bivariado(valores.v, valores.w, opciones)),
      circulos: if(valores[:s], do: Escala.circulos(valores.s)),
      altura: if(valores[:h], do: altura(valores.h))
    }
  end

  defp altura(valores) do
    case Enum.reject(valores, &is_nil/1) do
      [] ->
        nil

      con_dato ->
        %{min: Enum.min(con_dato), max: Enum.max(con_dato), nulos: Enum.count(valores, &is_nil/1)}
    end
  end

  # Lo que cambia con la escala: viaja al poner la capa y al repintarla.
  defp estilo_coropleta(l) do
    %{
      escala: Escala.para_plano(l.escala),
      bivariado:
        l.bivariado &&
          %{a: l.bivariado.a.cortes, b: l.bivariado.b.cortes, colores: l.bivariado.colores},
      circulos: l.circulos && Map.take(l.circulos, [:max, :radio]),
      altura: l.altura && Map.take(l.altura, [:min, :max])
    }
  end

  def coropleta_de_url(socket, %{"censo" => indicador} = params) when is_binary(indicador) do
    if Enum.any?(LecturaCenso.indicadores(), fn {c, _} -> c == indicador end) do
      socket
      |> assign(coropleta_opciones: Escala.de_url(params["esc"]))
      |> poner_coropleta(%{
        "indicador" => indicador,
        "como" => params["como"],
        "b" => params["b"],
        "indicador2" => params["censo2"],
        "como2" => params["como2"],
        "modo2" => params["modo2"]
      })
    else
      socket
    end
  end

  def coropleta_de_url(socket, _params), do: socket
end
