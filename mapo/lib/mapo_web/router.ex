defmodule MapoWeb.Router do
  use MapoWeb, :router

  import MapoWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {MapoWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :cabeceras_seguras
    plug :ids_validos
    plug :fetch_current_scope_for_user
  end

  # Un `:id` de la ruta que no es un entero de `bigint` es 404 desde aquí: antes,
  # uno de 40 cifras tronaba (500) en la consulta de la pantalla (sesión 30b).
  defp ids_validos(conn, _opts) do
    if Enum.all?(conn.path_params, fn {k, v} ->
         not String.ends_with?(k, "id") or Mapo.Id.entero(v)
       end),
       do: conn,
       else: conn |> send_resp(404, "") |> halt()
  end

  # CSP que solo deja correr los scripts propios. El único en línea es el del
  # modo claro u oscuro del layout raíz, que lleva este nonce. `style-src`
  # necesita 'unsafe-inline': MapLibre y LiveView ponen `style` en elementos.
  # El mapa base, sus letras y su worker salen de Mapo mismo (`'self'`).
  defp cabeceras_seguras(conn, _opts) do
    nonce = 18 |> :crypto.strong_rand_bytes() |> Base.encode64()

    # Las tipografías también son de Mapo (`priv/static/fonts`).
    csp =
      "default-src 'self'; script-src 'self' 'nonce-#{nonce}'; " <>
        "style-src 'self' 'unsafe-inline'; font-src 'self'; " <>
        "img-src 'self' data: blob:; worker-src 'self'; " <>
        "connect-src 'self'; object-src 'none'; base-uri 'self'; " <>
        "form-action 'self'; frame-ancestors 'self'"

    conn
    |> assign(:csp_nonce, nonce)
    |> put_secure_browser_headers(%{"content-security-policy" => csp})
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", MapoWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/privacidad", PageController, :privacidad

    # Pantallas de una sola capa que ya vive en /mapa.
    get "/coropletas", PageController, :a_mapa
    get "/voronoi", PageController, :a_mapa
    get "/coloreado", PageController, :a_mapa
    # Vistas que pasaron a ser plantillas de /mapa: sus enlaces se traducen.
    get "/riesgos", PlantillaController, :riesgos
    get "/accesibilidad", PlantillaController, :accesibilidad
  end

  # Other scopes may use custom stacks.
  # scope "/api", MapoWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:mapo, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: MapoWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", MapoWeb do
    pipe_through [:browser, :require_authenticated_user]

    get "/capas/:id/raster.png", CapaController, :raster
    get "/capas/:id/cruce.csv", CapaController, :csv
    get "/configuracion/exportar", ExportarController, :show
    get "/fotos/:id", FotoController, :show
    post "/mapa/descarga", DescargaController, :create

    live_session :require_authenticated_user,
      on_mount: [{MapoWeb.UserAuth, :require_authenticated}] do
      live "/configuracion", ConfigLive.Index, :index
      live "/configuracion/:apartado", ConfigLive.Index, :index
      # La ruta de siempre: es la que llevan los correos de cambio ya mandados.
      live "/users/settings/confirm-email/:token", ConfigLive.Index, :confirm_email

      live "/teams", TeamLive.Index, :index
      live "/reportes", ReportesLive.Index, :index
      live "/teams/new", TeamLive.New, :new
      live "/teams/:id", TeamLive.Show, :show
      live "/teams/:id/datos", DatosLive.Index, :index
      live "/teams/:id/datos/:capa_id/cruce", DatosLive.Cruce, :index
      live "/teams/:id/datos/:capa_id/distancia", DatosLive.Distancia, :index
      live "/teams/:id/datos/:capa_id/raster", DatosLive.Raster, :index

      live "/sesiones/:id", SesionLive.Show, :show

      live "/buscador", BuscadorLive.Index, :index
      live "/perfil", PerfilLive.Index, :index
      live "/logistica", LogisticaLive.Index, :index
      live "/logistica/juntos", LogisticaLive.Juntos, :juntos
      live "/datos", InventarioLive.Index, :index
      live "/mapas", MapasLive.Index, :index
      live "/mapas/combinar", MapasLive.Combinar, :combinar
      live "/mapas/:id/seguir", MapasLive.Seguir, :seguir
    end

    post "/users/update-password", UserSessionController, :update_password
    get "/users/settings", PageController, :a_configuracion
  end

  scope "/", MapoWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{MapoWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new

      live "/invitaciones/:token", InvitacionLive.Show, :show

      # Se abre sin cuenta, con límites (docs/producto/mapa-sin-cuenta.md): sin
      # datos propios, marcas ni descargas, y con tope de consultas por IP.
      live "/mapa", MapaLive.Index, :index
    end

    post "/users/log-in", UserSessionController, :create
    get "/invitaciones/:token/entrar", InvitacionController, :entrar
    get "/users/segundo-paso", UserSessionController, :segundo_paso
    post "/users/segundo-paso", UserSessionController, :verificar
    get "/users/passkey/reto", UserSessionController, :reto_passkey
    post "/users/passkey", UserSessionController, :entrar_passkey
    delete "/users/log-out", UserSessionController, :delete
  end
end
