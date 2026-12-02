defmodule MapoWeb.ReportesLiveTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures

  alias Mapo.Accounts.Scope
  alias Mapo.Reportes

  # El correo de config/test.exs.
  defp admin, do: user_fixture(%{email: "admin@mapo.test"})

  defp reporte(user, descripcion) do
    {:ok, r} =
      Reportes.crear(Scope.for_user(user), %{
        "fuente" => "DENUE",
        "zona" => "Guadalajara",
        "descripcion" => descripcion
      })

    r
  end

  test "solo quien administra entra; para los demás no existe", %{conn: conn} do
    otro = user_fixture()
    conn_otro = log_in_user(conn, otro)

    assert_raise Ecto.NoResultsError, fn -> live(conn_otro, ~p"/reportes") end
    refute Reportes.administra?(Scope.for_user(otro))
    assert {:error, :sin_permiso} = Reportes.cambiar_estado(Scope.for_user(otro), 1, "corregido")

    # El menú de cuenta solo se lo ofrece a quien administra.
    {:ok, _lv, html} = live(conn_otro, ~p"/teams")
    refute html =~ "Reportes de datos"
  end

  test "lista los reportes con su autor, filtra y cambia el estado", %{conn: conn} do
    quien = user_fixture()
    r1 = reporte(quien, "El conteo de farmacias no cuadra con lo que veo.")
    r2 = reporte(quien, "La colonia sale en el municipio de al lado.")
    Mapo.Repo.delete!(quien)

    {:ok, lv, html} = live(log_in_user(conn, admin()), ~p"/reportes")
    assert html =~ "Reportes de datos"
    assert html =~ "El conteo de farmacias no cuadra"
    assert html =~ "Cuenta borrada"
    assert html =~ "Nuevo (2)"

    html =
      lv |> form("#estado-#{r1.id}", %{reporte: r1.id, estado: "corregido"}) |> render_change()

    assert html =~ "Reporte marcado: Corregido."
    assert html =~ "Corregido (1)"

    lv |> element("a", "Nuevo (1)") |> render_click()
    assert_patch(lv, ~p"/reportes?estado=nuevo")
    assert has_element?(lv, "#reporte-#{r2.id}")
    refute has_element?(lv, "#reporte-#{r1.id}")

    # Un estado que no existe no se guarda.
    assert {:error, %Ecto.Changeset{}} =
             Reportes.cambiar_estado(Scope.for_user(admin_de(lv)), r2.id, "borrado")
  end

  test "quien reportó ve el estado en Datos y cuenta", %{conn: conn} do
    quien = user_fixture()
    r = reporte(quien, "El precio de oferta de esta AGEB es muy alto.")
    adm = admin()
    {:ok, _} = Reportes.cambiar_estado(Scope.for_user(adm), r.id, "revisando")

    {:ok, _lv, html} = live(log_in_user(conn, quien), ~p"/configuracion/datos")
    assert html =~ "En revisión"
  end

  defp admin_de(_lv), do: Mapo.Accounts.get_user_by_email("admin@mapo.test")
end
