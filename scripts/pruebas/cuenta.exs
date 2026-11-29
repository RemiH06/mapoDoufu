# Cuenta confirmada con un equipo, para las capturas en mapo-pruebas (la base
# sale de producción sin cuentas). Si ya existe, le pone la clave de nuevo.
#
#   MAPO_CORREO=... MAPO_CLAVE=... bash scripts/pruebas/cuenta.sh
alias Mapo.{Accounts, Repo, Teams}
alias Mapo.Accounts.{Scope, User}

correo = System.fetch_env!("MAPO_CORREO")
clave = System.fetch_env!("MAPO_CLAVE")

user =
  Accounts.get_user_by_email(correo) ||
    (fn -> {:ok, u} = Accounts.register_user(%{email: correo}); u end).()

{:ok, {user, _}} = Accounts.update_user_password(user, %{password: clave})
user = if user.confirmed_at, do: user, else: user |> User.confirm_changeset() |> Repo.update!()

scope = Scope.for_user(user)
if Teams.list_teams(scope) == [], do: {:ok, _} = Teams.create_team(scope, %{name: "Pruebas"})

IO.puts("cuenta lista: #{correo}")
