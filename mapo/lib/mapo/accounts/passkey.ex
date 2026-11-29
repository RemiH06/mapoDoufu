defmodule Mapo.Accounts.Passkey do
  @moduledoc "Una passkey de una cuenta (Mapo.Accounts.Passkeys)."

  use Ecto.Schema
  import Ecto.Changeset

  schema "passkeys" do
    field :credencial, :binary
    field :llave, :binary
    field :contador, :integer, default: 0
    field :nombre, :string
    field :transportes, {:array, :string}, default: []
    field :usada_en, :utc_datetime
    belongs_to :user, Mapo.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def nombre_changeset(passkey, attrs) do
    passkey
    |> cast(attrs, [:nombre])
    # Solo espacios ya llega como nil (cast); lo demás se recorta.
    |> update_change(:nombre, &(&1 && String.trim(&1)))
    |> validate_required([:nombre], message: "Ponle un nombre")
    |> validate_length(:nombre, max: 60, message: "Máximo 60 caracteres")
  end
end
