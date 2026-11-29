defmodule Mapo.Repo.Migrations.CreatePasskeys do
  use Ecto.Migration

  def change do
    # Identificador opaco de la cuenta para los autenticadores (el `user.id` de
    # WebAuthn): no lleva el id de la base ni el correo.
    alter table(:users) do
      add :passkey_handle, :binary
    end

    create unique_index(:users, [:passkey_handle])

    create table(:passkeys) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :credencial, :binary, null: false
      # La llave pública (COSE) tal como la entrega wax_, en term_to_binary.
      add :llave, :binary, null: false
      add :contador, :bigint, null: false, default: 0
      add :nombre, :string, null: false
      add :transportes, {:array, :string}, null: false, default: []
      add :usada_en, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:passkeys, [:credencial])
    create index(:passkeys, [:user_id])
  end
end
