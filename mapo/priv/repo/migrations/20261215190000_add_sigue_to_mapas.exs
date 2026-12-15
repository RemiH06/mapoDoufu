defmodule Mapo.Repo.Migrations.AddSigueToMapas do
  use Ecto.Migration

  # Mapas ligados (sesión 61, docs/producto/mapas-guardados.md). `sigue` es lo que el
  # mapa recuerda del original: qué partes no sigue y cómo estaban las demás la última
  # vez que se trajeron. Si el original se borra, se queda `sigue` sin `sigue_id`.
  def change do
    alter table(:mapas) do
      add :sigue_id, references(:mapas, on_delete: :nilify_all)
      add :sigue, :map
    end

    create index(:mapas, [:sigue_id], where: "sigue_id IS NOT NULL")
  end
end
