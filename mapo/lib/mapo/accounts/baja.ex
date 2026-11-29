defmodule Mapo.Accounts.Baja do
  @moduledoc """
  Borrar una cuenta con 30 días de gracia (sesión 29j, decisión de Remi).

  Pedirlo deja `eliminar_en` a 30 días; mientras tanto la cuenta funciona igual,
  con un aviso arriba en cada página, y se puede cancelar. Al vencer,
  Mapo.Limpieza la borra:

  - Se van la cuenta, sus sesiones, su registro de actividad, sus marcas, sus notas
    y su lugar en cada equipo (las llaves foráneas borran en cascada).
  - Las capas de datos que subió se quedan con su equipo, sin autor.
  - Un equipo donde era la única persona se borra completo, con sus sesiones y datos.
  - Un equipo donde era la única titular pasa a la persona admin más antigua o, si no
    hay, al miembro más antiguo. `que_pasa/1` lo dice antes de pedirlo.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.{Scope, User}
  alias Mapo.Repo
  alias Mapo.Teams.{Membership, Team}

  @dias 30

  def dias, do: @dias

  @doc "Programa el borrado. Si ya estaba programado, deja la fecha que tenía."
  def programar(scope, ahora \\ DateTime.utc_now(:second))

  def programar(%Scope{user: %User{eliminar_en: nil} = user}, ahora) do
    user |> Ecto.Changeset.change(eliminar_en: DateTime.add(ahora, @dias, :day)) |> Repo.update()
  end

  def programar(%Scope{user: %User{} = user}, _ahora), do: {:ok, user}

  @doc "Cancela el borrado."
  def cancelar(%Scope{user: %User{} = user}) do
    user |> Ecto.Changeset.change(eliminar_en: nil) |> Repo.update()
  end

  @doc """
  Qué pasaría con sus equipos si la cuenta se borrara hoy:
  `%{se_borran: [nombre], cambian: [{nombre, correo de quien queda}]}`.
  """
  def que_pasa(%Scope{user: %User{id: id}}) do
    Enum.reduce(equipos(id), %{se_borran: [], cambian: []}, fn {team, miembros}, acc ->
      case destino(id, miembros) do
        :borrar -> %{acc | se_borran: acc.se_borran ++ [team.name]}
        {:titular, m} -> %{acc | cambian: acc.cambian ++ [{team.name, m.user.email}]}
        :nada -> acc
      end
    end)
  end

  @doc "Borra las cuentas cuyo plazo ya venció. Regresa cuántas."
  def borrar_vencidas(ahora \\ DateTime.utc_now()) do
    from(u in User, where: not is_nil(u.eliminar_en) and u.eliminar_en <= ^ahora)
    |> Repo.all()
    |> Enum.count(&match?({:ok, _}, borrar(&1)))
  end

  @doc "Borra la cuenta ya (lo que hace la limpieza al vencer el plazo)."
  def borrar(%User{id: id} = user) do
    Repo.transact(fn ->
      for {team, miembros} <- equipos(id) do
        case destino(id, miembros) do
          :borrar -> Repo.delete!(team)
          {:titular, m} -> m |> Ecto.Changeset.change(role: :owner) |> Repo.update!()
          :nada -> :ok
        end
      end

      Repo.delete(user)
    end)
  end

  # Sus equipos, cada uno con todas sus membresías (más antigua primero).
  defp equipos(user_id) do
    ids = from(m in Membership, where: m.user_id == ^user_id, select: m.team_id)

    from(t in Team, where: t.id in subquery(ids), order_by: t.name)
    |> Repo.all()
    |> Enum.map(fn team ->
      miembros =
        Repo.all(
          from m in Membership,
            where: m.team_id == ^team.id,
            order_by: [asc: m.inserted_at, asc: m.id],
            preload: :user
        )

      {team, miembros}
    end)
  end

  defp destino(user_id, miembros) do
    {suyas, otras} = Enum.split_with(miembros, &(&1.user_id == user_id))

    cond do
      otras == [] ->
        :borrar

      Enum.any?(otras, &(&1.role == :owner)) or not Enum.any?(suyas, &(&1.role == :owner)) ->
        :nada

      admin = Enum.find(otras, &(&1.role == :admin)) ->
        {:titular, admin}

      true ->
        {:titular, hd(otras)}
    end
  end
end
