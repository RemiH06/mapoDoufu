defmodule Mapo.Repo.Migrations.AddPreferenciasToUsers do
  use Ecto.Migration

  # Sesión 29j: accesibilidad, formato de cifras y fechas y avisos de cada
  # cuenta (Mapo.Accounts.Preferencias). Lo que falta toma su valor por omisión.
  def change do
    alter table(:users) do
      add :preferencias, :map, null: false, default: %{}
    end
  end
end
