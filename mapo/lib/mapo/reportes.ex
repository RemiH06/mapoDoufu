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

  @doc """
  ¿Administra la instalación? Su correo está en `MAPO_ADMINS` (config
  `:administradores`). Solo con la cuenta confirmada: un alta sin confirmar con
  ese correo no entra.
  """
  def administra?(%Scope{user: %User{email: email, confirmed_at: %DateTime{}}}),
    do: String.downcase(email) in Application.get_env(:mapo, :administradores, [])

  def administra?(_scope), do: false

  @doc """
  Todos los reportes para quien administra, del más reciente al más viejo, con
  quién lo mandó (`nil` si la cuenta se borró). `estado` filtra; `nil`, todos.
  """
  def list_todos(%Scope{} = scope, estado \\ nil) do
    true = administra?(scope)

    from(r in Reporte, order_by: [desc: r.inserted_at, desc: r.id], preload: :user)
    |> then(&if(estado, do: where(&1, [r], r.estado == ^estado), else: &1))
    |> Repo.all()
  end

  @doc "Cuántos reportes hay en cada estado, para los filtros."
  def contar_por_estado(%Scope{} = scope) do
    true = administra?(scope)
    Repo.all(from r in Reporte, group_by: r.estado, select: {r.estado, count()}) |> Map.new()
  end

  @doc "Cambia el estado de un reporte. Solo quien administra."
  def cambiar_estado(%Scope{} = scope, id, estado) do
    with true <- administra?(scope),
         %Reporte{} = reporte <- Repo.get(Reporte, id) do
      reporte |> Reporte.estado_changeset(estado) |> Repo.update()
    else
      _ -> {:error, :sin_permiso}
    end
  end

  @doc "Los reportes de una cuenta, del más reciente al más viejo."
  def list_del_usuario(%Scope{user: %User{id: id}}) do
    Repo.all(
      from r in Reporte, where: r.user_id == ^id, order_by: [desc: r.inserted_at, desc: r.id]
    )
  end
end
