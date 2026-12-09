defmodule MapoWeb.InventarioLive.Index do
  @moduledoc """
  `/datos`: qué datos hay en cada estado y municipio (docs/producto/datos.md). El
  plano se pinta por una fuente elegida, nunca por cuántas fuentes hay; la ficha
  del lugar es una lista por tema que dice también lo que falta. Debajo del
  municipio no hay otro plano: la ficha dice qué parte de sus AGEB o manzanas
  cubre cada fuente. Lo calcula `mapo_core/inventario.py` después de cada carga.
  """

  use MapoWeb, :live_view

  alias Mapo.MapoCore
  import MapoWeb.Iconos, only: [icono: 1]

  alias MapoWeb.Catalogo
  alias MapoWeb.InventarioLive.Ficha

  @fuente_inicial "censo_ageb"
  @vistas [{"lugar", "El lugar"}, {"fuentes", "Tabla de fuentes"}, {"capas", "Tabla de capas"}]
  @vistas_validas Enum.map(@vistas, &elem(&1, 0))

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="datos" full_width?={true}>
      <:membrete><span class="mano">Qué datos hay</span></:membrete>

      <div
        id="inventario-map"
        phx-hook="InventarioMapa"
        phx-update="ignore"
        class="plano-gl flex-1 min-h-0 w-full"
        role="region"
        aria-label="Plano de dónde hay la fuente elegida"
      >
      </div>

      <section
        id="hoja"
        class={["hoja pegado riesgos inventario", @ver != "lugar" && "ancha", @plegada && "plegada"]}
        data-piel="urbanismo"
        aria-labelledby="t-hoja"
      >
        <div class="hoja-cab">
          <h1 id="t-hoja">Datos de {nombre(@ficha)}</h1>
          <button
            type="button"
            class="chico plegar"
            phx-click="plegar"
            aria-expanded={to_string(!@plegada)}
          >
            {if @plegada, do: "Ver la hoja", else: "Plegar"}
          </button>
        </div>

        <div class="riesgos-cuerpo">
          <nav id="migas" class="inv-migas" aria-label="Dónde estás">
            <.link :if={@cve_ent} patch={ruta(@aqui, lugar: nil)}>México</.link>
            <span :if={!@cve_ent}>México</span>
            <%= if @ficha && @cve_ent do %>
              ›
              <.link :if={@cve_mun} patch={ruta(@aqui, lugar: @cve_ent)}>{@ficha["lugar"]["estado"]}</.link>
              <span :if={!@cve_mun}>{@ficha["lugar"]["nombre"]}</span>
            <% end %>
            <span :if={@ficha && @cve_mun}>› {@ficha["lugar"]["nombre"]}</span>
          </nav>

          <nav class="inv-vistas" aria-label="Cómo ver el catálogo">
            <.link
              :for={{v, texto} <- @vistas}
              patch={ruta(@aqui, ver: v)}
              aria-current={if @ver == v, do: "page"}
            >
              {texto}
            </.link>
          </nav>

          <div
            :if={@catalogo}
            class="inv-pintando"
            style={"--tinta: var(--f-#{Catalogo.tema(@catalogo.por_clave[@fuente]["tema"]).enfoque})"}
          >
            <span class="inv-chip" aria-hidden="true">
              <.icono nombre={Catalogo.tema(@catalogo.por_clave[@fuente]["tema"]).icono} />
            </span>
            <.form for={%{}} id="pintar_form" phx-change="pintar">
              <.input
                type="select"
                name="fuente"
                id="fuente"
                label="El plano pinta"
                value={@fuente}
                options={opciones(@catalogo)}
              />
            </.form>
          </div>
          <p class="pista">
            Una fuente a la vez. Toca un estado y luego un municipio para ver qué hay ahí.
          </p>

          <div :if={@catalogo} class="inv-temas" role="group" aria-label="Filtrar por tema">
            <.link
              patch={ruta(@aqui, tema: nil)}
              class="inv-tema-boton"
              aria-current={if !@tema, do: "true"}
            >
              Todos
            </.link>
            <.link
              :for={t <- @catalogo.temas}
              patch={ruta(@aqui, tema: t)}
              class="inv-tema-boton"
              style={"--tinta: var(--f-#{Catalogo.tema(t).enfoque})"}
              aria-current={if @tema == t, do: "true"}
            >
              <.icono nombre={Catalogo.tema(t).icono} /> {t}
            </.link>
          </div>

          <p :if={@error} class="aviso" role="alert">{@error}</p>
          <p :if={!@ficha && !@error} class="secundario" role="status">Consultando...</p>

          <%= if @ficha && @catalogo do %>
            <Ficha.lista
              :if={@ver == "lugar"}
              ficha={@ficha}
              catalogo={@catalogo}
              capas={@capas}
              fuente={@fuente}
              tema={@tema}
              nivel={nivel(@cve_ent, @cve_mun)}
              cve_ent={@cve_ent}
              cve_mun={@cve_mun}
            />
            <Ficha.tabla_fuentes
              :if={@ver == "fuentes"}
              ficha={@ficha}
              catalogo={@catalogo}
              capas={@capas}
              fuente={@fuente}
              tema={@tema}
              nivel={nivel(@cve_ent, @cve_mun)}
              zona={zona(@cve_ent, @cve_mun)}
            />
            <Ficha.tabla_capas
              :if={@ver == "capas"}
              ficha={@ficha}
              catalogo={@catalogo}
              capas={@capas}
              fuente={@fuente}
              tema={@tema}
              zona={zona(@cve_ent, @cve_mun)}
            />
          <% end %>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        page_title: "Qué datos hay",
        catalogo: nil,
        fuente: @fuente_inicial,
        cve_ent: nil,
        cve_mun: nil,
        ficha: nil,
        dibujado: :ninguno,
        error: nil,
        plegada: false,
        ver: "lugar",
        tema: nil,
        vistas: @vistas,
        capas: Catalogo.capas(),
        aqui: %{fuente: @fuente_inicial, cve_ent: nil, cve_mun: nil, ver: "lugar", tema: nil}
      )

    if connected?(socket) do
      case MapoCore.inventario_catalogo() do
        {:ok, catalogo} ->
          {:ok, assign(socket, catalogo: indexar(catalogo))}

        _ ->
          {:ok,
           assign(socket, error: "No se pudo leer el catálogo de fuentes. Intenta en un rato.")}
      end
    else
      {:ok, socket}
    end
  end

  @impl true
  def handle_params(params, _uri, %{assigns: a} = socket) do
    {cve_ent, cve_mun} = lugar(params["lugar"])
    fuente = if valida?(a.catalogo, params["fuente"]), do: params["fuente"], else: @fuente_inicial
    ver = if params["ver"] in @vistas_validas, do: params["ver"], else: "lugar"
    tema = if a.catalogo && params["tema"] in a.catalogo.temas, do: params["tema"]

    aqui = %{fuente: fuente, cve_ent: cve_ent, cve_mun: cve_mun, ver: ver, tema: tema}
    socket = assign(socket, Map.put(aqui, :aqui, aqui))

    socket =
      if connected?(socket) and a.catalogo do
        socket
        |> pedir_ficha(a.cve_ent != cve_ent or a.cve_mun != cve_mun or is_nil(a.ficha))
        |> pedir_plano()
      else
        socket
      end

    {:noreply, socket}
  end

  # `lugar` vacío es el país; dos cifras, un estado; cinco, un municipio.
  defp lugar(clave) when is_binary(clave) do
    case Regex.run(~r/^(\d{2})(\d{3})?$/, clave) do
      [_, ent] -> {ent, nil}
      [_, ent, mun] -> {ent, mun}
      nil -> {nil, nil}
    end
  end

  defp lugar(_), do: {nil, nil}

  defp valida?(nil, _), do: false
  defp valida?(catalogo, fuente), do: Map.has_key?(catalogo.por_clave, fuente)

  defp pedir_ficha(socket, false), do: socket

  defp pedir_ficha(%{assigns: a} = socket, true) do
    {ent, mun} = {a.cve_ent, a.cve_mun}

    socket
    |> assign(ficha: nil, error: nil)
    |> start_async(:ficha, fn -> MapoCore.inventario_lugar(ent, mun) end)
  end

  # Los polígonos se piden solo al cambiar de estado (o de país a estado);
  # cambiar de fuente o de municipio dentro del mismo estado solo repinta.
  defp pedir_plano(%{assigns: a} = socket) do
    {fuente, ent, dibujado} = {a.fuente, a.cve_ent, a.dibujado}

    start_async(socket, :plano, fn ->
      dibujo = if dibujado == ent, do: {:ok, nil}, else: MapoCore.dibujo(ent)
      {ent, dibujo, MapoCore.inventario_cobertura(fuente, ent)}
    end)
  end

  @impl true
  def handle_async(:ficha, {:ok, {:ok, ficha}}, socket),
    do: {:noreply, assign(socket, ficha: ficha)}

  def handle_async(:ficha, {:ok, {:error, {:status, 404, _}}}, socket),
    do: {:noreply, push_patch(socket, to: ruta(socket.assigns, lugar: nil))}

  def handle_async(:ficha, _fallo, socket),
    do:
      {:noreply,
       assign(socket, error: "No se pudo leer qué hay en este lugar. Intenta en un rato.")}

  def handle_async(:plano, {:ok, {ent, {:ok, dibujo}, {:ok, cobertura}}}, %{assigns: a} = socket) do
    f = a.catalogo.por_clave[cobertura["fuente"]]

    socket =
      socket
      |> assign(dibujado: if(dibujo, do: ent, else: a.dibujado))
      |> push_event("plano", %{
        dibujo: dibujo,
        cve_ent: ent,
        seleccion: seleccion(a.cve_ent, a.cve_mun),
        fuente: f["nombre"],
        nivel: f["nivel"],
        unidad: f["unidad"],
        por_estado: cobertura["por_estado"],
        lugares: cobertura["lugares"],
        pais: cobertura["pais"]
      })

    {:noreply, socket}
  end

  def handle_async(:plano, _fallo, socket),
    do: {:noreply, assign(socket, error: "No se pudo pintar el plano. Intenta en un rato.")}

  @impl true
  def handle_event("pintar", %{"fuente" => fuente}, socket),
    do: {:noreply, push_patch(socket, to: ruta(socket.assigns, fuente: fuente))}

  def handle_event("elegir", %{"clave" => clave}, socket) when is_binary(clave),
    do: {:noreply, push_patch(socket, to: ruta(socket.assigns, lugar: clave))}

  def handle_event("plegar", _params, socket),
    do: {:noreply, assign(socket, plegada: !socket.assigns.plegada)}

  defp seleccion(nil, _), do: nil
  defp seleccion(ent, nil), do: ent
  defp seleccion(ent, mun), do: ent <> mun

  # La URL de /datos con lo que se ve ahora, cambiando `cambios`. La vista "El
  # lugar" y "todos los temas" son las de omisión y no se escriben.
  defp ruta(a, cambios) do
    actual = [
      fuente: a.fuente,
      lugar: seleccion(a.cve_ent, a.cve_mun),
      ver: a.ver,
      tema: a.tema
    ]

    params =
      actual
      |> Keyword.merge(cambios)
      |> Enum.reject(fn {k, v} -> is_nil(v) or (k == :ver and v == "lugar") end)

    ~p"/datos?#{params}"
  end

  defp zona(nil, _), do: nil
  defp zona(ent, nil), do: "ent:#{ent}"
  defp zona(ent, mun), do: "mun:#{ent}#{mun}"

  defp nivel(nil, _), do: :pais
  defp nivel(_, nil), do: :estado
  defp nivel(_, _), do: :municipio

  defp nombre(nil), do: "México"
  defp nombre(ficha), do: ficha["lugar"]["nombre"]

  defp indexar(%{"temas" => temas, "fuentes" => fuentes}),
    do: %{temas: temas, fuentes: fuentes, por_clave: Map.new(fuentes, &{&1["clave"], &1})}

  defp opciones(catalogo) do
    for tema <- catalogo.temas do
      {tema, for(f <- catalogo.fuentes, f["tema"] == tema, do: {f["nombre"], f["clave"]})}
    end
  end
end
