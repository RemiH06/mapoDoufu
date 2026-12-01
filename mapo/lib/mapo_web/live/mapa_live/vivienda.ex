defmodule MapoWeb.MapaLive.Vivienda do
  @moduledoc """
  El acetato "Vivienda" de /mapa (docs/producto/vista-vivienda.md): un
  indicador de una sola fuente a la vez, por municipio o por AGEB, con su
  escala, la ficha de un municipio al hacer clic y su parte del enlace
  permanente. Los eventos le llegan de `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Escalas
  import MapoWeb.MapaLive.FichaVivienda
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Url

  alias Mapo.MapoCore
  alias MapoWeb.Escala
  alias MapoWeb.Leyenda

  attr :form, :any, required: true
  attr :catalogo, :map, default: nil
  attr :activa?, :boolean, required: true
  attr :escala, :map, default: nil
  attr :opciones, :map, required: true
  attr :meta, :map, default: nil
  attr :ficha, :map, default: nil

  def cinta_vivienda(assigns) do
    ~H"""
    <p :if={is_nil(@catalogo)} class="cinta-texto">
      No se pudo leer la lista de indicadores: mapo_core no responde.
    </p>

    <.form
      :if={@catalogo}
      for={@form}
      id="vivienda_capa_form"
      phx-change="cambiar_vivienda"
      phx-submit="mostrar_vivienda"
      class="cinta-campos"
    >
      <.input
        field={@form[:indicador]}
        type="select"
        label="Indicador"
        options={opciones_vivienda(@catalogo)}
        class="cinta-control"
      />
      <.input
        :if={sniiv?(@form)}
        field={@form[:anio]}
        type="select"
        label="Año"
        prompt="Último completo"
        options={opciones_anios(@catalogo)}
        class="cinta-control"
      />
      <.input
        :if={sniiv?(@form)}
        field={@form[:segmento]}
        type="select"
        label="Segmento"
        prompt="Todos"
        options={@catalogo["segmentos"]}
        class="cinta-control"
      />
      <div class="cinta-botones">
        <.button phx-disable-with="Poniendo..." class="boton primario">
          {if @activa?, do: "Actualizar", else: "Poner"}
        </.button>

        <.button :if={@activa?} type="button" phx-click="quitar_vivienda" class="boton">
          Quitar
        </.button>
      </div>
    </.form>

    <div :if={@meta} class="cinta-texto cinta-metodo">
      <p>
        <b>{@meta["indicador"]["etiqueta"]}</b>, {@meta["indicador"]["unidad"]}, por {@meta["nivel"]}.
      </p>

      <p>{@meta["metodo"]}</p>
    </div>

    <div :if={@activa? and @escala} class="cinta-leyendas">
      <Leyenda.clases escala={@escala} tinta="urbanismo" />
      <Leyenda.confianza :if={confianza(@meta)} tipo={confianza(@meta)} tinta="urbanismo" />
      <.form_escala
        id="vivienda_escala"
        evento="escala_vivienda"
        tinta="urbanismo"
        opciones={@opciones}
      />
    </div>

    <p :if={@activa? and is_nil(@ficha)} class="cinta-texto">
      {if @meta["nivel"] == "AGEB",
        do: "Toca una AGEB para ver su valor o su rango.",
        else: "Toca un municipio para ver sus cuatro fuentes por separado."}
    </p>
    <.ficha_vivienda :if={@ficha} ficha={@ficha} />
    """
  end

  attr :serie, :list, required: true
  attr :nombre, :string, required: true

  defp opciones_vivienda(%{"indicadores" => indicadores}) do
    indicadores
    |> Enum.chunk_by(& &1["fuente"])
    |> Enum.map(fn [%{"fuente" => f} | _] = grupo ->
      {f, Enum.map(grupo, &{"#{&1["etiqueta"]} (#{&1["unidad"]})", &1["clave"]})}
    end)
  end

  defp opciones_anios(%{"anios_sniiv" => anios}) do
    Enum.map(anios, fn
      %{"anio" => a, "meses" => 12} -> {to_string(a), a}
      %{"anio" => a, "meses" => m} -> {"#{a} (#{m} de 12 meses)", a}
    end)
  end

  # El catálogo de la vista se pide la primera vez que se abre su cinta (o
  # cuando la URL trae un indicador de vivienda).
  def cargar_catalogo_vivienda(%{assigns: %{elegida: "vivienda"}} = socket),
    do: catalogo_vivienda(socket)

  def cargar_catalogo_vivienda(socket), do: socket

  defp catalogo_vivienda(%{assigns: %{vivienda_catalogo: nil}} = socket) do
    case MapoCore.vivienda_catalogo() do
      {:ok, catalogo} -> assign(socket, vivienda_catalogo: catalogo)
      {:error, _} -> socket
    end
  end

  defp catalogo_vivienda(socket), do: socket

  # Vivienda dice qué tan confiable es cada valor cuando la fuente lo mide.
  defp confianza(%{"indicador" => %{"clave" => "precio_ageb"}}), do: :rango
  defp confianza(%{"indicador" => %{"clave" => "eic_" <> _}}), do: :cv
  defp confianza(_), do: nil

  def evento("escala_vivienda", %{"escala" => params}, socket) do
    opciones = Escala.opciones(params)
    socket = assign(socket, vivienda_opciones: opciones)

    socket =
      if socket.assigns.vivienda_activa? do
        escala = Escala.construir(socket.assigns.vivienda_valores, opciones)

        socket
        |> assign(vivienda_escala: escala)
        |> push_event("escala_vivienda", %{escala: Escala.para_plano(escala)})
      else
        socket
      end

    {:noreply, sincronizar_url(socket)}
  end

  def evento("cambiar_vivienda", %{"vivienda_capa" => params}, socket) do
    {:noreply, assign(socket, vivienda_form: to_form(params, as: "vivienda_capa"))}
  end

  def evento("mostrar_vivienda", %{"vivienda_capa" => params}, socket) do
    {:noreply, socket |> poner_vivienda(params) |> sincronizar_url()}
  end

  def evento("quitar_vivienda", _params, socket) do
    {:noreply,
     socket
     |> assign(
       vivienda_activa?: false,
       vivienda_escala: nil,
       vivienda_valores: nil,
       vivienda_meta: nil,
       vivienda_ficha: nil
     )
     |> push_event("capa_vivienda", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  # El clic en un municipio del acetato pide su ficha: las cuatro fuentes,
  # cada una con su nivel, en la cinta de la capa.
  def evento("ficha_vivienda", %{"cvegeo" => cvegeo}, socket) when is_binary(cvegeo) do
    {:noreply, socket |> abrir_ficha_vivienda(cvegeo) |> sincronizar_url()}
  end

  def evento("cerrar_ficha_vivienda", _params, socket),
    do: {:noreply, socket |> assign(vivienda_ficha: nil) |> sincronizar_url()}

  def poner_vivienda(socket, params) do
    zona = socket.assigns.zona
    socket = assign(socket, vivienda_form: to_form(params, as: "vivienda_capa"))
    sniiv? = String.starts_with?(params["indicador"] || "", "sniiv_")
    anio = if sniiv?, do: vacio_para_nil(params["anio"])
    segmento = if sniiv?, do: vacio_para_nil(params["segmento"])

    if is_nil(zona) do
      put_flash(socket, :error, "Elige una zona primero.")
    else
      case MapoCore.vivienda_municipios(zona["clave"], params["indicador"], anio, segmento) do
        {:ok, %{"features" => [], "nivel" => "AGEB"}} ->
          put_flash(socket, :error, "Todavía no hay precio de oferta por AGEB en esa zona.")

        {:ok, %{"features" => []}} ->
          put_flash(socket, :error, "No hay municipios cargados en esa zona todavía.")

        {:ok, geojson} ->
          valores = Enum.map(geojson["features"], & &1["properties"]["valor_choropleth"])
          escala = Escala.construir(valores, socket.assigns.vivienda_opciones)
          meta = Map.take(geojson, ~w(indicador nivel anio meses segmento metodo version))

          socket
          |> assign(
            vivienda_activa?: true,
            vivienda_escala: escala,
            vivienda_valores: valores,
            vivienda_meta: meta
          )
          |> push_event("capa_vivienda", %{
            activa: true,
            geojson: geojson,
            escala: Escala.para_plano(escala),
            etiqueta: meta["indicador"]["etiqueta"],
            unidad: meta["indicador"]["unidad"]
          })
          |> actualizar_mesa()

        {:error, {:status, 400, _}} ->
          put_flash(socket, :error, "Ese indicador o segmento no existe.")

        {:error, _} ->
          put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
      end
    end
  end

  # El municipio de la ficha llega como cvegeo; los enlaces de antes de la 29d
  # traen solo el municipio (3 dígitos), del primer estado de la zona.
  defp abrir_ficha_vivienda(socket, <<cve_ent::binary-size(2), cve_mun::binary-size(3)>>),
    do: abrir_ficha_vivienda(socket, cve_ent, cve_mun)

  defp abrir_ficha_vivienda(socket, cve_mun),
    do: abrir_ficha_vivienda(socket, socket.assigns.form[:cve_ent].value, cve_mun)

  defp abrir_ficha_vivienda(socket, cve_ent, cve_mun) do
    case MapoCore.vivienda_ficha(cve_ent, cve_mun) do
      {:ok, ficha} ->
        socket
        |> assign(
          vivienda_ficha: Map.put(ficha, "cvegeo", cve_ent <> cve_mun),
          elegida: "vivienda"
        )
        |> modo_marcas()

      {:error, _} ->
        put_flash(socket, :error, "No se pudo leer la ficha de ese municipio.")
    end
  end

  def vivienda_de_url(socket, %{"viv" => clave} = params) when is_binary(clave) do
    socket = catalogo_vivienda(socket)

    with %{"indicadores" => indicadores} = catalogo <- socket.assigns.vivienda_catalogo,
         true <- Enum.any?(indicadores, &(&1["clave"] == clave)) do
      anios = Enum.map(catalogo["anios_sniiv"] || [], &to_string(&1["anio"]))
      anio = if params["anio"] in anios, do: params["anio"], else: ""
      seg = if params["seg"] in (catalogo["segmentos"] || []), do: params["seg"], else: ""

      socket =
        socket
        |> assign(vivienda_opciones: Escala.de_url(params["vesc"]))
        |> poner_vivienda(%{"indicador" => clave, "anio" => anio, "segmento" => seg})

      if socket.assigns.vivienda_activa? and is_binary(params["ficha"]) and
           String.match?(params["ficha"], ~r/\A(\d{2})?\d{3}\z/),
         do: abrir_ficha_vivienda(socket, params["ficha"]),
         else: socket
    else
      _ -> socket
    end
  end

  def vivienda_de_url(socket, _params), do: socket

  def fuente_vivienda(%{"indicador" => %{"clave" => "eic_" <> _}}),
    do: {"eic2025", "eic2025", "2025"}

  def fuente_vivienda(%{"indicador" => %{"clave" => "sniiv_" <> _}} = meta) do
    meses =
      if meta["meses"] && meta["meses"] < 12, do: " (#{meta["meses"]} de 12 meses)", else: ""

    seg = if meta["segmento"], do: ", segmento #{meta["segmento"]}", else: ""
    {"sniiv", "sniiv", "#{meta["anio"]}#{meses}#{seg}"}
  end

  def fuente_vivienda(%{"indicador" => %{"clave" => "shf_" <> _}}), do: {"shf", "shf", nil}
  def fuente_vivienda(_meta), do: {"iieg", "precio", "julio de 2024"}
end
