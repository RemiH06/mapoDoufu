defmodule MapoWeb.MapaLive.Propios do
  @moduledoc """
  El acetato "Tus datos" de /mapa (docs/producto/datos-propios.md): hasta
  tres capas del equipo a la vez, cada una con su tinta, su columna, su
  escala, su rango de fechas y la ficha de un renglón. Las capas son del
  equipo: nunca van en el enlace de la cita. Los eventos le llegan de
  `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Escalas
  import MapoWeb.MapaLive.Mesa

  alias Mapo.Capas
  alias Mapo.MapoCore
  alias MapoWeb.Escala
  alias MapoWeb.Leyenda

  # Una tinta por capa abierta, que ningún otro acetato de /mapa ocupa: son
  # prestadas y no dicen nada de los datos.
  @tonos ~w(consumo seguridad laboral)

  # Un ráster propio llega pintado en quintiles desde el servidor (la imagen
  # trae la transparencia de cada uno): su leyenda es fija.
  attr :escala, :map, default: nil

  defp escala_raster(assigns) do
    ~H"""
    <div :if={@escala} class="escala" aria-label="Clases por quintil">
      <ol>
        <li :for={o <- [0.12, 0.26, 0.42, 0.6, 0.8]} style={"opacity: #{o}"}></li>

        <li class="nula" title="Sin dato"></li>
      </ol>

      <div class="marcas num">
        <span :for={v <- Enum.take(@escala.limites, 5)}>{cifra(v)}</span>
        <span :if={@escala.nulos}>sin dato: {@escala.nulos}</span>
      </div>
    </div>
    """
  end

  attr :capas, :list, required: true
  attr :abiertas, :list, required: true

  def cinta_propios(assigns) do
    abiertas = Enum.map(assigns.abiertas, & &1.capa.id)

    assigns =
      assign(assigns,
        cerradas: Enum.reject(assigns.capas, &(&1.id in abiertas)),
        tope: length(@tonos)
      )

    ~H"""
    <p :if={@capas == []} class="cinta-texto">
      Sube un archivo desde la página de <.link navigate={~p"/teams"} class="enlace">tu equipo</.link>.
    </p>

    <ul :if={@abiertas != []} class="capas-abiertas">
      <li :for={a <- @abiertas} style={"--tinta-escala: var(--f-#{a.tono})"}>
        <div class="capa-abierta">
          <span class="muestra" aria-hidden="true"></span> <b>{a.capa.nombre}</b>
          <button
            type="button"
            phx-click="quitar_capa"
            phx-value-id={a.capa.id}
            aria-label={"Quitar #{a.capa.nombre}"}
          >
            Quitar
          </button>
        </div>

        <.form
          :if={a.capa.tipo not in ~w(puntos raster) and a.capa.numericas != []}
          for={%{}}
          as={:pintar}
          id={"pintar_#{a.capa.id}"}
          phx-change="pintar_capa"
        >
          <input type="hidden" name="capa" value={a.capa.id} />
          <select
            name="columna"
            class="cinta-control"
            aria-label={"Pintar #{a.capa.nombre} por"}
            disabled={a.capa.repetidas > 0}
          >
            <option value="">Sin pintar por columna</option>
            {Phoenix.HTML.Form.options_for_select(a.capa.numericas, a.columna)}
          </select>
        </.form>

        <.form
          :if={a.capa.tipo in ~w(puntos vector) and a.capa.fechas != []}
          for={%{}}
          as={:fechas}
          id={"fechas_#{a.capa.id}"}
          phx-change="fechar_capa"
          class="capa-fechas"
        >
          <input type="hidden" name="capa" value={a.capa.id} />
          <select
            :if={length(a.capa.fechas) > 1}
            name="columna"
            class="cinta-control"
            aria-label={"Columna de fecha de #{a.capa.nombre}"}
          >
            {Phoenix.HTML.Form.options_for_select(a.capa.fechas, a.fecha && elem(a.fecha, 0))}
          </select>

          <input
            :if={length(a.capa.fechas) == 1}
            type="hidden"
            name="columna"
            value={hd(a.capa.fechas)}
          />
          <label>
            Desde
            <input
              type="date"
              name="desde"
              class="cinta-control"
              value={a.fecha && elem(a.fecha, 1)}
            />
          </label>

          <label>
            hasta
            <input
              type="date"
              name="hasta"
              class="cinta-control"
              value={a.fecha && elem(a.fecha, 2)}
            />
          </label>
        </.form>
        <.escala_raster :if={a.capa.tipo == "raster"} escala={a.escala} />
        <Leyenda.clases :if={a.capa.tipo != "raster"} escala={a.escala} />
        <.form_escala
          :if={a.capa.tipo != "raster" and a.escala}
          id={"propia_escala_#{a.capa.id}"}
          evento={"escala_propia:#{a.capa.id}"}
          tinta={a.tono}
          opciones={a.opciones}
          tres?={false}
        />
        <p class="cinta-texto">
          <span :if={a.fecha}>{cifra(a.visibles)} en el rango, de</span> {resumen_capa(a.capa)}
          <span :if={a.capa.repetidas > 0}>
            Hay zonas con más de un renglón: para pintar por columna se necesita uno por zona.
          </span>
        </p>
      </li>
    </ul>

    <.form
      :if={@cerradas != [] and length(@abiertas) < @tope}
      for={%{}}
      as={:propios}
      id="capa_propia_form"
      phx-change="agregar_capa"
      class="cinta-campos"
    >
      <label>
        <span class="etiqueta">Agregar capa</span>
        <select name="capa" class="cinta-control">
          <option value="">Elige una</option>
          {Phoenix.HTML.Form.options_for_select(opciones_capas(@cerradas), nil)}
        </select>
      </label>
    </.form>
    """
  end

  def evento("escala_propia:" <> id, %{"escala" => params}, socket) do
    case abierta(socket, id) do
      %{valores: [_ | _] = valores} = a ->
        opciones = Escala.opciones(params)
        escala = Escala.construir(valores, opciones)
        nueva = %{a | opciones: opciones, escala: escala}

        {:noreply,
         socket
         |> update(:abiertas, fn abiertas ->
           Enum.map(abiertas, &if(&1 == a, do: nueva, else: &1))
         end)
         |> push_event("escala_propia", %{id: a.capa.id, escala: Escala.para_plano(escala)})}

      _ ->
        {:noreply, socket}
    end
  end

  def evento("agregar_capa", %{"capa" => id}, socket) do
    {:noreply, abrir_capa(socket, id)}
  end

  def evento("quitar_capa", %{"id" => id}, socket) do
    {:noreply, cerrar_capa(socket, id)}
  end

  # Repintar trae los datos otra vez: pasan por el scope, como en `abrir_capa`.
  def evento("pintar_capa", %{"capa" => id, "columna" => columna}, socket) do
    a = abierta(socket, id)

    case a && Capas.get_capa(socket.assigns.current_scope, a.capa.id) do
      nil -> {:noreply, socket}
      capa -> {:noreply, mostrar_capa(socket, capa, columna, a.tono, a.fecha)}
    end
  end

  # Solo los renglones de un rango de fechas. Una fecha que no se entiende o un
  # rango al revés se ignora: el mapo sigue mostrando lo de antes.
  def evento("fechar_capa", %{"capa" => id} = params, socket) do
    a = abierta(socket, id)

    with %{} <- a,
         capa when not is_nil(capa) <- Capas.get_capa(socket.assigns.current_scope, a.capa.id),
         {:ok, fecha} <- rango_fechas(capa, params) do
      {:noreply, mostrar_capa(socket, capa, a.columna, a.tono, fecha)}
    else
      _ -> {:noreply, socket}
    end
  end

  # La ficha se pide al abrirla: mandar los datos de 50 mil renglones al
  # navegador pesaría megas que casi nadie va a abrir.
  # En un ráster, la ficha es el valor del píxel donde se hizo clic.
  def evento("ver_fila", %{"capa" => capa_id, "lat" => lat, "lon" => lon}, socket)
      when is_number(lat) and is_number(lon) do
    a = abierta(socket, capa_id)
    respuesta = a && Capas.valor_raster(socket.assigns.current_scope, a.capa.id, lon, lat)
    {:reply, ficha_raster(respuesta), socket}
  end

  def evento("ver_fila", %{"capa" => capa_id} = params, socket) do
    llave =
      case params do
        %{"id" => id} when is_integer(id) -> {:id, id}
        %{"clave" => clave} when is_binary(clave) -> {:clave, clave}
        _ -> nil
      end

    a = abierta(socket, capa_id)
    ficha = a && llave && Capas.ficha(socket.assigns.current_scope, a.capa.id, llave)

    case ficha do
      {datos, cuantas} ->
        procedencia = Capas.columnas_procedencia()
        par = fn c -> [c, texto_celda(datos[c])] end

        campos =
          for c <- a.capa.columnas, c not in procedencia, not is_nil(datos[c]), do: par.(c)

        origen = for c <- procedencia, c in a.capa.columnas, not is_nil(datos[c]), do: par.(c)
        {:reply, %{campos: campos, procedencia: origen, otras: cuantas - 1}, socket}

      _ ->
        {:reply, %{campos: [], procedencia: [], otras: 0}, socket}
    end
  end

  # Viene de "Ver en el mapa" en la página de datos del equipo.
  def abrir_capa_de_la_url(socket, id) when id in [nil, ""], do: socket

  def abrir_capa_de_la_url(socket, id) do
    # El render inicial no llega al hook: se evita traer la capa dos veces.
    if connected?(socket) and is_nil(abierta(socket, id)) do
      socket |> abrir_capa(id) |> assign(elegida: "propios")
    else
      socket
    end
  end

  def abierta(socket, id) do
    Enum.find(socket.assigns.abiertas, &(to_string(&1.capa.id) == to_string(id)))
  end

  defp abrir_capa(socket, id) when id in [nil, ""], do: socket

  # La capa se trae otra vez por el scope: la lista es del mount, y pudieron
  # sacar a la persona del equipo o el id pudo venir de la URL.
  defp abrir_capa(socket, id) do
    usados = Enum.map(socket.assigns.abiertas, & &1.tono)
    tono = Enum.find(@tonos, &(&1 not in usados))

    case entero(id) && Capas.get_capa(socket.assigns.current_scope, entero(id)) do
      nil -> put_flash(socket, :error, "Esa capa no es de tus equipos.")
      _ when is_nil(tono) -> put_flash(socket, :error, "Caben #{length(@tonos)} capas a la vez.")
      capa -> mostrar_capa(socket, capa, nil, tono)
    end
  end

  defp rango_fechas(capa, params) do
    dia = fn
      v when v in [nil, ""] -> {:ok, nil}
      v -> with {:ok, d} <- Date.from_iso8601(v), do: {:ok, Date.to_iso8601(d)}
    end

    with true <- params["columna"] in capa.fechas,
         {:ok, desde} <- dia.(params["desde"]),
         {:ok, hasta} <- dia.(params["hasta"]),
         true <- is_nil(desde) or is_nil(hasta) or desde <= hasta do
      {:ok, if(desde || hasta, do: {params["columna"], desde, hasta})}
    else
      _ -> :error
    end
  end

  defp mostrar_capa(socket, capa, columna, tono, fecha \\ nil) do
    columna = if Capas.pintable?(capa, columna), do: columna

    # La escala que eligió la persona se queda al cambiar de columna o de fechas.
    opciones = (abierta(socket, capa.id) || %{})[:opciones] || Escala.por_omision()

    case datos_de_capa(capa, columna, fecha, opciones) do
      {:ok, datos, escala} ->
        visibles = if fecha, do: length(datos[:puntos] || datos[:geojson]["features"])

        nueva = %{
          capa: capa,
          columna: columna,
          escala: escala,
          opciones: opciones,
          valores: valores_capa(datos),
          tono: tono,
          fecha: fecha,
          visibles: visibles
        }

        abiertas =
          if abierta(socket, capa.id) do
            Enum.map(socket.assigns.abiertas, &if(&1.capa.id == capa.id, do: nueva, else: &1))
          else
            socket.assigns.abiertas ++ [nueva]
          end

        socket
        |> assign(abiertas: abiertas)
        |> push_event("capa_propios", Map.merge(datos, %{id: capa.id, tono: tono}))
        |> actualizar_mesa()

      {:error, _} ->
        put_flash(socket, :error, "mapo_core no está disponible ahorita mismo.")
    end
  end

  defp cerrar_capa(socket, id) do
    case abierta(socket, id) do
      nil ->
        socket

      a ->
        socket
        |> update(:abiertas, &List.delete(&1, a))
        |> push_event("capa_propios_fuera", %{id: a.capa.id})
        |> actualizar_mesa()
    end
  end

  defp entero(id) do
    case Integer.parse(to_string(id)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp valores_capa(%{geojson: %{"features" => fs}}),
    do: Enum.map(fs, & &1["properties"]["valor_choropleth"])

  defp valores_capa(_datos), do: nil

  defp datos_de_capa(%{tipo: "puntos"} = capa, _columna, fecha, _o),
    do: {:ok, %{puntos: Capas.puntos(capa, fecha)}, nil}

  defp datos_de_capa(%{tipo: "raster"} = capa, _columna, _fecha, _o) do
    lugar = Capas.lugar_raster(capa)
    url = ~p"/capas/#{capa.id}/raster.png"
    {:ok, %{raster: Map.put(lugar, :url, url)}, %{limites: lugar.limites, nulos: nil}}
  end

  defp datos_de_capa(%{tipo: "vector"} = capa, columna, fecha, o) do
    geojson = Capas.geojson(capa, columna, fecha)
    con_escala(geojson, columna, o)
  end

  defp datos_de_capa(capa, columna, _fecha, o) do
    with {:ok, geojson} <- MapoCore.geo_por_clave(capa.tipo, Capas.claves(capa)) do
      geojson = if columna, do: con_valores(geojson, Capas.valores(capa, columna)), else: geojson
      con_escala(geojson, columna, o)
    end
  end

  defp con_escala(geojson, columna, o) do
    escala = columna && Escala.de_geojson(geojson, o)
    {:ok, %{geojson: geojson, escala: Escala.para_plano(escala)}, escala}
  end

  defp resumen_capa(%{tipo: "raster"} = capa), do: "De #{capa.archivo}."
  defp resumen_capa(capa), do: "#{cifra(capa.num_filas)} renglones de #{capa.archivo}."

  defp con_valores(geojson, valores) do
    update_in(geojson["features"], fn features ->
      Enum.map(features, fn f ->
        put_in(f, ["properties", "valor_choropleth"], valores[f["properties"]["cvegeo"]])
      end)
    end)
  end

  defp opciones_capas(capas) do
    capas
    |> Enum.group_by(& &1.team.name)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {equipo, lista} -> {equipo, Enum.map(lista, &{&1.nombre, &1.id})} end)
  end

  defp ficha_raster(%{valor: valor, banda: banda, metros_pixel: metros}) do
    campos = [
      [banda || "valor", if(valor == nil, do: "sin dato", else: texto_celda(valor))],
      ["píxel", "unos #{texto_celda(round(metros))} m de lado"]
    ]

    %{campos: campos, procedencia: [], otras: 0}
  end

  defp ficha_raster(:sin_valores) do
    aviso = "se subió antes de que Mapo guardara los valores: súbela otra vez para consultarlos"
    %{campos: [["valor", aviso]], procedencia: [], otras: 0}
  end

  defp ficha_raster(_), do: %{campos: [], procedencia: [], otras: 0}

  # Sin redondear: la ficha muestra el dato de la persona, no una cifra de lectura.
  defp texto_celda(v) when is_integer(v), do: cifra(v)
  defp texto_celda(v), do: to_string(v)
end
