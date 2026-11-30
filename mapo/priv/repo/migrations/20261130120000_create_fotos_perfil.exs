defmodule Mapo.Repo.Migrations.CreateFotosPerfil do
  use Ecto.Migration

  def change do
    # La foto de perfil (sesión 29) va aparte de `users`: así no viaja con cada
    # consulta de la cuenta. Una por persona; se va con la cuenta.
    create table(:fotos_perfil, primary_key: false) do
      add :user_id, references(:users, on_delete: :delete_all), primary_key: true
      add :imagen, :binary, null: false

      timestamps(type: :utc_datetime)
    end
  end
end
