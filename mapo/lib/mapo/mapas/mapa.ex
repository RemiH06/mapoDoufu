defmodule Mapo.Mapas.Mapa do
  @moduledoc """
  Un mapa guardado: los parámetros de una vista (los de su enlace), cuándo se
  habían cargado sus fuentes y, si es copia o salió de otros, de cuáles
  (docs/producto/mapas-guardados.md). Uno ligado dice a cuál `sigue`: el nombre del
  original, las partes `propias` y `base`, cómo estaban las demás al traerlas
  (`MapoWeb.Mapas.Seguir`). Con `sigue` y sin `sigue_id`, el original se borró.
  """

  use Ecto.Schema
  import Ecto.Changeset

  # Las rutas de cada vista: `GuardarMapa.ruta/1` abre `/VISTA`.
  @vistas ~w(buscador mapa logistica logistica/juntos)
  # Caben las 5,000 AGEB ocultas del tope de las zonas candidatas.
  @max_bytes 100_000

  schema "mapas" do
    field :nombre, :string
    field :vista, :string
    field :params, :map, default: %{}
    field :versiones, :map, default: %{}
    field :origenes, {:array, :map}, default: []
    field :sigue, :map
    belongs_to :original, Mapo.Mapas.Mapa, foreign_key: :sigue_id
    belongs_to :user, Mapo.Accounts.User
    belongs_to :team, Mapo.Teams.Team

    timestamps(type: :utc_datetime)
  end

  def vistas, do: @vistas

  @doc false
  def changeset(mapa, attrs) do
    mapa
    |> cast(attrs, [:nombre, :vista, :params, :versiones, :origenes, :team_id])
    |> update_change(:nombre, &String.trim/1)
    |> validate_required([:nombre, :vista], message: "Ponle un nombre.")
    |> validate_length(:nombre, max: 120, message: "Hasta 120 letras.")
    |> validate_inclusion(:vista, @vistas)
    |> validar_params()
    |> foreign_key_constraint(:team_id)
  end

  # Con `validate_change` un mapa vacío pasaría: es el valor por omisión y no cuenta
  # como cambio.
  defp validar_params(changeset) do
    params = get_field(changeset, :params)
    texto? = Enum.all?(params, fn {k, v} -> is_binary(k) and is_binary(v) end)

    cond do
      params == %{} ->
        add_error(changeset, :params, "Todavía no hay nada que guardar.")

      not texto? ->
        add_error(changeset, :params, "Parámetros que no son texto.")

      byte_size(Jason.encode!(params)) > @max_bytes ->
        add_error(changeset, :params, "Es demasiado para un mapa.")

      true ->
        changeset
    end
  end
end
