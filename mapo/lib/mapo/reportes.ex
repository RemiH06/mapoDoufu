defmodule Mapo.Reportes do
  @moduledoc """
  Reportes de un dato que no cuadra (sesión 29j): qué fuente, en qué zona y qué
  se ve mal. Se guardan para quien administra la instalación y, si hay
  contacto (`MAPO_CONTACTO`), le llega un correo. Diez al día por cuenta.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.{Scope, User}
  alias Mapo.Limite
  alias Mapo.Repo
  alias Mapo.Reportes.Reporte

  @max_dia 10

  def change(attrs \\ %{}), do: Reporte.changeset(%Reporte{}, attrs)

  @doc "Guarda el reporte y avisa al contacto. `{:error, :limite}` pasados los diez del día."
  def crear(%Scope{user: %User{} = user}, attrs) do
    changeset = Reporte.changeset(%Reporte{user_id: user.id}, attrs)

    cond do
      not changeset.valid? ->
        {:error, %{changeset | action: :insert}}

      not Limite.permitir?({:reporte, user.id}, @max_dia, 24 * 3600) ->
        {:error, :limite}

      true ->
        with {:ok, reporte} <- Repo.insert(changeset) do
          Mapo.Accounts.Avisos.reporte_nuevo(reporte, user)
          {:ok, reporte}
        end
    end
  end

  @doc "Los reportes de una cuenta, del más reciente al más viejo."
  def list_del_usuario(%Scope{user: %User{id: id}}) do
    Repo.all(
      from r in Reporte, where: r.user_id == ^id, order_by: [desc: r.inserted_at, desc: r.id]
    )
  end
end
