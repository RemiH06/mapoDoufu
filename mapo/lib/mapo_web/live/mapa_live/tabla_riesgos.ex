defmodule MapoWeb.MapaLive.TablaRiesgos do
  @moduledoc """
  "Ver como tabla" del acetato Riesgos de /mapa: lo que era la vista /riesgos,
  ahora su primera plantilla (docs/producto/vista-riesgos.md). La lista con un
  renglón por peligro, la matriz por zona con las zonas fijas, los mapas chicos y
  cómo citar cada bloque, con cuánta gente vive dentro y cerca. La zona es la de
  /mapa; la cercanía y el alrededor, los del acetato.

  Elegir un peligro lo deja solo en el plano y elegirlo otra vez regresa los demás.
  El estado es `riesgos_tabla` de /mapa, va en el enlace y llega por `MapaLive.Tablas`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.Cifras
  import MapoWeb.RiesgosLive.Resultado
  import MapoWeb.MapaLive.Url, only: [sincronizar_url: 1, params_url: 1, ruta_mapa: 1]

  alias Mapo.Limite
  alias Mapo.MapoCore
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.Riesgos
  alias MapoWeb.RiesgosLive.Campos
  alias MapoWeb.ZonaSelector

  @vistas ~w(lista matriz mapas)
  # Zonas que se dejan fijas en la matriz para comparar con la siguiente.
  @max_fijas 4
  # Entre las claves de las fijas en la URL: las de un dibujo ya usan `;` y `,`.
  @sep_fijas "~"
  # Un municipio grande cruza millones de focos y miles de polígonos.
  @max_consultas 60
  @ventana 3600

  @vacia %{
    vista: nil,
    peligro: nil,
    antes: nil,
    resultado: nil,
    consultada: nil,
    pedida: nil,
    consultando: false,
    error: nil,
    fijas: [],
    fijas_url: [],
    fijas_pendientes: [],
    ligada: %MapoWeb.TablaLigada{},
    citando: nil,
    citas: [],
    cita_enlace: nil
  }

  def vistas, do: @vistas
  defp max_fijas, do: @max_fijas

  attr :tabla, :map, default: nil
  attr :zona, :map, default: nil

  def tabla(assigns) do
    ~H"""
    <div class="cinta-botones tabla-riesgos-boton">
      <button
        type="button"
        id="ver-tabla-riesgos"
        class="boton"
        phx-click="tabla_riesgos"
        aria-expanded={to_string(@tabla != nil)}
        aria-controls="tabla-riesgos"
      >
        {if @tabla, do: "Cerrar la tabla", else: "Ver como tabla"}
      </button>
      <span :if={is_nil(@tabla)} class="cinta-texto">
        Cuánta gente vive dentro y cerca de cada peligro, zona por zona.
      </span>
    </div>

    <section
      :if={@tabla}
      id="tabla-riesgos"
      class="tabla-riesgos riesgos cotejo-peligros"
      aria-label="Riesgos como tabla"
    >
      <p :if={is_nil(@zona)} class="cinta-texto">Elige una zona arriba para verla como tabla.</p>
      <p :if={@tabla.consultando} class="secundario" role="status">Consultando la zona...</p>
      <p :if={@tabla.error} class="aviso" role="alert">{@tabla.error}</p>

      <div :if={@tabla.resultado} class="cotejo-barra">
        <h3>Riesgos de {lugar(@tabla.resultado)}</h3>
        <span class="tipo">{cifra(@tabla.resultado["zona"]["km2"], 1)} km²</span>
        <Cotejo.vistas vista={vista(@tabla)} />
      </div>
      <p :if={@tabla.resultado} class="secundario">
        Cada peligro por separado, sin índice. Cercanía no dice causa.
      </p>

      <Municipios.barra :if={@tabla.resultado} tabla={@tabla} resultado={@tabla.resultado} />
      <.resultado
        :if={@tabla.resultado}
        resultado={@tabla.resultado}
        vista={vista(@tabla)}
        peligro={@tabla.peligro}
        fijas={@tabla.fijas}
        max_fijas={max_fijas()}
        fijas_pendientes={@tabla.fijas_pendientes}
        ligada={@tabla.ligada}
        citando={@tabla.citando}
        citas={@tabla.citas}
        cita_enlace={@tabla.cita_enlace}
      />
    </section>
    """
  end

  # Varios municipios se comparan; uno solo se lee en lista.
  defp vista(%{vista: v}) when v in @vistas, do: v
  defp vista(%{resultado: r}) when is_map(r), do: if(varios?(r), do: "matriz", else: "lista")
  defp vista(_tabla), do: "lista"

  ## Eventos

  def evento("tabla_riesgos", _params, socket) do
    if socket.assigns.riesgos_tabla,
      do:
        {:noreply,
         socket |> assign(riesgos_tabla: nil) |> Municipios.pintar() |> sincronizar_url()},
      else:
        {:noreply,
         socket
         |> assign(riesgos_tabla: @vacia, servicios_tabla: nil, servicios_minutos: nil)
         |> Municipios.pintar()
         |> consultar()
         |> sincronizar_url()}
  end

  def evento(_evento, _params, %{assigns: %{riesgos_tabla: nil}} = socket),
    do: {:noreply, socket}

  def evento("vista", %{"vista" => vista}, socket) when vista in @vistas do
    if socket.assigns.riesgos_tabla.resultado,
      do: {:noreply, socket |> cambiar(vista: vista) |> Municipios.pintar() |> sincronizar_url()},
      else: {:noreply, socket}
  end

  # Elegir un peligro lo deja solo en el plano; elegirlo otra vez regresa los que había.
  def evento("ver", %{"clave" => clave}, socket) when is_binary(clave) do
    t = socket.assigns.riesgos_tabla

    if t.resultado && (clave == "poblacion" or bloque(t.resultado, clave)) do
      peligro = if t.peligro != clave, do: clave

      {:noreply,
       socket
       |> cambiar(peligro: peligro, citando: nil)
       |> solo_en_plano(peligro)
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("fijar", _params, socket) do
    t = socket.assigns.riesgos_tabla
    r = t.resultado

    if r && not fija?(t.fijas, r) && length(t.fijas) < @max_fijas do
      {:noreply, socket |> cambiar(fijas: t.fijas ++ [fila_fija(r)]) |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("soltar", %{"clave" => clave}, socket) do
    fijas = Enum.reject(socket.assigns.riesgos_tabla.fijas, &(&1.fija == clave))
    {:noreply, socket |> cambiar(fijas: fijas) |> sincronizar_url()}
  end

  def evento("citar", %{"clave" => clave}, socket) when is_binary(clave) do
    t = socket.assigns.riesgos_tabla
    r = t.resultado

    cond do
      t.citando == clave ->
        {:noreply, cambiar(socket, citando: nil)}

      is_nil(r) or is_nil(Cotejo.fuente_peligro(clave)) or
          (clave != "poblacion" and is_nil(bloque(r, clave))) ->
        {:noreply, socket}

      true ->
        enlace = Cita.enlace(ruta_mapa(params_url(socket.assigns)))

        {:noreply,
         cambiar(socket, citando: clave, citas: citas(r, clave, enlace), cita_enlace: enlace)}
    end
  end

  def evento(_evento, _params, socket), do: {:noreply, socket}

  defp cambiar(socket, cambios),
    do: assign(socket, riesgos_tabla: Map.merge(socket.assigns.riesgos_tabla, Map.new(cambios)))

  # El acetato se pone con el peligro elegido (si tiene capa) y se guarda lo que
  # había, para regresarlo al soltarlo. Sin peligro dibujable, vuelve lo de antes.
  defp solo_en_plano(socket, peligro) do
    a = socket.assigns
    form = a.riesgos_form.params
    antes = a.riesgos_tabla.antes

    cond do
      Cotejo.dibujable?(peligro) ->
        guardado = antes || if(a.riesgos_meta, do: form["peligros"], else: [])

        socket
        |> cambiar(antes: guardado)
        |> Riesgos.poner_riesgos(Map.put(form, "peligros", [peligro]))

      antes == [] ->
        socket
        |> cambiar(antes: nil)
        |> assign(riesgos_meta: nil)
        |> push_event("capa_riesgos", %{activa: false})

      is_list(antes) ->
        socket |> cambiar(antes: nil) |> Riesgos.poner_riesgos(Map.put(form, "peligros", antes))

      true ->
        socket
    end
  end

  ## Consultar

  @doc """
  Consulta la zona de /mapa con la cercanía y el alrededor del acetato, si la
  tabla está abierta y algo cambió. Lo llaman abrir la tabla, "Poner" del
  acetato, otra zona y el enlace.
  """
  def consultar(%{assigns: %{riesgos_tabla: nil}} = socket), do: socket

  def consultar(socket) do
    a = socket.assigns
    form = a.riesgos_form.params

    with %{"clave" => clave} <- a.zona,
         {:ok, cerca} <- Campos.cerca(form["cerca_m"] || "1000"),
         {:ok, alrededor} <- Campos.alrededor(form["alrededor_km"] || "50") do
      pedida = [zona: clave, cerca: cerca, alrededor: alrededor]
      t = a.riesgos_tabla

      cond do
        pedida in [t.consultada, t.pedida] and (t.resultado || t.consultando) ->
          socket

        limite(a) == :ok ->
          socket
          |> cambiar(consultando: true, error: nil, pedida: pedida)
          |> start_async({:tabla_riesgos, :zona}, fn ->
            MapoCore.riesgos_zona(clave, cerca, alrededor)
          end)

        true ->
          cambiar(socket,
            error: "Llevas #{@max_consultas} consultas de riesgos en una hora. Espera un poco."
          )
      end
    else
      nil ->
        socket
        |> cambiar(resultado: nil, consultada: nil, error: nil)
        |> Municipios.pintar()

      {:error, mensaje} ->
        cambiar(socket, error: mensaje)
    end
  end

  # Sin cuenta, la consulta ya se contó por IP al abrir (`MapaLive.Despacho`).
  defp limite(%{cuenta?: false}), do: :ok

  defp limite(a) do
    if Limite.permitir?({:riesgos, a.current_scope.user.id}, @max_consultas, @ventana),
      do: :ok,
      else: :error
  end

  @doc "Lo que mapo_core contestó: la zona o una de las fijas."
  def recibir(socket, :zona, {:ok, {:ok, r}}) do
    t = socket.assigns.riesgos_tabla
    r = Map.put(r, "nombre_zona", socket.assigns.zona && socket.assigns.zona["nombre"])
    # Con un peligro que ya no está en el resultado (o inventado en la URL), ninguno.
    peligro = if t.peligro == "poblacion" or bloque(r, t.peligro), do: t.peligro
    # Contadas a otra cercanía no se comparan.
    misma = is_nil(t.consultada) or t.consultada[:cerca] == t.pedida[:cerca]

    socket
    |> cambiar(
      consultando: false,
      resultado: r,
      consultada: t.pedida,
      peligro: peligro,
      fijas: if(misma, do: t.fijas, else: []),
      citando: nil
    )
    |> mandar_mapas()
    |> Municipios.recibir()
    |> sincronizar_url()
  end

  def recibir(socket, :zona, {:ok, {:error, {:status, 422, %{"detail" => d}}}}) when is_binary(d),
    do: cambiar(socket, consultando: false, error: "La zona no sirve: #{d}.")

  def recibir(socket, :zona, {:ok, {:error, {:status, 404, _}}}),
    do: cambiar(socket, consultando: false, error: "Esa zona no toca nada cargado en Mapo.")

  def recibir(socket, :zona, _fallo),
    do:
      cambiar(socket,
        consultando: false,
        error: "No se pudo consultar la zona. Inténtalo de nuevo en un momento."
      )

  def recibir(socket, {:fija, clave}, {:ok, {{:ok, zona}, {:ok, r}}}) do
    t = socket.assigns.riesgos_tabla
    fija = fila_fija(Map.put(r, "nombre_zona", zona["nombre"]))
    orden = &Enum.find_index(t.fijas_url, fn c -> c == &1.fija end)

    cambiar(socket,
      fijas: Enum.sort_by(Enum.reject(t.fijas, &(&1.fija == clave)) ++ [fija], orden),
      fijas_pendientes: List.delete(t.fijas_pendientes, clave)
    )
  end

  def recibir(socket, {:fija, clave}, _fallo) do
    socket
    |> cambiar(
      fijas_pendientes: List.delete(socket.assigns.riesgos_tabla.fijas_pendientes, clave)
    )
    |> put_flash(:error, "Una de las zonas fijas del enlace no se pudo consultar.")
  end

  # Los mapas chicos se dibujan con lo mismo que mandaba /riesgos a su plano.
  defp mandar_mapas(%{assigns: %{riesgos_tabla: %{resultado: r}}} = socket) when is_map(r) do
    capas =
      for b <- r["bloques"], b["capa"] && b["capa"]["features"] != [] do
        %{clave: b["clave"], titulo: b["titulo"], datos: b["capa"]}
      end

    push_event(socket, "zona", %{
      zona: r["zona"]["geojson"],
      limites: r["zona"]["limites"],
      capas: capas,
      alrededor_km: r["alrededor_km"],
      gente: gente(r)
    })
  end

  defp mandar_mapas(socket), do: socket

  @doc """
  Suma a las fuentes por acetato de "Descargar" las de la tabla consultada: la
  gente por peligro se baja aunque el acetato no pinte nada.
  """
  def con_fuentes(por_capa, %{resultado: %{"bloques" => bloques}}) do
    de_tabla =
      for(b <- bloques, is_binary(b["fuente"]), do: b["fuente"]) ++
        ["INEGI, Censo de Población y Vivienda 2020"]

    Map.update(por_capa, "riesgos", Enum.uniq(de_tabla), &Enum.uniq(&1 ++ de_tabla))
  end

  def con_fuentes(por_capa, _tabla), do: por_capa

  @doc """
  La gente por peligro para "Descargar" (lo que bajaba /riesgos): un renglón por
  peligro y lugar (la zona y, si son varios, cada municipio), con las cifras de
  su medida tal cual, sin geometría. Sin la medida de un lugar, no hay renglón.
  """
  def gente(r) do
    lugares =
      [{nil, lugar(r), "zona"}] ++
        if varios?(r),
          do: for(m <- r["zona"]["municipios"], do: {m["cvegeo"], m["nombre"], m["cvegeo"]}),
          else: []

    for %{"medida" => %{} = m} = b <- r["bloques"],
        {cvegeo, nombre, de} <- lugares,
        medida = if(de == "zona", do: m["zona"], else: (m["municipios"] || %{})[de]),
        is_map(medida) do
      cifras = for {k, v} <- medida, not is_map(v) and not is_list(v), into: %{}, do: {k, v}

      Map.merge(cifras, %{
        "peligro" => b["titulo"],
        "clave_peligro" => b["clave"],
        "lugar" => nombre,
        "cvegeo" => cvegeo,
        "medida" => m["tipo"],
        "cerca_m" => r["cerca_m"]
      })
    end
  end

  defp fila_fija(r) do
    clave = r["zona"]["clave"]
    Map.merge(fila_zona(r), %{id: "fija-#{:erlang.phash2(clave)}", nota: "fija", fija: clave})
  end

  defp citas(resultado, "poblacion", enlace) do
    [
      Cita.armar("censo",
        que: "#{titulo_poblacion(resultado)} (AGEB urbanos y localidades)",
        datos: "2020",
        enlace: enlace
      )
    ]
  end

  defp citas(resultado, clave, enlace) do
    b = bloque(resultado, clave)

    for fuente <- List.wrap(Cotejo.fuente_peligro(clave)) do
      Cita.armar(fuente,
        que: "#{b["titulo"]}, #{lugar(resultado)}, por #{b["nivel"]}",
        datos: b["fecha_dato"] not in [nil, ""] && b["fecha_dato"],
        enlace: enlace
      )
    end
  end

  ## Enlace

  @doc "Lo que la tabla escribe en el enlace de /mapa."
  def a_url(nil), do: [tabla: nil, peligro: nil, fijas: nil]

  def a_url(t) do
    fijas = claves_fijas(t)

    [
      tabla: if(t.vista in @vistas, do: t.vista, else: "1"),
      peligro: t.peligro,
      fijas: fijas != [] && Enum.join(fijas, @sep_fijas)
    ]
  end

  # Las que ya llegaron y las que siguen en camino, en el orden del enlace (las
  # fijadas aquí, al final): el enlace no pierde ninguna ni las revuelve.
  defp claves_fijas(t) do
    (Enum.map(t.fijas, & &1.fija) ++ t.fijas_pendientes)
    |> Enum.uniq()
    |> Enum.sort_by(&(Enum.find_index(t.fijas_url, fn c -> c == &1 end) || length(t.fijas_url)))
  end

  @doc """
  Abre la tabla de un enlace (`tabla=1`, `lista`, `matriz` o `mapas`) con su
  peligro y sus fijas, que se consultan al abrirlo en el orden del enlace.
  """
  def de_url(socket, %{"tabla" => tabla} = params) when is_binary(tabla) do
    claves =
      (params["fijas"] || "")
      |> String.split(@sep_fijas, trim: true)
      |> Enum.uniq()
      |> Enum.take(@max_fijas)

    t = %{
      @vacia
      | vista: if(tabla in @vistas, do: tabla),
        peligro: if(is_binary(params["peligro"]), do: params["peligro"]),
        fijas_url: claves,
        ligada: Municipios.de_url(socket, params)
    }

    socket |> assign(riesgos_tabla: t) |> consultar() |> pedir_fijas(claves)
  end

  def de_url(socket, _params), do: socket

  defp pedir_fijas(socket, claves) do
    a = socket.assigns

    case Campos.cerca(a.riesgos_form.params["cerca_m"] || "1000") do
      {:ok, metros} ->
        Enum.reduce(claves, socket, fn clave, s ->
          if limite(s.assigns) == :ok do
            s
            |> cambiar(fijas_pendientes: s.assigns.riesgos_tabla.fijas_pendientes ++ [clave])
            |> start_async({:tabla_riesgos, {:fija, clave}}, fn ->
              {ZonaSelector.resolver(clave), MapoCore.riesgos_zona(clave, metros)}
            end)
          else
            s
          end
        end)

      _ ->
        socket
    end
  end
end
