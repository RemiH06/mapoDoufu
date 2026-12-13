defmodule Mapo.Repo.Migrations.CreateMapas do
  use Ecto.Migration

  # Mapas guardados (sesión 59b, docs/producto/mapas-guardados.md): los parámetros
  # de una vista, no sus resultados. Son de la cuenta: se van con ella. Si se borra
  # el equipo con el que se compartió, el mapa se queda solo para su dueño.
  def change do
    create table(:mapas) do
      add :nombre, :string, null: false
      add :vista, :string, null: false
      add :params, :map, null: false, default: %{}
      add :versiones, :map, null: false, default: %{}
      add :origenes, {:array, :map}, null: false, default: []
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :team_id, references(:teams, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:mapas, [:user_id])
    create index(:mapas, [:team_id], where: "team_id IS NOT NULL")
  end
end
