defmodule Mapo.MapasTest do
  use Mapo.DataCase, async: true

  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures

  alias Mapo.Mapas
  alias Mapo.Mapas.Versiones
  alias Mapo.Teams

  @attrs %{"nombre" => " Florerías ", "vista" => "mapa", "params" => %{"zona" => "mun:14120"}}

  defp con_equipo do
    dueno = user_scope_fixture()
    team = team_fixture(dueno)
    companera = user_scope_fixture()
    membresia = membership_fixture(%{team_id: team.id, user_id: companera.user.id})
    %{dueno: dueno, team: team, companera: companera, membresia: membresia}
  end

  defp compartido(%{dueno: dueno, team: team}) do
    {:ok, mapa} = Mapas.crear(dueno, Map.put(@attrs, "team_id", team.id))
    mapa
  end

  test "se guarda a nombre de la cuenta y solo ella lo ve" do
    scope = user_scope_fixture()
    {:ok, mapa} = Mapas.crear(scope, @attrs)

    assert mapa.nombre == "Florerías"
    assert Mapas.obtener(scope, mapa.id).id == mapa.id
    assert Mapas.obtener(user_scope_fixture(), mapa.id) == nil
    assert Mapas.obtener(nil, mapa.id) == nil
    assert Mapas.obtener(scope, "no") == nil
    assert Mapas.listar(user_scope_fixture()) == []
  end

  test "el equipo lo abre y lo copia, pero no lo cambia ni lo borra" do
    %{companera: companera} = c = con_equipo()
    mapa = compartido(c)

    assert [%{id: id}] = Mapas.listar(companera)
    assert id == mapa.id
    assert {:error, _} = Mapas.actualizar(companera, mapa, %{"nombre" => "Otro"})
    assert {:error, _} = Mapas.borrar(companera, mapa)

    {:ok, copia} = Mapas.duplicar(companera, mapa, "Mía")
    assert copia.user_id == companera.user.id
    assert copia.team_id == nil
    assert [%{"id" => ^id, "nombre" => "Florerías"}] = copia.origenes
  end

  test "quien sale del equipo deja de ver y de compartir" do
    %{dueno: dueno, companera: companera, membresia: m} = c = con_equipo()
    mapa = compartido(c)
    {:ok, suyo} = Mapas.crear(companera, Map.put(@attrs, "team_id", c.team.id))
    assert Mapas.obtener(dueno, suyo.id)

    Teams.delete_membership(m)

    assert Mapas.obtener(companera, mapa.id) == nil
    assert Mapas.obtener(dueno, suyo.id) == nil
    assert Mapas.obtener(companera, suyo.id)
  end

  test "un equipo ajeno no se puede usar para compartir" do
    ajeno = team_fixture(user_scope_fixture())
    {:ok, mapa} = Mapas.crear(user_scope_fixture(), Map.put(@attrs, "team_id", ajeno.id))
    assert mapa.team_id == nil
  end

  test "renombrar no toca el equipo si no se dice" do
    %{dueno: dueno, team: team} = c = con_equipo()
    {:ok, mapa} = Mapas.actualizar(dueno, compartido(c), %{"nombre" => "Nuevo"})
    assert mapa.team_id == team.id
    assert mapa.nombre == "Nuevo"
  end

  test "sin nombre, sin nada puesto o demasiado grande, se dice" do
    scope = user_scope_fixture()
    assert {:error, "Ponle un nombre."} = Mapas.crear(scope, %{@attrs | "nombre" => " "})
    assert {:error, "Todavía no hay" <> _} = Mapas.crear(scope, %{@attrs | "params" => %{}})

    grande = %{"ocultas" => String.duplicate("a", 100_001)}
    assert {:error, "Es demasiado" <> _} = Mapas.crear(scope, %{@attrs | "params" => grande})
    assert {:error, _} = Mapas.crear(scope, %{@attrs | "vista" => "otra"})
  end

  test "caben las 5,000 AGEB ocultas del tope" do
    ocultas = Enum.map_join(1..5000, ",", &String.pad_leading("#{&1}", 13, "0"))
    params = %{"ocultas" => ocultas}
    assert {:ok, _} = Mapas.crear(user_scope_fixture(), %{@attrs | "params" => params})
  end

  test "al borrar el equipo el mapa se queda; al borrar la cuenta se va" do
    %{dueno: dueno, team: team} = c = con_equipo()
    mapa = compartido(c)
    {:ok, _} = Teams.delete_team(dueno, team)
    assert Mapas.obtener(dueno, mapa.id).team_id == nil

    Repo.delete!(dueno.user)
    assert Repo.get(Mapo.Mapas.Mapa, mapa.id) == nil
  end

  test "las versiones dicen qué fuente se recargó" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      assert conn.query_params["cve_ent"] == "14"
      Req.Test.json(conn, %{"cargada" => "2026-12-01"})
    end)

    ahora = Versiones.de("buscador", %{"que" => "donde_poner", "zona" => "mun:14120"})
    assert ahora == %{"censo" => "2026-12-01", "denue" => "2026-12-01"}

    antes = %{ahora | "denue" => "2026-06-01"}
    assert Versiones.cambios(antes, ahora) == [{"DENUE", "2026-06-01", "2026-12-01"}]
    # Una fuente que no se había anotado no es un cambio.
    assert Versiones.cambios(%{}, ahora) == []
  end
end
