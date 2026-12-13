defmodule Mapo.Mapas do
  @moduledoc """
  Mapas guardados (docs/producto/mapas-guardados.md). Son de quien los guarda y
  se pueden compartir con un equipo: el equipo los abre y los copia, pero solo
  quien los guardó los cambia, los renombra o los borra.

  Se guardan parámetros, no resultados: al abrir se calcula con los datos del día.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.Scope
  alias Mapo.Id
  alias Mapo.Mapas.Mapa
  alias Mapo.Repo
  alias Mapo.Teams
  alias Mapo.Teams.Membership

  @max_por_cuenta 200

  def max_por_cuenta, do: @max_por_cuenta

  @doc "Los propios y los que comparte alguien de sus equipos, del más reciente al más viejo."
  def listar(%Scope{} = scope) do
    Repo.all(
      from m in visibles(scope),
        order_by: [desc: m.updated_at, desc: m.id],
        preload: [:team, :user]
    )
  end

  @doc "Un mapa que el scope puede abrir, o `nil`: no se distingue «no existe» de «no es tuyo»."
  def obtener(%Scope{} = scope, id) do
    case Id.entero(id) do
      nil -> nil
      id -> Repo.one(from m in visibles(scope), where: m.id == ^id, preload: [:team, :user])
    end
  end

  def obtener(nil, _id), do: nil

  # Compartido vale mientras quien lo guardó siga en el equipo.
  defp visibles(%Scope{user: %{id: user_id}}) do
    compartidos =
      from mio in Membership,
        join: suyo in Membership,
        on: suyo.team_id == mio.team_id,
        where: mio.user_id == ^user_id,
        where: mio.team_id == parent_as(:mapa).team_id,
        where: suyo.user_id == parent_as(:mapa).user_id

    from m in Mapa, as: :mapa, where: m.user_id == ^user_id or exists(compartidos)
  end

  def mio?(%Scope{user: %{id: id}}, %Mapa{user_id: id}), do: true
  def mio?(_scope, _mapa), do: false

  @doc "Guarda uno nuevo. `attrs` con claves de texto."
  def crear(%Scope{} = scope, attrs) do
    if Repo.aggregate(from(m in Mapa, where: m.user_id == ^scope.user.id), :count) >=
         @max_por_cuenta do
      {:error, "Llegaste a #{@max_por_cuenta} mapas guardados. Borra alguno para guardar otro."}
    else
      %Mapa{user_id: scope.user.id}
      |> Mapa.changeset(con_equipo(scope, attrs))
      |> Repo.insert()
      |> con_asociados()
    end
  end

  def actualizar(%Scope{} = scope, %Mapa{} = mapa, attrs) do
    if mio?(scope, mapa) do
      mapa
      |> Mapa.changeset(scope |> con_equipo(attrs) |> Map.delete("origenes"))
      |> Repo.update()
      |> con_asociados()
    else
      {:error, "Solo quien lo guardó lo puede cambiar."}
    end
  end

  @doc "Una copia propia, sin compartir, que dice de cuál salió."
  def duplicar(%Scope{} = scope, %Mapa{} = mapa, nombre) do
    crear(scope, %{
      "nombre" => nombre,
      "vista" => mapa.vista,
      "params" => mapa.params,
      "versiones" => mapa.versiones,
      "origenes" => [origen(mapa)]
    })
  end

  @doc "Lo que una copia o un combinado recuerda de cada original."
  def origen(%Mapa{} = m) do
    %{
      "id" => m.id,
      "nombre" => m.nombre,
      "guardado" => DateTime.to_iso8601(m.updated_at)
    }
  end

  def borrar(%Scope{} = scope, %Mapa{} = mapa) do
    if mio?(scope, mapa),
      do: Repo.delete(mapa, stale_error_field: :id),
      else: {:error, "Solo quien lo guardó lo puede borrar."}
  end

  # Un equipo que no es suyo se ignora: no comparte.
  defp con_equipo(scope, %{"team_id" => team_id} = attrs) do
    team_id = Id.entero(team_id)
    suyo? = team_id && Teams.role_in_team(scope, team_id) != nil
    Map.put(attrs, "team_id", if(suyo?, do: team_id))
  end

  defp con_equipo(_scope, attrs), do: attrs

  defp con_asociados({:ok, mapa}), do: {:ok, Repo.preload(mapa, [:team, :user], force: true)}

  defp con_asociados({:error, changeset}) do
    {_campo, {mensaje, _}} = hd(changeset.errors)
    {:error, mensaje}
  end
end
