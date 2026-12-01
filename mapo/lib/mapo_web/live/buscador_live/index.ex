defmodule MapoWeb.BuscadorLive.Index do
  use MapoWeb, :live_view

  import MapoWeb.BuscadorLive.Pregunta
  import MapoWeb.BuscadorLive.Respuesta

  alias Mapo.{Limite, MapoCore}
  alias MapoWeb.Escala
  alias MapoWeb.ZonaSelector

  # Modo buscador (docs/producto/buscador.md): una pregunta en español común
  # se vuelve una plantilla con huecos, y la plantilla se resuelve con la misma
  # lógica del modo técnico. Las dos entradas llevan a lo mismo: escribir la
  # pregunta (mapo_core la interpreta, sin modelo de lenguaje) o llenar la
  # plantilla a mano. Qué huecos lleva cada intención lo dice mapo_core en su
  # catálogo; aquí solo se dibujan.
  #
  # El plano es el mismo hook de /mapa (MapaTecnico): recibe las mismas capas
  # y pinta con la piel del enfoque de la respuesta. Antes de la respuesta no
  # se ve: la pantalla es solo la pregunta (salvo cuando la pregunta pide un
  # punto en el plano). La pregunta va en la URL (`?q=`) para poder
  # compartirla, y si se entiende completa se resuelve sin más clics.

  @vacia %{
    "intencion" => nil,
    "rubro" => nil,
    "sector" => nil,
    "municipios" => [],
    "minutos" => nil,
    "edad" => nil,
    "solo_publicos" => false,
    "lat" => nil,
    "lon" => nil
  }

  @capas ~w(puntos coropleta voronoi isocrona zonas focos)

  # Sin mínimo ni minutos, mapo_core arranca en la mediana de cada uno. Por
  # omisión, lejos de la competencia; el patrón del rubro dice si se agrupa.
  @criterios %{
    "indicador" => "pobtot",
    "minimo" => nil,
    "minutos" => nil,
    "orden" => "indicador",
    "sentido" => "lejos"
  }

  @ejemplos [
    "¿Dónde pongo una florería en Zapopan?",
    "¿Cuántos supermercados hay en Guadalajara y Tlaquepaque?",
    "¿Cuántas farmacias hay a 10 minutos de aquí?",
    "¿Dónde busco gente de 18 a 24 años en Zapopan?",
    "¿Cómo es Tlaquepaque?"
  ]

  @impl true
  def render(assigns) do
    assigns = assign(assigns, ejemplos: @ejemplos)

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="buscador" full_width?={true}>
      <:membrete>
        <%!-- La zona común (docs/producto/zona.md), solo por municipio: las
        cifras, el IMSS y la ENOE del buscador van por municipio. --%>
        <div class="ubicacion ubicacion-buscador">
          <.live_component
            module={ZonaSelector}
            id="zona"
            zona={@zona}
            scope={@current_scope}
            etiqueta="Dónde"
            dibujar?={false}
            tipos={~w(estado municipio metropoli)}
            placeholder="Estado, municipio o metrópoli"
          />
        </div>
      </:membrete>

      <div
        id="mapa-tecnico"
        phx-hook="MapaTecnico"
        phx-update="ignore"
        data-margen
        class="plano-gl flex-1 min-h-0 w-full"
      >
      </div>

      <section
        id="pregunta"
        class={["pregunta pegado", @resultado && "resuelta", sin_plano?(assigns) && "sin-plano"]}
        aria-labelledby="pregunta-titulo"
      >
        <h1 id="pregunta-titulo">Pregúntale al plano</h1>

        <.form
          for={%{}}
          as={:pregunta}
          id="pregunta_form"
          phx-change="escribir"
          phx-submit="entender"
          class="pregunta-texto"
        >
          <div id="caja-pregunta" class="caja-pregunta" phx-hook=".Sugerencias">
            <input
              id="pregunta-texto"
              type="text"
              name="pregunta[texto]"
              value={@texto}
              maxlength="300"
              placeholder="¿Dónde pongo una florería en Zapopan?"
              aria-label="Pregunta"
              class="campo"
              autocomplete="off"
              phx-debounce="120"
              role="combobox"
              aria-autocomplete="list"
              aria-controls="sugerencias"
              aria-expanded={to_string(@sugerencias != [])}
            />
            <ul
              :if={@sugerencias != []}
              id="sugerencias"
              role="listbox"
              aria-label="Sugerencias"
              class="sugerencias"
              phx-remove={
                JS.hide(transition: {"sugerencias-salida", "", "sugerencias-fuera"}, time: 180)
              }
            >
              <li
                :for={{s, i} <- Enum.with_index(@sugerencias)}
                id={"sugerencia-#{i}"}
                role="option"
                aria-selected="false"
                data-texto={s["texto"]}
              >
                <span class="previo">{previo(s)}</span><b>{s["completa"]}</b>
                <span :if={pista?(s)} class="pista">{s["nombre"]}</span> <em>{s["tipo"]}</em>
              </li>
            </ul>
          </div>
          <button class="boton primario" phx-disable-with="Leyendo...">Preguntar</button>
        </.form>

        <button
          :if={@resultado}
          type="button"
          class="editar-plantilla"
          phx-click={JS.toggle_class("abierta", to: "#pregunta")}
        >
          Editar la plantilla
        </button>

        <p :if={@catalogo == nil} class="aviso">
          mapo_core no responde: no se pueden armar las plantillas ahorita.
        </p>

        <.form
          :if={@catalogo}
          for={%{}}
          as={:plantilla}
          id="plantilla_form"
          phx-change="editar"
          phx-submit="resolver"
          class="plantilla"
        >
          <label class="tipo-pregunta">
            <span class="etiqueta">Tipo de pregunta</span>
            <select
              name="plantilla[intencion]"
              class={["hueco", is_nil(@plantilla["intencion"]) && "vacio"]}
            >
              <option value="">elige una</option>
              {Phoenix.HTML.Form.options_for_select(
                Enum.map(@catalogo["intenciones"], &{&1["nombre"], &1["intencion"]}),
                @plantilla["intencion"]
              )}
            </select>
          </label>

          <p :if={@plantilla["intencion"]} class="frase">
            <.frase
              intencion={@plantilla["intencion"]}
              plantilla={@plantilla}
              catalogo={@catalogo}
              municipios={@municipios}
            />
          </p>

          <label
            :if={@plantilla["intencion"] in ["donde_poner", "cuantos", "cuantos_cerca"]}
            class="publicos"
          >
            <input type="hidden" name="plantilla[solo_publicos]" value="false" />
            <input
              type="checkbox"
              name="plantilla[solo_publicos]"
              value="true"
              checked={@plantilla["solo_publicos"]}
            /> Solo del sector público
          </label>

          <div class="plantilla-pie">
            <button
              class="boton primario"
              disabled={huecos_vacios(@plantilla, @catalogo) != []}
              phx-disable-with="Resolviendo..."
            >
              Resolver
            </button>

            <span :if={@plantilla["intencion"] && huecos_vacios(@plantilla, @catalogo) != []}>
              Falta: {Enum.map_join(huecos_vacios(@plantilla, @catalogo), ", ", &nombre_hueco/1)}.
            </span>
          </div>
        </.form>

        <ul :if={@avisos != []} class="avisos">
          <li :for={aviso <- @avisos}>{aviso}</li>
        </ul>

        <p :if={@reconocidos != []} class="reconocidos">
          Entendí:
          <span :for={r <- @reconocidos} class="recorte">
            {r["nombre"]} <em>{tipo(r["tipo"])}</em>
          </span>
        </p>

        <div :if={is_nil(@plantilla["intencion"]) and @escrito == ""} class="ejemplos">
          <span>Por ejemplo:</span>
          <.link :for={e <- @ejemplos} patch={~p"/buscador?#{[q: e]}"}>{e}</.link>
        </div>
        <MapoWeb.MenuRubros.menu
          :if={@catalogo}
          id="menu-rubros"
          catalogo={@catalogo}
          evento="elegir_que"
        />
      </section>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".Sugerencias">
        // Flechas para recorrer las sugerencias, Enter o Tab para tomar la
        // marcada (sin marcada, Enter pregunta). Tomarla completa el texto
        // en el navegador: LiveView no toca el valor de una caja con foco.
        export default {
          mounted() {
            this.caja = this.el.querySelector("input")
            this.activa = -1
            this.caja.addEventListener("keydown", e => {
              const ops = this.opciones()
              if (!ops.length) return
              if (e.key === "ArrowDown" || e.key === "ArrowUp") {
                e.preventDefault()
                const n = ops.length
                this.activa = e.key === "ArrowDown"
                  ? (this.activa + 1 >= n ? -1 : this.activa + 1)
                  : (this.activa - 1 < -1 ? n - 1 : this.activa - 1)
                this.marcar()
              } else if ((e.key === "Enter" || e.key === "Tab") && this.activa >= 0) {
                e.preventDefault()
                this.tomar(ops[this.activa])
              } else if (e.key === "Escape") {
                this.el.querySelector(".sugerencias")?.setAttribute("hidden", "")
                this.caja.setAttribute("aria-expanded", "false")
              }
            })
            // mousedown y no click: así la caja no pierde el foco.
            this.el.addEventListener("mousedown", e => {
              const op = e.target.closest("[role=option]")
              if (op) { e.preventDefault(); this.tomar(op) }
            })
          },
          updated() {
            this.activa = -1
            this.marcar()
          },
          opciones() {
            const lista = this.el.querySelector(".sugerencias:not([hidden])")
            return lista ? [...lista.querySelectorAll("[role=option]")] : []
          },
          marcar() {
            this.opciones().forEach((op, i) => op.setAttribute("aria-selected", String(i === this.activa)))
            const op = this.opciones()[this.activa]
            if (op) this.caja.setAttribute("aria-activedescendant", op.id)
            else this.caja.removeAttribute("aria-activedescendant")
          },
          tomar(op) {
            const texto = op.dataset.texto
            this.caja.value = texto.endsWith(" ") ? texto : texto + " "
            this.caja.setSelectionRange(this.caja.value.length, this.caja.value.length)
            this.caja.dispatchEvent(new Event("input", {bubbles: true}))
          }
        }
      </script>

      <p :if={@resolviendo} class="consultando aviso-plano pegado">
        Resolviendo con las fuentes, tarda unos segundos.
      </p>

      <.respuesta
        :if={@resultado}
        resultado={@resultado}
        escala={@escala}
        catalogo={@catalogo}
        zonas={@zonas}
        zonas_error={@zonas_error}
        criterios={@criterios}
        zona_vista={@zona_vista}
        patron={@patron}
        patron_error={@patron_error}
      />
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    estados =
      case MapoCore.estados() do
        {:ok, %{"features" => features}} ->
          features
          |> Enum.map(fn %{"properties" => p} -> {p["nomgeo"], p["cvegeo"]} end)
          |> Enum.sort()

        {:error, _} ->
          []
      end

    catalogo =
      case MapoCore.buscador_catalogo() do
        {:ok, catalogo} -> catalogo
        {:error, _} -> nil
      end

    # Por ahora solo Jalisco tiene DENUE y censo cargados; si hay más estados,
    # se elige en el membrete.
    cve_ent =
      cond do
        Enum.any?(estados, &(elem(&1, 1) == "14")) -> "14"
        estados != [] -> estados |> hd() |> elem(1)
        true -> nil
      end

    # Abre con la zona guardada de la cuenta si es de las que sirven aquí; si
    # no, con el estado por omisión.
    {zona, cve_ent} =
      with %{} = guardada <- ZonaSelector.zona_inicial(socket.assigns.current_scope),
           {:ok, ent, _} <- contexto(guardada) do
        {guardada, ent}
      else
        _ -> {estado_zona(cve_ent), cve_ent}
      end

    # El plano abre encuadrado en el estado elegido, no en México entero.
    socket =
      if connected?(socket) and cve_ent,
        do: push_event(socket, "encuadrar_estado", %{cve_ent: cve_ent}),
        else: socket

    {:ok,
     assign(socket,
       page_title: "Buscador",
       cve_ent: cve_ent,
       zona: zona,
       municipios: municipios_de(cve_ent),
       catalogo: catalogo,
       texto: "",
       escrito: "",
       sugerencias: [],
       plantilla: @vacia,
       reconocidos: [],
       avisos: [],
       resultado: nil,
       escala: nil,
       resolviendo: false,
       resuelta: nil,
       zonas: nil,
       zonas_error: nil,
       criterios: @criterios,
       zona_vista: nil,
       patron: nil,
       patron_error: nil
     )}
  end

  @impl true
  # `?q=` sola es como siempre (los enlaces viejos); `zona=` pone antes el
  # estado y, si la pregunta no nombra municipios, los de la zona.
  def handle_params(%{"q" => texto} = params, _uri, socket) when texto != "" do
    socket =
      with clave when is_binary(clave) <- params["zona"],
           {:ok, zona} <- ZonaSelector.resolver(clave),
           {:ok, ent, _} <- contexto(zona) do
        poner_contexto(socket, zona, ent)
      else
        _ -> socket
      end

    {:noreply, interpretar(socket, String.slice(texto, 0, 300))}
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  # Lo manda el selector de zona. La zona da el estado y llena el hueco de
  # municipios (un estado lo deja vacío); lo que no es por municipio no entra.
  @impl true
  def handle_info({:zona_elegida, zona}, socket) do
    case contexto(zona) do
      {:ok, ent, muns} ->
        {:noreply,
         socket
         |> poner_contexto(zona, ent)
         # Lo que se entendió del texto ya no es lo que dice la plantilla.
         |> assign(reconocidos: [])
         |> cambiar_plantilla(%{socket.assigns.plantilla | "municipios" => muns})
         |> limpiar_resultado()
         |> resolver_si_completa()}

      {:error, mensaje} ->
        anterior = socket.assigns.zona

        {:noreply,
         socket
         |> put_flash(:error, mensaje)
         |> push_event("zona_elegida", %{geojson: anterior && anterior["geojson"]})}
    end
  end

  # Sugerencias mientras se escribe. Con la caja vacía se van (y vuelven
  # los ejemplos); una respuesta vieja que llega tarde no las revive.
  @impl true
  def handle_event("escribir", %{"pregunta" => %{"texto" => texto}}, socket) do
    texto = String.slice(texto, 0, 300)
    socket = assign(socket, escrito: texto)

    if String.trim(texto) == "" or is_nil(socket.assigns.cve_ent) do
      {:noreply, assign(socket, sugerencias: [])}
    else
      cve_ent = socket.assigns.cve_ent

      {:noreply,
       start_async(socket, :sugerir, fn -> {texto, MapoCore.buscador_sugerir(texto, cve_ent)} end)}
    end
  end

  def handle_event("entender", %{"pregunta" => %{"texto" => texto}}, socket) do
    socket = assign(socket, sugerencias: [])

    case String.trim(texto) do
      "" -> {:noreply, socket}
      texto -> {:noreply, push_patch(socket, to: ruta(texto, socket.assigns.zona))}
    end
  end

  def handle_event("elegir_que", %{"que" => que}, socket) do
    {:noreply, cambiar_plantilla(socket, poner_que(socket.assigns.plantilla, que))}
  end

  def handle_event("editar", %{"plantilla" => params}, socket) do
    {:noreply,
     socket
     |> cambiar_plantilla(editar(socket.assigns.plantilla, params, socket))
     |> sincronizar_zona()}
  end

  def handle_event("quitar_municipio", %{"cve" => cve}, socket) do
    plantilla = Map.update!(socket.assigns.plantilla, "municipios", &List.delete(&1, cve))
    {:noreply, socket |> cambiar_plantilla(plantilla) |> sincronizar_zona()}
  end

  def handle_event("click_mapa", %{"lat" => lat, "lon" => lon}, socket) do
    # Acerca el plano al punto: un clic a escala de país cae en cualquier
    # parte, y así se ve dónde quedó para corregirlo.
    if socket.assigns.plantilla["intencion"] == "cuantos_cerca" do
      {:noreply,
       socket
       |> cambiar_plantilla(%{socket.assigns.plantilla | "lat" => lat, "lon" => lon})
       |> push_event("centrar", %{lat: lat, lon: lon, zoom: 12})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("usar_ubicacion", _params, socket),
    do: {:noreply, push_event(socket, "pedir_ubicacion", %{})}

  def handle_event("ubicacion_fallida", _params, socket) do
    {:noreply,
     put_flash(socket, :error, "El navegador no dio la ubicación. Haz clic en el plano.")}
  end

  def handle_event("resolver", _params, socket), do: {:noreply, resolver(socket)}

  def handle_event("criterios", %{"criterios" => params}, socket) do
    actual = socket.assigns.criterios
    indicador = params["indicador"] || actual["indicador"]

    criterios = %{
      "indicador" => indicador,
      # El mínimo de otro indicador no significa nada: regresa a su mediana.
      "minimo" => if(indicador == actual["indicador"], do: numero(params["minimo"])),
      "minutos" => numero(params["minutos"]),
      "orden" => params["orden"] || actual["orden"],
      "sentido" => if(params["sentido"] == "cerca", do: "cerca", else: "lejos")
    }

    {:noreply, socket |> assign(criterios: criterios) |> quitar_zona_vista() |> pedir_zonas()}
  end

  def handle_event("ver_foco", %{"lat" => lat, "lon" => lon}, socket) do
    with {lat, ""} <- Float.parse(lat), {lon, ""} <- Float.parse(lon) do
      {:noreply, push_event(socket, "centrar", %{lat: lat, lon: lon, zoom: 15})}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("ver_zona", %{"cvegeo" => cvegeo}, socket) do
    %{cve_ent: cve_ent, resuelta: plantilla, zonas: zonas} = socket.assigns

    case zonas && Enum.find(zonas["filas"], &(&1["cvegeo"] == cvegeo)) do
      nil ->
        {:noreply, socket}

      fila ->
        minutos = max(ceil(zonas["criterios"]["minutos"] || 5), 1)

        cerca =
          Map.merge(plantilla, %{
            "intencion" => "cuantos_cerca",
            "minutos" => minutos,
            "lat" => fila["lat"],
            "lon" => fila["lon"]
          })

        {:noreply,
         start_async(socket, :ver_zona, fn ->
           {fila, minutos, MapoCore.buscador_resolver(cve_ent, cerca)}
         end)}
    end
  end

  @impl true
  def handle_async(:sugerir, {:ok, {texto, respuesta}}, socket) do
    cond do
      # Tarde: ya se escribió otra cosa (o se borró todo).
      texto != socket.assigns.escrito ->
        {:noreply, socket}

      match?({:ok, %{"sugerencias" => _}}, respuesta) ->
        {:ok, %{"sugerencias" => sugerencias}} = respuesta
        {:noreply, assign(socket, sugerencias: sugerencias)}

      # Sin mapo_core no hay sugerencias, pero la pregunta igual se puede hacer.
      true ->
        {:noreply, assign(socket, sugerencias: [])}
    end
  end

  def handle_async(:sugerir, _fallo, socket), do: {:noreply, assign(socket, sugerencias: [])}

  # Se reemplaza la entrada del buscador: así "atrás" no vuelve a una
  # pregunta que se resuelve sola y regresa al perfil.
  def handle_async(:resolver, {:ok, {:ok, %{"perfil" => perfil}}}, socket) do
    {:noreply,
     push_navigate(socket,
       to: "/perfil?zona=mun:#{perfil["cve_ent"]}#{perfil["cve_mun"]}",
       replace: true
     )}
  end

  def handle_async(:resolver, {:ok, {:ok, resultado}}, socket) do
    capas = resultado["capas"] && Map.update(resultado["capas"], "coropleta", nil, &densidad/1)
    escala = capas["coropleta"] && Escala.de_geojson(capas["coropleta"]["geojson"])

    socket =
      Enum.reduce(@capas, socket, fn id, socket ->
        push_event(socket, "capa_#{id}", datos_capa(id, capas[id], escala))
      end)

    {:noreply,
     socket
     |> assign(
       resultado: resultado,
       escala: escala,
       resolviendo: false,
       zonas: nil,
       zonas_error: nil,
       criterios: @criterios,
       zona_vista: nil,
       patron: nil,
       patron_error: nil
     )
     |> push_event("piel", %{piel: piel(resultado["intencion"])})
     |> pedir_zonas()
     |> pedir_patron()}
  end

  def handle_async(
        :resolver,
        {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}},
        socket
      ) do
    {:noreply, socket |> assign(resolviendo: false) |> put_flash(:error, m)}
  end

  def handle_async(:resolver, _fallo, socket) do
    {:noreply,
     socket
     |> assign(resolviendo: false)
     |> put_flash(:error, "mapo_core no está disponible ahorita mismo.")}
  end

  # Una respuesta que llega después de cambiar de pregunta ya no aplica.
  def handle_async(:zonas, _respuesta, %{assigns: %{resultado: nil}} = socket),
    do: {:noreply, socket}

  def handle_async(:zonas, {:ok, {:ok, zonas}}, socket) do
    {:noreply,
     socket
     |> assign(
       zonas: zonas,
       zonas_error: nil,
       criterios: Map.merge(socket.assigns.criterios, zonas["criterios"])
     )
     |> push_event("capa_zonas", %{activa: true, cvegeos: zonas["cvegeos"]})}
  end

  def handle_async(:patron, _respuesta, %{assigns: %{resultado: nil}} = socket),
    do: {:noreply, socket}

  def handle_async(:patron, {:ok, {:ok, patron}}, socket) do
    focos = patron["focos"]["lista"]

    {:noreply,
     socket
     |> assign(patron: patron, patron_error: nil)
     |> push_event("capa_focos", %{activa: focos != [], focos: focos})}
  end

  # Un 422 de mapo_core o el tope de consultas (Limite.pesada): su mensaje, tal cual.
  def handle_async(que, {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}}, socket)
      when que in [:zonas, :patron],
      do: {:noreply, assign(socket, [{:"#{que}_error", m}])}

  def handle_async(:zonas, _fallo, socket) do
    {:noreply, assign(socket, zonas_error: "No se pudieron calcular las zonas candidatas.")}
  end

  def handle_async(:patron, _fallo, socket) do
    {:noreply, assign(socket, patron_error: "No se pudo calcular el patrón del rubro.")}
  end

  def handle_async(:ver_zona, {:ok, {fila, minutos, {:ok, resultado}}}, socket) do
    capas = resultado["capas"]

    {:noreply,
     socket
     |> assign(
       zona_vista: %{
         "cvegeo" => fila["cvegeo"],
         "ageb" => fila["ageb"],
         "minutos" => minutos,
         "total" => resultado["cifras"]["total_negocios"],
         "metodo" => resultado["cifras"]["metodo"]
       }
     )
     |> push_event("capa_puntos", datos_capa("puntos", capas["puntos"], nil))
     |> push_event(
       "capa_isocrona",
       datos_capa("isocrona", capas["isocrona"], nil)
       |> Map.put("origen", Map.take(fila, ~w(lat lon)))
     )}
  end

  def handle_async(:ver_zona, _fallo, socket) do
    {:noreply, put_flash(socket, :error, "No se pudo calcular la isócrona de esa zona.")}
  end

  defp resolver(socket) do
    %{cve_ent: cve_ent, plantilla: plantilla} = socket.assigns

    socket
    |> assign(resolviendo: true, resuelta: plantilla)
    |> start_async(:resolver, fn -> MapoCore.buscador_resolver(cve_ent, plantilla) end)
  end

  # Enter resuelve: si la pregunta se entendió completa no hace falta clic.
  # Desconectado no se resuelve (start_async no corre ahí).
  defp resolver_si_completa(%{assigns: %{plantilla: plantilla, catalogo: catalogo}} = socket) do
    if catalogo && connected?(socket) && huecos_vacios(plantilla, catalogo) == [],
      do: resolver(socket),
      else: socket
  end

  defp pedir_zonas(%{assigns: %{resultado: %{"intencion" => "donde_poner"}}} = socket) do
    %{cve_ent: cve_ent, resuelta: plantilla, criterios: criterios, current_scope: s} =
      socket.assigns

    zonas = fn -> MapoCore.buscador_zonas(cve_ent, plantilla, criterios) end
    start_async(socket, :zonas, fn -> Limite.pesada(s, :buscador_zonas, zonas, 300) end)
  end

  defp pedir_zonas(socket), do: socket

  defp pedir_patron(%{assigns: %{resultado: %{"intencion" => i}}} = socket)
       when i in ~w(donde_poner cuantos) do
    %{cve_ent: cve_ent, resuelta: plantilla, current_scope: s} = socket.assigns
    patron = fn -> MapoCore.buscador_patron(cve_ent, plantilla) end
    start_async(socket, :patron, fn -> Limite.pesada(s, :buscador_patron, patron) end)
  end

  defp pedir_patron(socket), do: socket

  # La zona vista puede dejar de ser candidata: su isócrona no se queda sola.
  defp quitar_zona_vista(%{assigns: %{zona_vista: nil}} = socket), do: socket

  defp quitar_zona_vista(socket) do
    socket
    |> assign(zona_vista: nil)
    |> push_event("capa_isocrona", %{activa: false})
    |> push_event("capa_puntos", %{activa: false})
  end

  defp interpretar(socket, texto) do
    case socket.assigns.cve_ent && MapoCore.buscador_interpretar(texto, socket.assigns.cve_ent) do
      {:ok, %{"plantilla" => plantilla} = respuesta} ->
        socket
        |> assign(
          texto: texto,
          escrito: texto,
          sugerencias: [],
          reconocidos: respuesta["reconocidos"],
          avisos: respuesta["avisos"]
        )
        |> cambiar_plantilla(con_municipios_de_zona(Map.merge(@vacia, plantilla), socket))
        |> sincronizar_zona()
        |> limpiar_resultado()
        |> resolver_si_completa()

      _ ->
        socket
        |> assign(texto: texto, escrito: texto)
        |> put_flash(:error, "mapo_core no está disponible ahorita mismo.")
    end
  end

  # Los cambios de la plantilla a mano. "agregar" suma un municipio;
  # "municipio" es el único del perfil. Lo que no viene en `params` no se
  # toca. El rubro llega aparte, del menú ("elegir_que").
  defp editar(plantilla, params, socket) do
    plantilla
    |> poner_intencion(params["intencion"])
    |> poner_municipios(params, socket.assigns.municipios)
    |> poner_entero("minutos", params["minutos"])
    |> poner_valor("edad", params["edad"])
    |> poner_publicos(params["solo_publicos"])
  end

  defp poner_intencion(plantilla, nil), do: plantilla
  defp poner_intencion(plantilla, ""), do: %{plantilla | "intencion" => nil}
  defp poner_intencion(plantilla, intencion), do: %{plantilla | "intencion" => intencion}

  # "rubro:clave" o "sector:clave".
  defp poner_que(plantilla, "rubro:" <> r), do: %{plantilla | "rubro" => r, "sector" => nil}
  defp poner_que(plantilla, "sector:" <> s), do: %{plantilla | "rubro" => nil, "sector" => s}
  defp poner_que(plantilla, _), do: %{plantilla | "rubro" => nil, "sector" => nil}

  defp poner_municipios(plantilla, params, municipios) do
    validos = MapSet.new(municipios, &elem(&1, 1))

    lista =
      cond do
        Map.has_key?(params, "municipio") -> List.wrap(vacio_para_nil(params["municipio"]))
        Map.has_key?(params, "municipios") -> params["municipios"]
        Map.has_key?(params, "agregar") -> []
        true -> plantilla["municipios"]
      end

    lista = lista ++ List.wrap(vacio_para_nil(params["agregar"]))
    %{plantilla | "municipios" => lista |> Enum.filter(&(&1 in validos)) |> Enum.uniq()}
  end

  defp poner_entero(plantilla, _campo, nil), do: plantilla

  defp poner_entero(plantilla, campo, texto) do
    case Integer.parse(texto) do
      {n, ""} when n > 0 -> %{plantilla | campo => n}
      _ -> %{plantilla | campo => nil}
    end
  end

  defp poner_valor(plantilla, _campo, nil), do: plantilla
  defp poner_valor(plantilla, campo, valor), do: %{plantilla | campo => vacio_para_nil(valor)}

  defp poner_publicos(plantilla, nil), do: plantilla
  defp poner_publicos(plantilla, valor), do: %{plantilla | "solo_publicos" => valor == "true"}

  # Con la pregunta "cuántos cerca", el clic en el plano elige el punto.
  defp cambiar_plantilla(socket, plantilla) do
    socket
    |> assign(plantilla: plantilla)
    |> push_event("modo_isocrona", %{activo: plantilla["intencion"] == "cuantos_cerca"})
  end

  defp limpiar_resultado(%{assigns: %{resultado: nil}} = socket), do: socket

  defp limpiar_resultado(socket) do
    socket = Enum.reduce(@capas, socket, &push_event(&2, "capa_#{&1}", %{activa: false}))

    assign(socket,
      resultado: nil,
      escala: nil,
      zonas: nil,
      zonas_error: nil,
      zona_vista: nil,
      patron: nil,
      patron_error: nil
    )
  end

  # La población por AGEB es un conteo: como coropleta, una AGEB grande se ve
  # más poblada por ser grande. Se pinta como personas por km²
  # (docs/producto/escalas.md); sin área, sin dato.
  defp densidad(nil), do: nil

  defp densidad(capa) do
    features =
      Enum.map(capa["geojson"]["features"], fn f ->
        update_in(f["properties"], fn p ->
          area = p["area_km2"]
          v = p["valor_choropleth"]
          d = if is_number(v) and is_number(area) and area > 0, do: Float.round(v / area, 1)
          Map.put(p, "valor_choropleth", d)
        end)
      end)

    capa
    |> put_in(["geojson", "features"], features)
    |> Map.put("etiqueta", "#{capa["etiqueta"]} por km²")
  end

  defp datos_capa(_id, nil, _escala), do: %{activa: false}

  defp datos_capa("coropleta", capa, escala) do
    %{
      activa: true,
      geojson: capa["geojson"],
      etiqueta: capa["etiqueta"],
      escala: Escala.para_plano(escala)
    }
  end

  defp datos_capa("voronoi", capa, _), do: %{activa: true, geojson: capa["celdas"]}
  defp datos_capa("isocrona", capa, _), do: Map.put(capa, "activa", true)
  defp datos_capa("puntos", puntos, _), do: %{activa: true, puntos: puntos}
  defp datos_capa(id, _capa, _) when id in ~w(zonas focos), do: %{activa: false}

  # Los huecos de la intención elegida que siguen vacíos. Cuáles lleva cada
  # intención lo dice el catálogo de mapo_core, que también lo valida al
  # resolver.
  defp huecos_vacios(%{"intencion" => nil}, _catalogo), do: ["intencion"]

  defp huecos_vacios(plantilla, catalogo) do
    huecos =
      Enum.find_value(catalogo["intenciones"], [], fn i ->
        i["intencion"] == plantilla["intencion"] && i["huecos"]
      end)

    Enum.reject(huecos, &lleno?(&1, plantilla))
  end

  defp lleno?("rubro", p), do: (p["rubro"] || p["sector"]) != nil
  defp lleno?("municipios", p), do: p["municipios"] != []
  defp lleno?("municipio", p), do: length(p["municipios"]) == 1
  defp lleno?("punto", p), do: p["lat"] != nil
  defp lleno?(campo, p), do: p[campo] != nil

  defp nombre_hueco("intencion"), do: "la pregunta"
  defp nombre_hueco("rubro"), do: "el rubro"
  defp nombre_hueco("municipios"), do: "al menos un municipio"
  defp nombre_hueco("municipio"), do: "un municipio"
  defp nombre_hueco("punto"), do: "el punto de partida"
  defp nombre_hueco("minutos"), do: "los minutos"
  defp nombre_hueco("edad"), do: "la edad"

  # El plano sale con la respuesta, o antes si la pregunta pide un punto.
  defp sin_plano?(%{resultado: resultado, plantilla: plantilla}),
    do: is_nil(resultado) and plantilla["intencion"] != "cuantos_cerca"

  # El nombre oficial solo si dice algo más que lo completado ("flores" es
  # Florería; "florería" ya lo dice).
  defp pista?(%{"nombre" => nil}), do: false
  defp pista?(%{"nombre" => n, "completa" => c}), do: String.downcase(n) != String.downcase(c)

  # Lo que ya estaba escrito antes del pedazo completado; de una pregunta
  # larga, solo el final, que es lo que da contexto.
  defp previo(%{"texto" => texto, "completa" => completa}) do
    previo = String.slice(texto, 0, String.length(texto) - String.length(completa))
    if String.length(previo) > 26, do: "…" <> String.slice(previo, -24..-1//1), else: previo
  end

  defp tipo("rubro"), do: "rubro"
  defp tipo("sector"), do: "sector"
  defp tipo("municipio"), do: "municipio"

  # Vacío o inválido es nil: mapo_core regresa a la mediana.
  defp numero(nil), do: nil

  defp numero(texto) do
    case Float.parse(texto) do
      {n, ""} when n >= 0 -> if trunc(n) == n, do: trunc(n), else: n
      _ -> nil
    end
  end

  defp vacio_para_nil(""), do: nil
  defp vacio_para_nil(valor), do: valor

  # El enlace de una pregunta: la zona va solo si no es un estado entero (con
  # el estado basta la pregunta, como en los enlaces de antes de la 29).
  defp ruta(texto, %{"tipo" => t, "clave" => clave}) when t != "estado",
    do: "/buscador?" <> URI.encode_query(q: texto) <> "&" <> ZonaSelector.query(zona: clave)

  defp ruta(texto, _zona), do: "/buscador?" <> URI.encode_query(q: texto)

  # Qué estado y qué municipios da una zona, o por qué no sirve aquí.
  defp contexto(%{"tipo" => "estado", "clave" => "ent:" <> ent}), do: {:ok, ent, []}

  defp contexto(%{"tipo" => t, "estados" => [ent], "municipios" => [_ | _] = ms})
       when t in ~w(municipios metropoli),
       do: {:ok, ent, Enum.map(ms, & &1["cve_mun"])}

  defp contexto(%{"tipo" => t}) when t in ~w(municipios metropoli),
    do:
      {:error,
       "Esa zona cruza estados y el buscador trabaja dentro de uno: elige los municipios de un solo estado."}

  defp contexto(_zona),
    do:
      {:error,
       "El buscador va por municipio: elige un estado, un municipio o una metrópoli. Una colonia o un dibujo se ven en el Mapa o en el Perfil."}

  defp poner_contexto(socket, zona, ent) do
    socket = assign(socket, zona: zona)

    if ent == socket.assigns.cve_ent,
      do: socket,
      else: assign(socket, cve_ent: ent, municipios: municipios_de(ent))
  end

  defp estado_zona(nil), do: nil

  defp estado_zona(cve_ent) do
    case ZonaSelector.resolver("ent:" <> cve_ent) do
      {:ok, zona} -> zona
      {:error, _} -> nil
    end
  end

  # Una pregunta sin municipios ("¿dónde pongo una florería?") toma los de la
  # zona elegida; si los nombra, mandan los de la pregunta.
  defp con_municipios_de_zona(%{"municipios" => []} = plantilla, socket) do
    case socket.assigns.zona && contexto(socket.assigns.zona) do
      {:ok, _ent, [_ | _] = muns} -> %{plantilla | "municipios" => muns}
      _ -> plantilla
    end
  end

  defp con_municipios_de_zona(plantilla, _socket), do: plantilla

  # El hueco de municipios cambió a mano o con la pregunta: la zona lo sigue
  # (sus municipios o, sin ninguno, el estado).
  defp sincronizar_zona(%{assigns: %{plantilla: plantilla, cve_ent: ent, zona: zona}} = socket)
       when is_binary(ent) do
    muns = plantilla["municipios"]

    actuales =
      case zona && contexto(zona) do
        {:ok, ^ent, ms} -> Enum.sort(ms)
        _ -> nil
      end

    if actuales == Enum.sort(muns) do
      socket
    else
      clave =
        if muns == [], do: "ent:" <> ent, else: "mun:" <> Enum.map_join(muns, ",", &(ent <> &1))

      case ZonaSelector.resolver(clave) do
        {:ok, nueva} ->
          socket
          |> assign(zona: nueva)
          |> push_event("zona_elegida", %{geojson: nueva["geojson"]})

        {:error, _} ->
          socket
      end
    end
  end

  defp sincronizar_zona(socket), do: socket

  defp municipios_de(nil), do: []

  defp municipios_de(cve_ent) do
    case MapoCore.municipios(cve_ent) do
      {:ok, %{"features" => features}} ->
        features
        |> Enum.map(fn %{"properties" => p} -> {p["nomgeo"], p["cve_mun"]} end)
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end
end
