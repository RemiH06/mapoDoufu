defmodule MapoWeb.MapaLive.TablaServicios do
  @moduledoc """
  "Ver como tabla" del acetato Servicios de /mapa: lo que era la vista
  /accesibilidad, su segunda plantilla (docs/producto/accesibilidad.md). La lista
  con un renglón por servicio, la matriz por municipio con las zonas fijas y los
  mapas chicos, con cómo citar cada servicio.

  No consulta aparte: lee lo que trajo el acetato (`servicios_meta`, todos los
  servicios con sus curvas), que se pone al abrir la tabla. Elegir un servicio lo
  pone en el acetato sin consultar: el plano ya tiene los minutos de todos. El modo y los minutos son los del acetato. El estado vive
  en `servicios_tabla` y va en el enlace (`stabla`, `fijas`); los eventos le
  llegan por `MapaLive.Tablas`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Url, only: [sincronizar_url: 1, params_url: 1, ruta_mapa: 1]

  alias Mapo.Limite
  alias Mapo.MapoCore
  alias MapoWeb.Accesibilidad
  alias MapoWeb.AccesibilidadLive.Resultado
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.Servicios

  @vistas ~w(lista matriz mapas)
  @max_fijas 4
  @sep_fijas "~"
  @max_consultas 60
  @ventana 3600

  @vacia %{
    vista: nil,
    modo: nil,
    fijas: [],
    fijas_url: [],
    fijas_pendientes: [],
    ligada: %MapoWeb.TablaLigada{},
    citando: nil,
    citas: [],
    cita_enlace: nil
  }

  def vistas, do: @vistas

  attr :tabla, :map, default: nil
  attr :meta, :map, default: nil

  def tabla(assigns) do
    assigns = assign(assigns, max_fijas: @max_fijas)

    ~H"""
    <div class="cinta-botones tabla-riesgos-boton">
      <button
        type="button"
        id="ver-tabla-servicios"
        class="boton"
        phx-click="tabla_servicios"
        aria-expanded={to_string(@tabla != nil)}
        aria-controls="tabla-servicios"
      >
        {if @tabla, do: "Cerrar la tabla", else: "Ver como tabla"}
      </button>
      <span :if={is_nil(@tabla)} class="cinta-texto">
        Todos los servicios de la zona, municipio por municipio.
      </span>
    </div>

    <section
      :if={@tabla}
      id="tabla-servicios"
      class="tabla-riesgos riesgos cotejo-servicios"
      aria-label="Servicios como tabla"
    >
      <p :if={is_nil(@meta)} class="cinta-texto">
        Elige una zona arriba y pon el acetato para verlo como tabla.
      </p>

      <div :if={@meta} class="cotejo-barra">
        <h3>Servicios de {@meta["zona"]["nombre"]}</h3>
        <Cotejo.vistas vista={vista(@tabla, @meta)} />
      </div>
      <p :if={@meta} class="secundario">
        Cada servicio por separado, con la gente que lo usa, sin índice. {como_se_miden(@meta["modo"])}
      </p>

      <Municipios.barra :if={@meta} tabla={@tabla} resultado={@meta} />
      <Resultado.resultado
        :if={@meta}
        resultado={@meta}
        vista={vista(@tabla, @meta)}
        servicio={@meta["servicio"]}
        umbral={@meta["umbral"]}
        fijas={@tabla.fijas}
        max_fijas={@max_fijas}
        fijas_pendientes={@tabla.fijas_pendientes}
        ligada={@tabla.ligada}
        citando={@tabla.citando}
        citas={@tabla.citas}
        cita_enlace={@tabla.cita_enlace}
      />
    </section>
    """
  end

  defp como_se_miden("tp"),
    do: "Minutos a pie y en camión o tren, con los horarios de los GTFS."

  defp como_se_miden(_modo), do: "Minutos por calle, sin tráfico."

  defp vista(%{vista: v}, _meta) when v in @vistas, do: v
  defp vista(_tabla, meta), do: if(Resultado.varios?(meta), do: "matriz", else: "lista")

  ## Eventos

  def evento("tabla_servicios", _params, socket) do
    if socket.assigns.servicios_tabla do
      {:noreply,
       socket
       |> assign(servicios_tabla: nil, servicios_minutos: nil)
       |> Municipios.pintar()
       |> sincronizar_url()}
    else
      {:noreply,
       socket
       |> assign(servicios_tabla: @vacia, riesgos_tabla: nil)
       |> Servicios.poner_servicios(socket.assigns.servicios_form.params)
       |> sincronizar_url()}
    end
  end

  def evento(_evento, _params, %{assigns: %{servicios_tabla: nil}} = socket),
    do: {:noreply, socket}

  def evento("vista", %{"vista" => vista}, socket) when vista in @vistas do
    if socket.assigns.servicios_meta,
      do: {:noreply, socket |> cambiar(vista: vista) |> Municipios.pintar() |> sincronizar_url()},
      else: {:noreply, socket}
  end

  # Elegir un servicio lo pone en el acetato: lo pinta el plano grande, con los
  # minutos que ya tiene (`Servicios.cambiar_servicio`), sin volver a consultar.
  def evento("ver", %{"clave" => clave}, socket) when is_binary(clave) do
    a = socket.assigns

    if a.servicios_meta && calculado?(a.servicios_meta, clave) &&
         a.servicios_meta["servicio"] != clave do
      {:noreply,
       socket
       |> cambiar(citando: nil)
       |> Servicios.cambiar_servicio(clave)
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("fijar", _params, socket) do
    t = socket.assigns.servicios_tabla
    r = socket.assigns.servicios_meta

    if r && not Resultado.fija?(t.fijas, r) && length(t.fijas) < @max_fijas do
      {:noreply,
       socket |> cambiar(fijas: t.fijas ++ [Resultado.fila_fija(r)]) |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("soltar", %{"clave" => clave}, socket) do
    fijas = Enum.reject(socket.assigns.servicios_tabla.fijas, &(&1.clave == clave))
    {:noreply, socket |> cambiar(fijas: fijas) |> sincronizar_url()}
  end

  def evento("citar", %{"clave" => clave}, socket) when is_binary(clave) do
    a = socket.assigns
    r = a.servicios_meta

    cond do
      a.servicios_tabla.citando == clave ->
        {:noreply, cambiar(socket, citando: nil)}

      is_nil(r) or not calculado?(r, clave) ->
        {:noreply, socket}

      true ->
        con_servicio = %{a | servicios_meta: Map.put(r, "servicio", clave)}
        enlace = Cita.enlace(ruta_mapa(params_url(con_servicio)))

        {:noreply,
         cambiar(socket,
           citando: clave,
           citas: Accesibilidad.citas_servicio(r, clave, r["umbral"], enlace),
           cita_enlace: enlace
         )}
    end
  end

  def evento(_evento, _params, socket), do: {:noreply, socket}

  defp cambiar(socket, cambios),
    do:
      assign(socket,
        servicios_tabla: Map.merge(socket.assigns.servicios_tabla, Map.new(cambios))
      )

  defp calculado?(r, clave),
    do: Enum.any?(r["servicios"], &(&1["clave"] == clave and &1["calculado"]))

  ## Lo que trae el acetato

  @doc """
  Lo llama `Servicios.poner_servicios` con lo que mandó mapo_core, plano incluido:
  con la tabla abierta, los mapas chicos se dibujan con todos los servicios
  (el plano grande solo recibe el pintado). Contadas en otro modo, las fijas se
  sueltan.
  """
  def recibir(%{assigns: %{servicios_tabla: nil}} = socket, _r), do: socket

  def recibir(socket, r) do
    t = socket.assigns.servicios_tabla
    modo = r["modo"]

    socket
    |> cambiar(modo: modo, fijas: if(t.modo in [nil, modo], do: t.fijas, else: []), citando: nil)
    |> push_event("zona", %{
      zona: r["zona"]["geojson"],
      limites: r["zona"]["limites"],
      plano: r["plano"],
      umbral: socket.assigns.servicios_meta["umbral"],
      # Para "Descargar": una columna de minutos por servicio calculado.
      titulos: for(s <- r["servicios"], s["calculado"], into: %{}, do: {s["clave"], s["titulo"]})
    })
    |> Municipios.recibir()
  end

  @doc "Una zona fija del enlace, cuando llega de mapo_core."
  def recibir(socket, {:fija, clave}, {:ok, {:ok, r}}) do
    t = socket.assigns.servicios_tabla
    fija = %{Resultado.fila_fija(r) | clave: clave}
    orden = &Enum.find_index(t.fijas_url, fn c -> c == &1.clave end)

    cambiar(socket,
      fijas: Enum.sort_by(Enum.reject(t.fijas, &(&1.clave == clave)) ++ [fija], orden),
      fijas_pendientes: List.delete(t.fijas_pendientes, clave)
    )
  end

  def recibir(socket, {:fija, clave}, _fallo) do
    socket
    |> cambiar(
      fijas_pendientes: List.delete(socket.assigns.servicios_tabla.fijas_pendientes, clave)
    )
    |> put_flash(:error, "Una de las zonas fijas del enlace no se pudo consultar.")
  end

  ## Enlace

  @doc "Lo que la tabla escribe en el enlace de /mapa."
  def a_url(nil), do: [stabla: nil, fijas: nil]

  def a_url(t) do
    fijas =
      (Enum.map(t.fijas, & &1.clave) ++ t.fijas_pendientes)
      |> Enum.uniq()
      |> Enum.sort_by(&(Enum.find_index(t.fijas_url, fn c -> c == &1 end) || length(t.fijas_url)))

    [
      stabla: if(t.vista in @vistas, do: t.vista, else: "1"),
      fijas: fijas != [] && Enum.join(fijas, @sep_fijas)
    ]
  end

  @doc """
  Abre la tabla de un enlace (`stabla=1`, `lista`, `matriz` o `mapas`) con sus
  fijas. Va antes de `servicios_de_url`, para que el acetato llegue con la tabla
  ya abierta y una sola consulta; si el enlace no trae servicio, se pone con el
  de omisión. Con `tabla` (la de Riesgos) en el mismo enlace, gana esa: hay una
  tabla a la vez.
  """
  def de_url(socket, %{"stabla" => v} = params) when is_binary(v) do
    if is_binary(params["tabla"]) do
      socket
    else
      claves =
        (params["fijas"] || "")
        |> String.split(@sep_fijas, trim: true)
        |> Enum.uniq()
        |> Enum.take(@max_fijas)

      t = %{
        @vacia
        | vista: if(v in @vistas, do: v),
          fijas_url: claves,
          ligada: Municipios.de_url(socket, params)
      }

      modo = Accesibilidad.modo(params["modo"])

      socket
      |> assign(servicios_tabla: t)
      |> then(
        &if(is_binary(params["servicio"]),
          do: &1,
          else: Servicios.poner_servicios(&1, Map.take(params, ~w(modo umbral)))
        )
      )
      |> pedir_fijas(claves, modo)
    end
  end

  def de_url(socket, _params), do: socket

  defp pedir_fijas(socket, claves, modo) do
    Enum.reduce(claves, socket, fn clave, s ->
      if limite(s.assigns) == :ok do
        s
        |> cambiar(fijas_pendientes: s.assigns.servicios_tabla.fijas_pendientes ++ [clave])
        |> start_async({:tabla_servicios, {:fija, clave}}, fn ->
          MapoCore.accesibilidad_zona(clave, modo)
        end)
      else
        s
      end
    end)
  end

  defp limite(%{cuenta?: false}), do: :ok

  defp limite(a) do
    if Limite.permitir?({:accesibilidad, a.current_scope.user.id}, @max_consultas, @ventana),
      do: :ok,
      else: :error
  end
end
