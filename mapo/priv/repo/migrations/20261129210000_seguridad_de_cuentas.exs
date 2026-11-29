defmodule Mapo.Repo.Migrations.SeguridadDeCuentas do
  use Ecto.Migration

  # Sesión 29j: segundo factor (TOTP y códigos de recuperación), de dónde es
  # cada sesión abierta y el registro de actividad de cada cuenta
  # (docs/producto/configuracion.md, "Seguridad").
  def change do
    alter table(:users) do
      # El secreto va cifrado con la secret_key_base (Plug.Crypto).
      add :totp_secreto, :text
      add :totp_desde, :utc_datetime
      # El último paso de 30 s que se usó: el mismo código no sirve dos veces.
      add :totp_ultimo, :bigint
      # SHA-256 de cada código de recuperación que queda.
      add :codigos_recuperacion, {:array, :binary}, null: false, default: []
    end

    alter table(:users_tokens) do
      add :agente, :string, size: 300
      add :ip, :string, size: 64
    end

    create table(:eventos_cuenta) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :tipo, :string, null: false
      add :detalle, :map, null: false, default: %{}
      add :ip, :string, size: 64
      add :agente, :string, size: 300

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:eventos_cuenta, [:user_id, :inserted_at])
  end
end
