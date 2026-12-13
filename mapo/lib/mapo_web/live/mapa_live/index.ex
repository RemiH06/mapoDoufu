defmodule MapoWeb.MapaLive.Index do
  use MapoWeb, :live_view

  import MapoWeb.MapaLive.Calle, only: [cinta_calle: 1, poner_calle: 2, calle_de_url: 2]
  import MapoWeb.MapaLive.Edificios3d, only: [edificios_de_url: 2, poner_clima: 1]
  import MapoWeb.MapaLive.Charola
  import MapoWeb.MapaLive.CintaMarcas
  import MapoWeb.MapaLive.Citas
  import MapoWeb.MapaLive.Coloreado
  import MapoWeb.MapaLive.Coropleta
  import MapoWeb.MapaLive.Grados
  import MapoWeb.MapaLive.Isocronas
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Meta
  import MapoWeb.MapaLive.Propios
  import MapoWeb.MapaLive.Riesgos
  import MapoWeb.MapaLive.Servicios
  import MapoWeb.MapaLive.Transporte
  import MapoWeb.MapaLive.Url
  import MapoWeb.MapaLive.Voronoi
  import MapoWeb.MapaLive.Vivienda

  require MapoWeb.Marcas

  alias Mapo.Capas
  alias Mapo.Limite
  alias Mapo.MapoCore
  alias Mapo.Sesiones
  alias Mapo.Sesiones.Anotacion
  alias Mapo.Teams
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.Escala
  alias MapoWeb.LecturaCenso
  alias MapoWeb.MapaLive.Anadir
  alias MapoWeb.MapaLive.Cobertura
  alias MapoWeb.MapaLive.Despacho
  alias MapoWeb.MapaLive.Mesa
  alias MapoWeb.MapaLive.TablaRiesgos
  alias MapoWeb.MapaLive.TablaServicios
  alias MapoWeb.Marcas
  alias MapoWeb.Metas
  alias MapoWeb.Presentes

  @capas Mesa.capas()

  # Los eventos de cada acetato los atiende su módulo (MapaLive.Despacho).
  @despacho Despacho.eventos()

  # Los acetatos que se citan: los de fuentes públicas. "Tus datos" es del
  # equipo y nunca va en un enlace permanente (docs/producto/citar.md).
  @citables ~w(meta coropleta grados calle vivienda voronoi coloreado isocrona transporte riesgos servicios)

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns, capas: @capas, citables: @citables, puestas: Anadir.puestas(assigns))

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="mapa" full_width?={true}>
      <:membrete>
        <div class="ubicacion">
          <.live_component
            module={MapoWeb.ZonaSelector}
            id="zona"
            zona={@zona}
            scope={@current_scope}
          />
        </div>
      </:membrete>

      <h1 class="sr-only">Mapa técnico</h1>

      <div
        id="mapa-tecnico"
        phx-hook="MapaTecnico"
        phx-update="ignore"
        data-mesa="neutra"
        data-peligros={Cotejo.plano_json()}
        class="plano-gl flex-1 min-h-0"
      >
      </div>

      <.cinta_marcas
        elegida={@elegida}
        sesiones={@sesiones}
        sesion={@sesion}
        herramienta={@herramienta}
        marcas={@marcas}
        presentes={@presentes}
        yo={@cuenta? && @current_scope.user.email}
        vista={@vista_ofrecida}
      />

      <Anadir.cinta_anadir elegida={@elegida} cobertura={@cobertura} puestas={@puestas} />
      <section
        :for={id <- @orden}
        id={"cinta-#{id}"}
        class="cinta pegado"
        hidden={@elegida != id}
        aria-label={@capas[id].nombre}
      >
        <button type="button" class="asa" data-asa aria-label="Cambiar el alto de la cinta"></button>
        <div class="cinta-titulo">
          <h2>{@capas[id].nombre}</h2>

          <p class="fuente">{@capas[id].fuente}</p>
        </div>
        <Cobertura.aviso cobertura={@cobertura} capa={id} zona={@zona} />

        <.cinta_propios
          :if={id == "propios" and @cuenta?}
          capas={@capas_propias}
          abiertas={@abiertas}
        /> <Despacho.propios_sin_cuenta :if={id == "propios" and not @cuenta?} />
        <.cinta_coropleta
          :if={id == "coropleta"}
          form={@coropleta_form}
          indicadores={@indicadores}
          activa?={@coropleta_activa?}
          leyenda={@coropleta_leyenda}
          opciones={@coropleta_opciones}
        />
        <.cinta_voronoi
          :if={id == "voronoi"}
          lista?={@rubros_catalogo != nil}
          form={@voronoi_form}
          activa?={@voronoi_activa?}
          resumen={@voronoi_resumen}
        /> <.cinta_coloreado :if={id == "coloreado"} activa?={@coloreado_activa?} />
        <.cinta_vivienda
          :if={id == "vivienda"}
          form={@vivienda_form}
          catalogo={@vivienda_catalogo}
          activa?={@vivienda_activa?}
          escala={@vivienda_escala}
          opciones={@vivienda_opciones}
          meta={@vivienda_meta}
          ficha={@vivienda_ficha}
        />
        <.cinta_isocrona
          :if={id == "isocrona"}
          form={@isocrona_form}
          isocronas={@isocronas}
          poniendo?={@isocrona_poniendo?}
          poblacion={@isocrona_poblacion}
        />
        <.cinta_transporte
          :if={id == "transporte"}
          activa?={@transporte_activa?}
          meta={@transporte_meta}
          color={@transporte_color}
        />
        <.cinta_riesgos
          :if={id == "riesgos"}
          form={@riesgos_form}
          meta={@riesgos_meta}
          zona={@zona}
          tabla={@riesgos_tabla}
        />
        <.cinta_grados
          :if={id == "grados"}
          form={@grados_form}
          puesta={@grados_fuente}
          resumen={@grados_resumen}
        />
        <.cinta_calle
          :if={id == "calle"}
          form={@calle_form}
          puesto={@calle_indicador}
          resumen={@calle_resumen}
          edificios={@calle_3d}
          sol={@calle_sol}
          extras={%{viento: @calle_viento, noche: @calle_noche}}
          clima={@calle_clima}
        />
        <.cinta_servicios
          :if={id == "servicios"}
          form={@servicios_form}
          meta={@servicios_meta}
          escala={@servicios_escala}
          opciones={opciones_servicios(@servicios_opciones, @servicios_meta)}
          tabla={@servicios_tabla}
        />
        <MapoWeb.MapaLive.CintaMeta.cinta
          :if={id == "meta"}
          plantilla={@meta_plantilla && Metas.plantilla(@meta_plantilla)}
          valores={@meta_valores}
          giro={@meta_giro}
          punto={@meta_punto}
          poniendo?={@meta_poniendo?}
          resultado={@meta_resultado}
          fuera={@meta_fuera}
          resalte={@meta_resalte}
          conteo={@meta_conteo}
          lista?={@rubros_catalogo != nil}
        />
        <div :if={id in @citables and activa?(assigns, id)} class="cinta-citar">
          <button
            type="button"
            id={"citar-#{id}"}
            class="enlace"
            phx-click="citar"
            phx-value-capa={id}
            aria-expanded={to_string(@citando == id)}
          >
            {if @citando == id, do: "Cerrar la cita", else: "Cómo citar"}
          </button>

          <Cita.como_citar
            :if={@citando == id}
            id={"cita-#{id}"}
            citas={@citas}
            enlace={@cita_enlace}
          />
        </div>

        <Despacho.orden :if={activa?(assigns, id)} id={id} orden={@orden} />
      </section>

      <Despacho.rotulo
        lugar={lugar(assigns)}
        acetatos={acetatos(assigns)}
        fuentes={fuentes(assigns)}
        sesion={@sesion}
        cuenta?={@cuenta?}
      />

      <MapoWeb.Descarga.dialogo :if={@cuenta?} plano="mapa-tecnico" explotada />
      <MapoWeb.GuardarMapa.guardar
        :if={@cuenta?}
        vista="mapa"
        params={@url_params}
        scope={@current_scope}
        mapa={@mapa_abierto}
        sugerido={if @zona, do: lugar(assigns), else: ""}
        nota={if @abiertas != [], do: "Tus datos no se guardan en el mapa: son del equipo."}
      />
      <MapoWeb.MenuRubros.menu
        :if={@rubros_catalogo}
        id="menu-rubros-mapa"
        catalogo={@rubros_catalogo}
        evento="elegir_giro"
      />

      <.charola
        orden={@orden}
        puestas={@puestas}
        elegida={@elegida}
        sesion={@sesion}
        capas={@capas}
        cuenta?={@cuenta?}
        cobertura={@cobertura}
      />
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    cuenta? = scope != nil

    # Sin cuenta no hay sesiones ni datos del equipo, y las consultas se cuentan
    # por IP (docs/producto/mapa-sin-cuenta.md).
    sesiones = if cuenta?, do: Sesiones.list_sesiones_del_usuario(scope), else: []

    {:ok,
     assign(MapoWeb.MapaLive.Edificios3d.inicial(socket),
       cuenta?: cuenta?,
       ip: if(cuenta?, do: nil, else: MapoWeb.UserAuth.meta(socket)[:ip] || "sin-ip"),
       # La mesa neutra desde el primer render (el hook la pone al navegar).
       piel_raiz: "neutra",
       zona: nil,
       cobertura: nil,
       indicadores: Enum.map(MapoCore.indicadores_censo(), fn {c, e} -> {e, c} end),
       form: to_form(%{"cve_ent" => "", "cve_mun" => ""}, as: "mapa"),
       coropleta_form:
         to_form(LecturaCenso.params(LecturaCenso.normalizar(%{})), as: "coropleta_capa"),
       coropleta_lectura: nil,
       coropleta_opciones: Escala.por_omision(),
       coropleta_valores: nil,
       voronoi_form: to_form(%{"clase_actividad" => ""}, as: "voronoi_capa"),
       isocrona_form: to_form(%{"minutos" => "10"}, as: "isocrona_capa"),
       isocronas: [],
       isocrona_poniendo?: false,
       isocrona_poblacion: nil,
       coropleta_activa?: false,
       voronoi_activa?: false,
       voronoi_resumen: nil,
       coloreado_activa?: false,
       transporte_activa?: false,
       transporte_meta: nil,
       transporte_color: "frecuencia",
       riesgos_form:
         to_form(
           %{
             "peligros" => ~w(agua_superficial agua_subterranea descargas retc fuego),
             "cerca_m" => "1000"
           },
           as: "riesgos_capa"
         ),
       riesgos_meta: nil,
       riesgos_tabla: nil,
       servicios_tabla: nil,
       servicios_form:
         to_form(%{"servicio" => "centro_salud", "modo" => "pie", "umbral" => "15"},
           as: "servicios_capa"
         ),
       servicios_meta: nil,
       grados_form: to_form(%{"fuente" => "rezago"}, as: "grados_capa"),
       grados_fuente: nil,
       grados_resumen: nil,
       calle_form: to_form(%{"indicador" => "banqueta"}, as: "calle_capa"),
       calle_indicador: nil,
       calle_resumen: nil,
       # nil: los cortes de omisión salen del umbral (mitad, umbral y doble).
       servicios_opciones: nil,
       servicios_valores: nil,
       servicios_escala: nil,
       servicios_minutos: nil,
       meta_plantilla: nil,
       meta_valores: %{},
       meta_giro: "",
       meta_punto: nil,
       meta_poniendo?: false,
       meta: nil,
       meta_resultado: nil,
       meta_lugares: [],
       meta_fuera: [],
       meta_resalte: nil,
       meta_conteo: nil,
       coropleta_leyenda: nil,
       vivienda_form:
         to_form(%{"indicador" => "eic_alqui", "anio" => "", "segmento" => ""},
           as: "vivienda_capa"
         ),
       vivienda_catalogo: nil,
       vivienda_activa?: false,
       vivienda_escala: nil,
       vivienda_opciones: Escala.por_omision(),
       vivienda_valores: nil,
       vivienda_meta: nil,
       vivienda_ficha: nil,
       capas_propias: if(cuenta?, do: Capas.list_capas_del_usuario(scope), else: []),
       abiertas: [],
       orden: [
         "propios",
         "meta",
         "isocrona",
         "riesgos",
         "transporte",
         "voronoi",
         "servicios",
         "vivienda",
         "calle",
         "grados",
         "coropleta",
         "coloreado"
       ],
       elegida: nil,
       sesiones: sesiones,
       sesion: nil,
       presentes: [],
       rubros_catalogo: nil,
       herramienta: "punto",
       vista_ofrecida: nil,
       marcas: %{},
       url_params: [],
       reconstruida?: false,
       citando: nil,
       citas: [],
       cita_enlace: nil
     )
     |> MapoWeb.GuardarMapa.montar(&sincronizar_url/1)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket =
      socket
      |> cambiar_sesion(params["sesion"])
      |> abrir_capa_de_la_url(params["capa"])

    # La vista se reconstruye de la URL una sola vez, al conectar: los
    # cambios de después los escribe `sincronizar_url` y no hay que volver a
    # aplicarlos. El render estático no llega al hook.
    # Sin cuenta, abrir un enlace también cuenta contra el tope por IP: si no,
    # recargar uno con todos los acetatos saltaría el tope.
    if connected?(socket) and not socket.assigns.reconstruida? and
         (socket.assigns.cuenta? or Limite.consulta_anonima?(socket.assigns.ip)) do
      {:noreply,
       socket
       |> assign(reconstruida?: true, url_params: leidos(params))
       |> reconstruir(params)
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("elegir", %{"capa" => capa}, socket)
      when is_map_key(@capas, capa) or capa in ["marcas", "anadir"] do
    elegida = if socket.assigns.elegida == capa, do: nil, else: capa
    {:noreply, abrir_cinta(socket, elegida)}
  end

  def handle_event("anadir", %{"capa" => id}, socket) when is_binary(id),
    do: {:noreply, Anadir.anadir(socket, id, &abrir_cinta/2)}

  # Marcas, sesiones y la descarga son de quien tiene cuenta.
  def handle_event(evento, _params, %{assigns: %{cuenta?: false}} = socket)
      when evento in ~w(elegir_sesion lamina compartir_vista) or Marcas.evento_de_marca(evento),
      do: {:noreply, socket}

  def handle_event("elegir_sesion", %{"sesion" => id}, socket) do
    {:noreply, socket |> cambiar_sesion(vacio_para_nil(id)) |> sincronizar_url()}
  end

  # La cita se arma al pedirla: así la fecha de consulta y el enlace son los
  # de ese momento, y la fecha de carga de la tabla no se pide en cada capa.
  def handle_event("citar", %{"capa" => capa}, socket) when capa in @citables do
    if socket.assigns.citando == capa do
      {:noreply, assign(socket, citando: nil)}
    else
      a = socket.assigns
      enlace = Cita.enlace(ruta_mapa(params_url(%{a | elegida: capa})))

      {:noreply,
       assign(socket, citando: capa, citas: citas(a, capa, enlace), cita_enlace: enlace)}
    end
  end

  # Lo que el mapa completo (assets/js/lamina.js) no puede leer del plano ni de
  # las cintas: el lugar, cada fuente puesta con su versión, el enlace
  # permanente y el equipo de la sesión de marcas (docs/producto/mapa-completo.md).
  def handle_event("lamina", _params, socket) do
    a = socket.assigns
    enlace = Cita.enlace(ruta_mapa(params_url(a)))

    por_capa =
      for id <- activas(a), id in @citables, into: %{} do
        {id, a |> citas(id, enlace) |> Enum.reject(&is_nil/1) |> Enum.map(& &1.corta)}
      end
      |> TablaRiesgos.con_fuentes(a.riesgos_tabla)

    publicas = a |> activas() |> Enum.flat_map(&Map.get(por_capa, &1, []))

    propias =
      for ab <- a.abiertas, do: "Datos del equipo: #{ab.capa.nombre} (#{ab.capa.archivo})."

    {:reply,
     %{
       lugar: lugar(a),
       fecha: Cita.fecha_larga(Cita.hoy()),
       enlace: enlace,
       equipo: a.sesion && a.sesion.team.name,
       sesion: a.sesion && a.sesion.nombre,
       fuentes: Enum.uniq(publicas ++ propias),
       # La descarga de datos lleva las de cada acetato con su tabla.
       fuentes_por_capa: por_capa
     }, socket}
  end

  def handle_event("compartir_vista", _params, socket),
    do: {:noreply, Marcas.compartir(socket, ruta_mapa(params_url(socket.assigns)))}

  def handle_event(evento, params, socket) when Marcas.evento_de_marca(evento) do
    {:noreply, Marcas.evento(evento, params, socket)}
  end

  def handle_event("mover", %{"capa" => capa, "hacia" => hacia}, socket)
      when is_map_key(@capas, capa) and hacia in ["arriba", "abajo"] do
    a = socket.assigns
    orden = mover(a.orden, en_charola(a.orden, activas(a), a.elegida), capa, hacia)
    {:noreply, socket |> assign(orden: orden) |> actualizar_mesa()}
  end

  def handle_event("ordenar", %{"orden" => nuevo}, socket) when is_list(nuevo) do
    case reordenar(socket.assigns.orden, nuevo) do
      nil -> {:noreply, socket}
      orden -> {:noreply, socket |> assign(orden: orden) |> actualizar_mesa()}
    end
  end

  def handle_event("ordenar", _params, socket), do: {:noreply, socket}

  def handle_event("escala_propia:" <> _ = evento, params, socket),
    do: Despacho.evento(evento, params, socket)

  def handle_event(evento, params, socket) when is_map_key(@despacho, evento),
    do: Despacho.evento(evento, params, socket)

  # Un rubro o sector del menú llena el giro de la cinta abierta: el del área
  # por negocio o el de la meta. mapo_core reconoce el nombre (rubros.py).
  def handle_event("elegir_giro", %{"que" => que}, socket) do
    case nombre_rubro(socket.assigns.rubros_catalogo, que) do
      nil ->
        {:noreply, socket}

      nombre when socket.assigns.elegida == "meta" ->
        {:noreply, assign(socket, meta_giro: nombre)}

      nombre ->
        {:noreply,
         assign(socket, voronoi_form: to_form(%{"clase_actividad" => nombre}, as: "voronoi_capa"))}
    end
  end

  def handle_event("click_mapa", %{"lat" => lat, "lon" => lon}, socket)
      when is_number(lat) and is_number(lon) do
    cond do
      socket.assigns.meta_poniendo? ->
        {:noreply,
         socket
         |> assign(meta_poniendo?: false, meta_punto: {lat / 1, lon / 1})
         |> push_event("modo_isocrona", %{activo: false})}

      socket.assigns.isocrona_poniendo? ->
        minutos = minutos_validos(socket.assigns.isocrona_form[:minutos].value) || 10.0

        {:noreply,
         socket
         |> assign(isocrona_poniendo?: false)
         |> push_event("modo_isocrona", %{activo: false})
         |> calcular_isocrona(lat, lon, minutos)
         |> pintar_isocronas()
         |> sincronizar_url()}

      true ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_async(:cobertura, r, socket), do: {:noreply, Cobertura.recibir(socket, r)}

  def handle_async({tabla, que}, r, socket) when tabla in [:tabla_riesgos, :tabla_servicios],
    do: {:noreply, MapoWeb.MapaLive.Tablas.recibir(socket, tabla, que, r)}

  @impl true
  def handle_info({:zona_elegida, zona}, socket) do
    {:noreply, socket |> ubicar(zona) |> reaplicar_capas() |> sincronizar_url()}
  end

  def handle_info(mensaje, socket) when Marcas.mensaje_de_marca(mensaje),
    do: {:noreply, Marcas.mensaje(mensaje, socket)}

  # El tópico de la sesión lleva también quién la está viendo (aquí o en
  # /sesiones/:id): sus caras van en la cinta de "Tus marcas".
  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    case socket.assigns.sesion do
      nil -> {:noreply, socket}
      sesion -> {:noreply, assign(socket, presentes: presentes(socket, sesion))}
    end
  end

  # Cambia la sesión de "Tus marcas": deja el tópico de la anterior, se
  # suscribe a la nueva y le manda al hook sus marcas. Solo se aceptan
  # sesiones de los equipos de la persona: la lista `sesiones` es del mount,
  # así que la membresía se vuelve a revisar por si la sacaron del equipo.
  defp cambiar_sesion(socket, id) do
    previa = socket.assigns.sesion
    nueva = id && Enum.find(socket.assigns.sesiones, &(to_string(&1.id) == id))

    nueva =
      nueva && Teams.role_in_team(socket.assigns.current_scope, nueva.team_id) && nueva

    cond do
      previa && nueva && previa.id == nueva.id ->
        socket

      is_nil(previa) and is_nil(nueva) ->
        cond do
          is_nil(id) ->
            socket

          socket.assigns.cuenta? ->
            put_flash(socket, :error, "Esa sesión no es de tus equipos.")

          true ->
            put_flash(socket, :error, "Entra con tu cuenta para ver las marcas de tu equipo.")
        end

      true ->
        scope = socket.assigns.current_scope

        if previa && connected?(socket) do
          Sesiones.unsubscribe_sesion(previa.id)
          Presentes.salir(Sesiones.topico_sesion(previa.id), scope)
        end

        lapiz = nueva && Teams.lapiz_in_team(scope, nueva.team_id)

        if nueva && connected?(socket) do
          Sesiones.subscribe_sesion(nueva.id)
          Presentes.entrar(Sesiones.topico_sesion(nueva.id), scope, lapiz)
        end

        anotaciones = if nueva, do: Sesiones.list_anotaciones(nueva.id), else: []

        socket
        |> assign(sesion: nueva, presentes: if(nueva, do: presentes(socket, nueva), else: []))
        |> Marcas.poner(anotaciones)
        |> assign(elegida: if(nueva, do: "marcas", else: socket.assigns.elegida))
        |> push_event("marcas", %{
          anotaciones: Enum.map(anotaciones, &Anotacion.a_mapa/1),
          lapiz: lapiz
        })
        |> modo_marcas()
    end
  end

  # El catálogo de rubros del buscador, una sola vez, al abrir una cinta con giro.
  defp cargar_rubros(%{assigns: %{rubros_catalogo: nil, elegida: e}} = socket)
       when e in ~w(voronoi meta) do
    case MapoCore.buscador_catalogo() do
      {:ok, %{"sectores" => _} = catalogo} -> assign(socket, rubros_catalogo: catalogo)
      _ -> socket
    end
  end

  defp cargar_rubros(socket), do: socket

  defp nombre_rubro(nil, _que), do: nil

  defp nombre_rubro(catalogo, "sector:" <> clave) do
    Enum.find_value(catalogo["sectores"], &(&1["sector"] == clave && &1["nombre"]))
  end

  defp nombre_rubro(catalogo, "rubro:" <> clave) do
    catalogo["sectores"]
    |> Enum.flat_map(& &1["rubros"])
    |> Enum.find_value(&(&1["rubro"] == clave && &1["nombre"]))
  end

  defp nombre_rubro(_catalogo, _que), do: nil

  defp presentes(socket, sesion),
    do: Presentes.lista(Sesiones.topico_sesion(sesion.id), socket.assigns.current_scope.user.id)

  defp abrir_cinta(socket, elegida), do: socket |> preparar_cinta(elegida) |> sincronizar_url()

  defp preparar_cinta(socket, elegida),
    do:
      socket
      |> assign(elegida: elegida)
      |> cargar_catalogo_vivienda()
      |> cargar_rubros()
      |> modo_marcas()

  ## Poner cada acetato. Sirven igual al botón de la cinta y a la URL.

  ## Enlace permanente (docs/producto/citar.md).
  #
  # La URL dice lo que se ve: la zona, cada acetato público puesto con sus
  # opciones y la cinta abierta. Se escribe después de
  # cada cambio (sin agregar entradas al historial) y se lee una vez al
  # conectar. Al leerla, cada valor pasa por su catálogo cerrado; uno que no
  # está se ignora sin error. "Tus datos" y las marcas son del equipo: la
  # sesión va en la barra de direcciones (ya iba), nunca en el enlace de la cita.
  defp reconstruir(socket, params) do
    socket
    |> ubicar_de_url(params)
    |> coropleta_de_url(params)
    |> vivienda_de_url(params)
    |> voronoi_de_url(params["negocios"])
    |> then(&if(params["municipios"] == "1", do: poner_coloreado(&1), else: &1))
    |> then(&if(params["transporte"] == "1", do: poner_transporte(&1), else: &1))
    |> riesgos_de_url(params)
    |> TablaRiesgos.de_url(params)
    |> TablaServicios.de_url(params)
    |> servicios_de_url(params)
    |> grados_de_url(params["grado"])
    |> calle_de_url(params["calle"])
    |> edificios_de_url(params)
    |> isocrona_de_url(params["alcance"])
    |> meta_de_url(params)
    |> ver_de_url(params["ver"])
  end

  # La zona del enlace. Los de antes de la 29b traen `ent` y, quizá, `mun`.
  defp ubicar_de_url(socket, params) do
    clave =
      cond do
        is_binary(params["zona"]) ->
          params["zona"]

        is_binary(params["ent"]) and String.match?(params["ent"], ~r/^\d{2}$/) ->
          if is_binary(params["mun"]) and String.match?(params["mun"], ~r/^\d{3}$/),
            do: "mun:#{params["ent"]}#{params["mun"]}",
            else: "ent:#{params["ent"]}"

        true ->
          nil
      end

    case clave && MapoWeb.ZonaSelector.resolver(clave) do
      {:ok, zona} ->
        socket |> ubicar(zona) |> push_event("zona_elegida", %{geojson: zona["geojson"]})

      # Sin zona en el enlace, la que guardó quien abre.
      nil ->
        case MapoWeb.ZonaSelector.zona_inicial(socket.assigns.current_scope) do
          nil ->
            socket

          zona ->
            socket |> ubicar(zona) |> push_event("zona_elegida", %{geojson: zona["geojson"]})
        end

      {:error, _} ->
        socket
    end
  end

  # Las capas de antes de la 29b piden un estado y, si se puede, un municipio:
  # salen de la zona (su primer estado; su municipio si es uno solo). El
  # Voronoi usa la zona completa.
  defp ubicar(socket, zona) do
    ent = List.first(zona["estados"] || []) || ""

    mun =
      case zona do
        %{"tipo" => "estado"} -> ""
        %{"municipios" => [m]} -> m["cve_mun"]
        _ -> ""
      end

    socket
    |> assign(zona: zona, form: to_form(%{"cve_ent" => ent, "cve_mun" => mun}, as: "mapa"))
    |> Cobertura.pedir(zona)
  end

  # Con otra zona, las capas puestas que dependen de ella se vuelven a pedir: si
  # no, el plano seguiría con la zona de antes y el enlace ya diría la nueva.
  defp reaplicar_capas(socket) do
    a = socket.assigns

    giro = a.voronoi_form[:clase_actividad].value

    socket
    |> then(&if(a.coropleta_activa?, do: poner_coropleta(&1, a.coropleta_lectura), else: &1))
    |> then(&if(a.voronoi_activa?, do: poner_voronoi(&1, giro), else: &1))
    |> then(&if(a.transporte_activa?, do: poner_transporte(&1), else: &1))
    |> then(&if(a.riesgos_meta, do: poner_riesgos(&1, a.riesgos_form.params), else: &1))
    |> then(&if(a.servicios_meta, do: poner_servicios(&1, a.servicios_form.params), else: &1))
    |> then(&if(a.meta_resultado, do: poner_meta(&1, a.meta, false), else: &1))
    |> then(&if(a.coloreado_activa?, do: poner_coloreado(&1), else: &1))
    |> then(&if(a.grados_fuente, do: poner_grados(&1, a.grados_fuente), else: &1))
    |> then(&if(a.calle_indicador, do: poner_calle(&1, a.calle_indicador), else: &1))
    |> then(&if(a.calle_3d, do: poner_clima(&1), else: &1))
    |> then(&if(a.vivienda_activa?, do: poner_vivienda(&1, a.vivienda_form.params), else: &1))
    |> TablaRiesgos.consultar()
  end

  defp ver_de_url(socket, ver),
    do:
      if(ver in Map.keys(@capas) and ver != "propios",
        do: preparar_cinta(socket, ver),
        else: socket
      )
end
