# render_async y assert_receive esperan esto; los 100 ms por defecto fallaban
# a veces con la máquina cargada, sobre el montaje lento de Docker.
#
# Cuatro pruebas a la vez, no una por núcleo: en Pixilate las pruebas comparten la VM
# de WSL con producción, y con doce a la vez la VM se trabó el 2026-12-02. MAX_CASES
# lo cambia en otra máquina.
ExUnit.start(
  assert_receive_timeout: 1000,
  max_cases: String.to_integer(System.get_env("MAX_CASES", "4"))
)

Ecto.Adapters.SQL.Sandbox.mode(Mapo.Repo, :manual)
