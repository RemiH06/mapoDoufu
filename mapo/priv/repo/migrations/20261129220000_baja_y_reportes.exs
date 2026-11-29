defmodule Mapo.Repo.Migrations.BajaYReportes do
  use Ecto.Migration

  # Sesión 29j: borrar la cuenta con 30 días de gracia (users.eliminar_en) y los
  # reportes de un dato que no cuadra (docs/producto/configuracion.md).
  def change do
    alter table(:users) do
      add :eliminar_en, :utc_datetime
    end

    create index(:users, [:eliminar_en], where: "eliminar_en IS NOT NULL")

    create table(:reportes_datos) do
      # Si la cuenta se borra, el reporte se queda sin autor.
      add :user_id, references(:users, on_delete: :nilify_all)
      add :fuente, :string, null: false
      add :zona, :string
      add :descripcion, :text, null: false
      add :estado, :string, null: false, default: "nuevo"

      timestamps(type: :utc_datetime)
    end

    create index(:reportes_datos, [:estado, :inserted_at])
  end
end
