defmodule MapoWeb.FotoTest do
  @moduledoc "Foto de perfil (sesión 29): qué se acepta, quién la ve y dónde sale."
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures
  import Mapo.SesionesFixtures

  alias Mapo.Accounts.Foto

  # Lo mínimo que empieza como JPEG; el servidor no lo decodifica.
  @jpeg <<0xFF, 0xD8, 0xFF, 0xE0>> <> :binary.copy(<<0>>, 200)

  setup :register_and_log_in_user

  test "solo JPEG y de menos de 100 KB", %{scope: scope} do
    assert Foto.valida?(@jpeg)
    refute Foto.valida?("<svg onload=alert(1)>")
    refute Foto.valida?(<<0x89, "PNG", 0::size(800)>>)
    refute Foto.valida?(<<0xFF, 0xD8, 0xFF>> <> :binary.copy(<<0>>, 100_000))

    assert {:error, _} = Foto.guardar(scope.user.id, "no es imagen")
    assert {:ok, _} = Foto.guardar(scope.user.id, @jpeg)
    # Cambiarla reemplaza la de antes.
    assert {:ok, _} = Foto.guardar(scope.user.id, @jpeg <> "x")
    assert Foto.obtener(scope.user.id).imagen == @jpeg <> "x"
  end

  test "la ve quien comparte equipo; los demás, 404", %{conn: conn, scope: scope} do
    companera = user_fixture()
    extrana = user_fixture()
    team = team_fixture(scope)
    membership_fixture(team_id: team.id, user_id: companera.id)
    {:ok, _} = Foto.guardar(companera.id, @jpeg)
    {:ok, _} = Foto.guardar(extrana.id, @jpeg)

    conn = get(conn, ~p"/fotos/#{companera.id}")
    assert response(conn, 200) == @jpeg
    assert get_resp_header(conn, "content-type") == ["image/jpeg"]
    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]

    otra = build_conn() |> log_in_user(scope.user)
    assert response(get(otra, ~p"/fotos/#{extrana.id}"), 404) == ""
    assert response(get(otra, ~p"/fotos/abc"), 404) == ""
  end

  test "se sube desde la configuración y se quita", %{conn: conn, scope: scope} do
    {:ok, lv, _html} = live(conn, ~p"/configuracion/cuenta")
    assert has_element?(lv, ".foto-acciones", "Poner foto")

    foto =
      file_input(lv, "#foto_form", :foto, [
        %{name: "foto.jpg", content: @jpeg, type: "image/jpeg"}
      ])

    render_upload(foto, "foto.jpg")
    assert Foto.obtener(scope.user.id).imagen == @jpeg
    assert has_element?(lv, ".cara-grande img[src^='/fotos/#{scope.user.id}?v=']")

    lv |> element("button", "Quitar") |> render_click()
    assert Foto.obtener(scope.user.id) == nil
    assert has_element?(lv, ".foto-acciones", "Poner foto")
  end

  test "en la sesión salen las caras de quien más la está viendo", %{conn: conn, scope: scope} do
    companera = user_fixture()
    team = team_fixture(scope)
    membership_fixture(team_id: team.id, user_id: companera.id)
    sesion = sesion_fixture(scope, team)
    {:ok, _} = Foto.guardar(companera.id, @jpeg)

    {:ok, lv, _html} = live(conn, ~p"/sesiones/#{sesion}")
    assert has_element?(lv, ".presentes", "Nadie más")

    # Ella entra desde /mapa con la sesión elegida.
    {:ok, _otra, _} =
      build_conn() |> log_in_user(companera) |> live(~p"/mapa?sesion=#{sesion.id}")

    # La presencia llega por PubSub, un poco después.
    assert eventualmente(fn -> render(lv) =~ "/fotos/#{companera.id}?v=" end)
    assert has_element?(lv, ".caras .sr-only", companera.email)
  end

  defp eventualmente(f, intentos \\ 50) do
    cond do
      f.() -> true
      intentos == 0 -> false
      true -> Process.sleep(20) && eventualmente(f, intentos - 1)
    end
  end
end
