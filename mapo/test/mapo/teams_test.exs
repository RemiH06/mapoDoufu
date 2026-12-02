defmodule Mapo.TeamsTest do
  use Mapo.DataCase

  alias Mapo.Teams

  describe "teams" do
    alias Mapo.Teams.Team

    import Mapo.AccountsFixtures, only: [user_scope_fixture: 0]
    import Mapo.TeamsFixtures

    @invalid_attrs %{name: nil}

    test "list_teams/1 returns only teams the scoped user belongs to" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      team = team_fixture(scope)
      other_team = team_fixture(other_scope)
      assert Teams.list_teams(scope) == [team]
      assert Teams.list_teams(other_scope) == [other_team]
    end

    test "get_team!/2 returns the team with given id" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      other_scope = user_scope_fixture()
      assert Teams.get_team!(scope, team.id) == team
      assert_raise Ecto.NoResultsError, fn -> Teams.get_team!(other_scope, team.id) end
    end

    test "create_team/2 with valid data creates a team and makes the scoped user its owner" do
      valid_attrs = %{name: "some name"}
      scope = user_scope_fixture()

      assert {:ok, %Team{} = team} = Teams.create_team(scope, valid_attrs)
      assert team.name == "some name"
      assert Teams.role_in_team(scope, team.id) == :owner
    end

    test "create_team/2 with invalid data returns error changeset" do
      scope = user_scope_fixture()
      assert {:error, %Ecto.Changeset{}} = Teams.create_team(scope, @invalid_attrs)
    end

    test "update_team/3 with valid data updates the team" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      update_attrs = %{name: "some updated name"}

      assert {:ok, %Team{} = team} = Teams.update_team(scope, team, update_attrs)
      assert team.name == "some updated name"
    end

    test "update_team/3 with a scope that is not a member raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      team = team_fixture(scope)

      assert_raise MatchError, fn ->
        Teams.update_team(other_scope, team, %{})
      end
    end

    test "update_team/3 with invalid data returns error changeset" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      assert {:error, %Ecto.Changeset{}} = Teams.update_team(scope, team, @invalid_attrs)
      assert team == Teams.get_team!(scope, team.id)
    end

    test "delete_team/2 deletes the team" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      assert {:ok, %Team{}} = Teams.delete_team(scope, team)
      assert_raise Ecto.NoResultsError, fn -> Teams.get_team!(scope, team.id) end
    end

    test "delete_team/2 with a scope that is not owner raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      team = team_fixture(scope)
      assert_raise MatchError, fn -> Teams.delete_team(other_scope, team) end
    end

    test "change_team/2 returns a team changeset" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      assert %Ecto.Changeset{} = Teams.change_team(scope, team)
    end
  end

  describe "team_memberships" do
    alias Mapo.Teams.Membership

    import Mapo.AccountsFixtures, only: [user_scope_fixture: 0, user_fixture: 0]
    import Mapo.TeamsFixtures

    @invalid_attrs %{role: nil, team_id: nil, user_id: nil}

    test "list_team_memberships/0 returns all team_memberships" do
      membership = membership_fixture()
      assert Teams.list_team_memberships() |> Enum.map(& &1.id) |> Enum.member?(membership.id)
    end

    test "get_membership!/1 returns the membership with given id" do
      membership = membership_fixture()
      assert Teams.get_membership!(membership.id) == membership
    end

    test "create_membership/1 with valid data creates a membership" do
      team = team_fixture(user_scope_fixture())
      user = user_fixture()
      valid_attrs = %{role: :owner, team_id: team.id, user_id: user.id}

      assert {:ok, %Membership{} = membership} = Teams.create_membership(valid_attrs)
      assert membership.role == :owner
    end

    test "each new member takes the least used pencil of the team" do
      # quien crea el equipo toma el 1
      team = team_fixture(user_scope_fixture())
      nueva = fn -> membership_fixture(%{team_id: team.id}) end

      membresias = for _ <- 2..6, do: nueva.()
      assert Enum.map(membresias, & &1.lapiz) == [2, 3, 4, 5, 6]

      # con los seis ocupados se repite; el que se desocupa vuelve a usarse
      assert nueva.().lapiz == 1
      Teams.delete_membership(Enum.at(membresias, 1))
      assert nueva.().lapiz == 3
    end

    test "create_membership/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Teams.create_membership(@invalid_attrs)
    end

    test "create_membership/1 twice for the same team/user violates the unique constraint" do
      team = team_fixture(user_scope_fixture())
      user = user_fixture()
      attrs = %{role: :member, team_id: team.id, user_id: user.id}

      assert {:ok, %Membership{}} = Teams.create_membership(attrs)
      assert {:error, changeset} = Teams.create_membership(attrs)
      assert "has already been taken" in errors_on(changeset).team_id
    end

    test "update_membership/2 with valid data updates the membership" do
      membership = membership_fixture()
      update_attrs = %{role: :admin}

      assert {:ok, %Membership{} = membership} = Teams.update_membership(membership, update_attrs)
      assert membership.role == :admin
    end

    test "update_membership/2 with invalid data returns error changeset" do
      membership = membership_fixture()
      assert {:error, %Ecto.Changeset{}} = Teams.update_membership(membership, @invalid_attrs)
      assert membership == Teams.get_membership!(membership.id)
    end

    test "delete_membership/1 deletes the membership" do
      membership = membership_fixture()
      assert {:ok, %Membership{}} = Teams.delete_membership(membership)
      assert_raise Ecto.NoResultsError, fn -> Teams.get_membership!(membership.id) end
    end

    test "change_membership/1 returns a membership changeset" do
      membership = membership_fixture()
      assert %Ecto.Changeset{} = Teams.change_membership(membership)
    end

    test "un admin quita miembros y se sale él, pero no quita a otro admin ni al titular" do
      titular = user_scope_fixture()
      team = team_fixture(titular)
      admin = membership_fixture(team_id: team.id, role: :admin)
      otro_admin = membership_fixture(team_id: team.id, role: :admin)
      miembro = membership_fixture(team_id: team.id)
      [del_titular] = Enum.filter(Teams.list_team_memberships(team.id), &(&1.role == :owner))
      scope_admin = Mapo.Accounts.Scope.for_user(Mapo.Accounts.get_user!(admin.user_id))

      assert {:error, :sin_permiso} = Teams.remove_member(scope_admin, team, otro_admin)
      assert {:error, :sin_permiso} = Teams.remove_member(scope_admin, team, del_titular)
      assert {:ok, _} = Teams.remove_member(scope_admin, team, miembro)
      assert {:ok, _} = Teams.remove_member(scope_admin, team, admin)
      assert {:ok, _} = Teams.remove_member(titular, team, otro_admin)
    end

    test "cambiar_rol/4: solo un titular, y el equipo nunca se queda sin titular" do
      titular = user_scope_fixture()
      team = team_fixture(titular)
      [propia] = Teams.list_team_memberships(team.id)
      admin = membership_fixture(team_id: team.id, role: :admin)
      miembro = membership_fixture(team_id: team.id)
      scope_admin = Mapo.Accounts.Scope.for_user(Mapo.Accounts.get_user!(admin.user_id))

      assert {:error, :sin_permiso} = Teams.cambiar_rol(scope_admin, team, miembro, :admin)
      assert {:error, :last_owner} = Teams.cambiar_rol(titular, team, propia, :member)

      assert {:ok, %{role: :admin}} = Teams.cambiar_rol(titular, team, miembro, :admin)
      assert {:ok, %{role: :owner}} = Teams.cambiar_rol(titular, team, admin, :owner)
      # Con otro titular ya puede bajarse a sí mismo; y ya no cambia roles.
      assert {:ok, %{role: :member}} = Teams.cambiar_rol(titular, team, propia, :member)
      assert {:error, :sin_permiso} = Teams.cambiar_rol(titular, team, miembro, :member)

      # Una membresía de otro equipo no se toca desde este.
      otro = team_fixture(user_scope_fixture())
      [de_otro] = Teams.list_team_memberships(otro.id)
      assert {:error, :sin_permiso} = Teams.cambiar_rol(scope_admin, team, de_otro, :member)
    end
  end

  describe "invitaciones" do
    alias Mapo.Teams.Invitacion

    import Mapo.AccountsFixtures, only: [user_scope_fixture: 0, user_fixture: 1]
    import Mapo.TeamsFixtures

    test "invitar_por_correo/5 creates a pending invitacion and emails the invite url" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      test_pid = self()

      assert {:ok, %Invitacion{} = invitacion} =
               Teams.invitar_por_correo(scope, team, "nadie@example.com", :member, fn token ->
                 send(test_pid, {:invite_url, token})
                 "http://localhost/invitaciones/#{token}"
               end)

      assert invitacion.email == "nadie@example.com"
      assert invitacion.estado == :pendiente
      assert_received {:invite_url, token}
      assert token == invitacion.token_claro
      # En la base solo queda el hash: un respaldo filtrado no da enlaces.
      guardada = Mapo.Repo.get!(Invitacion, invitacion.id)
      assert guardada.token != token
      refute guardada.token =~ token
    end

    test "reinvitar al mismo correo no duplica y el enlace anterior deja de servir" do
      scope = user_scope_fixture()
      team = team_fixture(scope)

      {:ok, first} =
        Teams.invitar_por_correo(scope, team, "nadie@example.com", :member, &"/#{&1}")

      {:ok, second} =
        Teams.invitar_por_correo(scope, team, "nadie@example.com", :admin, &"/#{&1}")

      assert first.id == second.id
      assert second.role == :admin
      assert Teams.list_invitaciones_pendientes(scope, team) |> length() == 1
      assert Teams.get_invitacion_por_token(first.token_claro) == nil
      assert Teams.get_invitacion_por_token(second.token_claro).id == second.id
    end

    test "una invitacion pendiente caduca a los 7 dias del ultimo envio" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      invitacion = invitacion_fixture(scope, team)

      hace_8_dias = DateTime.add(DateTime.utc_now(:second), -8, :day)

      Mapo.Repo.update_all(from(i in Invitacion, where: i.id == ^invitacion.id),
        set: [updated_at: hace_8_dias]
      )

      assert Teams.get_invitacion_por_token(invitacion.token_claro) == nil
    end

    test "invitar_por_correo/5 with a scope that is not owner/admin raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      team = team_fixture(scope)

      assert_raise MatchError, fn ->
        Teams.invitar_por_correo(other_scope, team, "nadie@example.com", :member, &"/#{&1}")
      end
    end

    test "get_invitacion_por_token/1 returns the invitacion with its team preloaded" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      invitacion = invitacion_fixture(scope, team)

      found = Teams.get_invitacion_por_token(invitacion.token_claro)
      assert found.id == invitacion.id
      assert found.team.id == team.id
    end

    test "get_invitacion_por_token/1 returns nil for an unknown token" do
      assert Teams.get_invitacion_por_token("no-existe") == nil
    end

    test "aceptar_invitacion/2 creates a membership and marks the invitacion as aceptada" do
      owner_scope = user_scope_fixture()
      team = team_fixture(owner_scope)
      invitado = user_fixture(%{email: "invitado@example.com"})
      invitado_scope = Mapo.Accounts.Scope.for_user(invitado)

      invitacion = invitacion_fixture(owner_scope, team, %{email: "invitado@example.com"})

      assert {:ok, aceptada} = Teams.aceptar_invitacion(invitado_scope, invitacion)
      assert aceptada.estado == :aceptada
      assert Teams.role_in_team(invitado_scope, team.id) == :member
    end

    test "aceptar_invitacion/2 with a mismatched email raises" do
      owner_scope = user_scope_fixture()
      team = team_fixture(owner_scope)
      otro_scope = user_scope_fixture()

      invitacion = invitacion_fixture(owner_scope, team, %{email: "alguien@example.com"})

      assert_raise MatchError, fn ->
        Teams.aceptar_invitacion(otro_scope, invitacion)
      end
    end

    test "list_invitaciones_pendientes/2 lists only pending invitaciones for the team" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      invitacion_fixture(scope, team, %{email: "a@example.com"})
      invitacion_fixture(scope, team, %{email: "b@example.com"})

      assert Teams.list_invitaciones_pendientes(scope, team) |> length() == 2
    end

    test "cancelar_invitacion/2 deletes a pending invitacion" do
      scope = user_scope_fixture()
      team = team_fixture(scope)
      invitacion = invitacion_fixture(scope, team)

      assert {:ok, %Invitacion{}} = Teams.cancelar_invitacion(scope, invitacion)
      assert Teams.list_invitaciones_pendientes(scope, team) == []
    end

    test "cancelar_invitacion/2 with a scope that is not owner/admin raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      team = team_fixture(scope)
      invitacion = invitacion_fixture(scope, team)

      assert_raise MatchError, fn ->
        Teams.cancelar_invitacion(other_scope, invitacion)
      end
    end
  end
end
