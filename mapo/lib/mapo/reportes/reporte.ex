defmodule Mapo.Reportes.Reporte do
  @moduledoc "Un reporte de un dato que no cuadra (Mapo.Reportes)."

  use Ecto.Schema
  import Ecto.Changeset

  schema "reportes_datos" do
    field :fuente, :string
    field :zona, :string
    field :descripcion, :string
    field :estado, :string, default: "nuevo"
    belongs_to :user, Mapo.Accounts.User

    timestamps(type: :utc_datetime)
  end

  @estados ~w(nuevo revisando corregido descartado)

  @doc "Los estados de un reporte, en el orden en que se atienden."
  def estados, do: @estados

  @doc "Lo único que cambia quien administra: el estado."
  def estado_changeset(reporte, estado) do
    reporte
    |> change(estado: estado)
    |> validate_inclusion(:estado, @estados)
  end

  def changeset(reporte, attrs) do
    reporte
    |> cast(attrs, [:fuente, :zona, :descripcion])
    |> update_change(:descripcion, &String.trim/1)
    |> validate_required([:fuente, :descripcion], message: "hace falta")
    |> validate_length(:fuente, max: 120)
    |> validate_length(:zona, max: 200)
    |> validate_length(:descripcion, min: 10, max: 4000, message: "de 10 a 4,000 caracteres")
  end
end
