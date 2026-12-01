# Cuota del equipo con subidas simultáneas, con conexiones de verdad (el sandbox de
# Ecto comparte una sola y no lo demostraría). Llena un equipo desechable hasta 10 MB
# de la cuota y lanza 8 subidas de 6 MB a la vez: debe pasar una. Sin el candado de
# Capas.crear_capa pasaban 5 (sesión 30b). Corre en Pixilate, contra mapo-pruebas:
#
#   cp scripts/pruebas/carrera_cuota.exs mapo/carrera.exs   # mapo/ está montada en el contenedor
#   bash scripts/pruebas/dc.sh exec -T mapo mix run carrera.exs && rm mapo/carrera.exs
alias Mapo.{Accounts, Capas, Teams, Repo}
import Ecto.Query
for u <- Repo.all(from u in Mapo.Accounts.User, where: like(u.email, "carrera30b-%")) do
  Repo.delete_all(from t in Mapo.Teams.Team, join: m in assoc(t, :memberships), where: m.user_id == ^u.id)
  Repo.delete!(u)
end
alias Mapo.Accounts.Scope
correo = "carrera30b-#{System.unique_integer([:positive])}@mapo.test"
{:ok, user} = Accounts.register_user(%{email: correo, password: "carrera-30b-#{System.unique_integer()}"})
scope = Scope.for_user(user)
{:ok, team} = Teams.create_team(scope, %{name: "carrera 30b"})
base = %{archivo: "x.csv", tipo: "puntos", num_filas: 0, columnas: [], numericas: [], fechas: [], num_descartadas: 0}
mb = 1024 * 1024
{:ok, _} = Capas.crear_capa(scope, team.id, Map.merge(base, %{nombre: "relleno", tamano_bytes: Capas.max_bytes_equipo() - 10 * mb}), [])
# 8 subidas de 6 MB al mismo tiempo: solo cabe una.
resultados =
  1..8
  |> Enum.map(fn i -> Task.async(fn -> Capas.crear_capa(scope, team.id, Map.merge(base, %{nombre: "c#{i}", tamano_bytes: 6 * mb}), []) end) end)
  |> Enum.map(&Task.await(&1, 60_000))
IO.puts("pasaron: #{Enum.count(resultados, &match?({:ok, _}, &1))} de 8; uso: #{div(Capas.uso_equipo(team.id), mb)} MB de #{div(Capas.max_bytes_equipo(), mb)}")
Repo.delete!(team)
Repo.delete!(user)
