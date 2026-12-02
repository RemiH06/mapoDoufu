import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/mapo start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :mapo, MapoWeb.Endpoint, server: true
end

config :mapo, MapoWeb.Endpoint, http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# Contacto de quien responde por los datos de esta instalación; sale en
# /privacidad. Sin él, el aviso dice que falta.
config :mapo, :contacto_privacidad, System.get_env("MAPO_CONTACTO")

# Quién administra la instalación (sesión 32): ve y atiende los reportes de datos
# en /reportes. Correos separados por coma; sin ninguno, la pantalla no existe.
# Test pone el suyo en config/test.exs.
if config_env() != :test do
  config :mapo,
         :administradores,
         System.get_env("MAPO_ADMINS", "")
         |> String.split(",", trim: true)
         |> Enum.map(&(&1 |> String.trim() |> String.downcase()))
end

# Misma variable que lee mapo_core. Con OSRM propio, /privacidad deja de
# decir que los puntos van al servidor público de demostración.
config :mapo, :osrm_propio, System.get_env("MAPO_OSRM_URL") not in [nil, ""]

# Aquí y no en config.exs: en un release, config.exs se evalúa al
# construir la imagen y la URL quedaría fija en la de la máquina que
# construyó. Test usa la suya (config/test.exs).
if config_env() != :test do
  config :mapo, :mapo_core_url, System.get_env("MAPO_CORE_URL", "http://localhost:8010")
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :mapo, MapoWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$",
        # Gettext translations
        ~r"priv/gettext/.*\.po$",
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/mapo_web/router\.ex$",
        ~r"lib/mapo_web/(controllers|live|components)/.*\.(ex|heex)$"
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :mapo, Mapo.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"
  # Puerto HTTPS con que se entra; distinto de 443 cuando la máquina
  # comparte nombre con otros servicios (docs/despliegue.md).
  port = String.to_integer(System.get_env("PHX_PORT") || "443")

  # Otros nombres con que se entra, además de PHX_HOST (la tailnet como
  # puerta trasera si falla Cloudflare): `https://<nombre>:<puerto>`
  # separados por coma. LiveView rechaza el WebSocket de cualquier otro.
  origenes_extra =
    (System.get_env("PHX_ORIGENES_EXTRA") || "")
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)

  config :mapo, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  # Passkeys ligadas a PHX_HOST (decisión de Remi: mapo.remlam.dev, no todo
  # remlam.dev). Cambiar el nombre deja inservibles las que ya existen. Por la
  # tailnet (PHX_ORIGENES_EXTRA) no sirven: se entra con contraseña o enlace.
  config :mapo, :passkeys,
    rp_id: host,
    origen: if(port == 443, do: "https://#{host}", else: "https://#{host}:#{port}")

  config :mapo, MapoWeb.Endpoint,
    url: [host: host, port: port, scheme: "https"],
    check_origin: ["https://#{host}:#{port}" | origenes_extra],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :mapo, MapoWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :mapo, MapoWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # Revisión diaria de fuentes (Mapo.Fuentes.Diario): solo en producción. El
  # resumen va a MAPO_AVISOS_CORREO o, sin ella, a quien responde por los datos.
  config :mapo, Mapo.Fuentes.Diario,
    activa: true,
    correo:
      Enum.find(
        [System.get_env("MAPO_AVISOS_CORREO"), System.get_env("MAPO_CONTACTO")],
        &(&1 not in [nil, ""])
      )

  # Correo real por AhaSend (API v2, con el Req de prod.exs) cuando hay
  # llave; sin ella se queda el Logger de prod.exs. La llave solo puede
  # enviar, y solo desde mail.mapo.remlam.dev.
  if (api_key = System.get_env("MAPO_AHASEND_API_KEY")) not in [nil, ""] do
    config :mapo, Mapo.Mailer,
      adapter: Swoosh.Adapters.AhaSend,
      api_key: api_key,
      account_id: System.fetch_env!("MAPO_AHASEND_ACCOUNT_ID")
  end
end
