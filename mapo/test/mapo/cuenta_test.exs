defmodule Mapo.CuentaTest do
  # Borrar la cuenta, exportar sus datos, avisos por correo y reportes (29j).
  use Mapo.DataCase, async: false

  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures
  import Mapo.SesionesFixtures
  import Swoosh.TestAssertions

  alias Mapo.Accounts
  alias Mapo.Accounts.{Avisos, Baja, Exportar, Scope, Seguridad}
  alias Mapo.Reportes
  alias Mapo.Teams.{Membership, Team}

  defp scope(user), do: Scope.for_user(user)

  # user_fixture manda su correo de confirmación: se saca del buzón antes de probar.
  defp sin_correos do
    receive do
      {:email, _} -> sin_correos()
    after
      0 -> :ok
    end
  end

  describe "borrar la cuenta" do
    test "programar deja 30 días, otra vez no los mueve, y se cancela" do
      user = user_fixture()
      ahora = ~U[2026-11-29 12:00:00Z]

      {:ok, user} = Baja.programar(scope(user), ahora)
      assert user.eliminar_en == ~U[2026-12-29 12:00:00Z]
      {:ok, user} = Baja.programar(scope(user), DateTime.add(ahora, 5, :day))
      assert user.eliminar_en == ~U[2026-12-29 12:00:00Z]

      {:ok, user} = Baja.cancelar(scope(user))
      refute user.eliminar_en
    end

    test "qué pasa con sus equipos, y al vencer: se borra, el equipo solo se va y otro cambia de titular" do
      user = user_fixture()
      solo = team_fixture(scope(user), %{name: "Solo"})
      compartido = team_fixture(scope(user), %{name: "Compartido"})
      miembro = user_fixture()
      admin = user_fixture()
      membership_fixture(%{team_id: compartido.id, user_id: miembro.id, role: :member})
      membership_fixture(%{team_id: compartido.id, user_id: admin.id, role: :admin})

      ajeno = team_fixture(scope(miembro), %{name: "Ajeno"})
      membership_fixture(%{team_id: ajeno.id, user_id: user.id, role: :member})

      sesion = sesion_fixture(scope(user), compartido)

      {:ok, _} =
        Mapo.Sesiones.create_anotacion(scope(user), sesion, %{
          "texto" => "aquí",
          "lat" => 20.6,
          "lon" => -103.3
        })

      assert Baja.que_pasa(scope(user)) == %{
               se_borran: ["Solo"],
               cambian: [{"Compartido", admin.email}]
             }

      {:ok, _} = Baja.programar(scope(user), ~U[2026-01-01 00:00:00Z])
      assert Baja.borrar_vencidas(~U[2026-01-30 00:00:00Z]) == 0
      assert Baja.borrar_vencidas(~U[2026-02-01 00:00:00Z]) == 1

      refute Accounts.get_user(user.id)
      refute Repo.get(Team, solo.id)
      assert Repo.get(Team, ajeno.id)
      assert Repo.get_by!(Membership, team_id: compartido.id, user_id: admin.id).role == :owner
      assert Mapo.Sesiones.list_anotaciones(sesion.id) == []
    end
  end

  describe "exportar" do
    test "trae lo suyo y nunca el segundo factor ni la contraseña" do
      user = user_fixture() |> set_password()
      team = team_fixture(scope(user), %{name: "Equipo X"})
      sesion = sesion_fixture(scope(user), team, %{"nombre" => "Recorrido"})

      {:ok, _} =
        Mapo.Sesiones.create_anotacion(scope(user), sesion, %{
          "texto" => "aquí",
          "lat" => 20.6,
          "lon" => -103.3
        })

      secreto = Seguridad.nuevo_secreto()

      {:ok, user, _} =
        Seguridad.activar_totp(scope(user), secreto, NimbleTOTP.verification_code(secreto))

      datos = Exportar.datos(scope(user))
      json = Jason.encode!(datos)

      assert datos["cuenta"]["correo"] == user.email
      assert datos["cuenta"]["segundo_factor_activo"]
      assert [%{"equipo" => "Equipo X", "rol" => :owner}] = datos["equipos"]

      assert [%{"sesion" => "Recorrido", "texto" => "aquí", "geometria" => %{"type" => "Point"}}] =
               datos["marcas"]

      refute json =~ user.totp_secreto
      refute json =~ user.hashed_password

      assert %{marcas: 1, notas: 0, capas: 0, equipos: [%{nombre: "Equipo X", bytes: 0}]} =
               Exportar.resumen(scope(user))
    end
  end

  describe "avisos" do
    test "los de seguridad llegan siempre" do
      user = user_fixture()
      sin_correos()
      Seguridad.registrar(user, "contrasena", %{ip: "1.2.3.4", agente: "Firefox"})

      assert_email_sent(fn correo ->
        assert correo.to == [{"", user.email}]
        assert correo.subject =~ "contraseña"
        assert correo.text_body =~ "1.2.3.4"
      end)
    end

    test "entrada: no en la primera, sí desde un navegador nuevo, no desde uno conocido ni si se apagó" do
      user = user_fixture()
      sin_correos()

      Seguridad.registrar(user, "entrada", %{agente: "Firefox"})
      refute_email_sent()

      Seguridad.registrar(user, "entrada", %{agente: "Firefox"})
      refute_email_sent()

      Seguridad.registrar(user, "entrada", %{agente: "Chrome"})
      assert_email_sent(subject: "Entraron a tu cuenta desde un navegador nuevo")

      {:ok, _} = Accounts.update_preferencias(scope(user), %{"aviso_entrada" => "false"})
      Seguridad.registrar(user, "entrada", %{agente: "Safari"})
      refute_email_sent()
    end

    test "sesión nueva: solo a quien lo pidió y no a quien la abrió" do
      autor = user_fixture()
      quiere = user_fixture()
      no_quiere = user_fixture()
      team = team_fixture(scope(autor), %{name: "Mesa"})
      membership_fixture(%{team_id: team.id, user_id: quiere.id})
      membership_fixture(%{team_id: team.id, user_id: no_quiere.id})
      {:ok, _} = Accounts.update_preferencias(scope(quiere), %{"aviso_sesiones" => "true"})
      {:ok, _} = Accounts.update_preferencias(scope(autor), %{"aviso_sesiones" => "true"})
      sin_correos()

      sesion_fixture(scope(autor), team, %{"nombre" => "Ruta norte"})

      assert_email_sent(to: [{"", quiere.email}], subject: "Sesión nueva en Mesa")
      refute_email_sent()
    end

    test "un evento sin aviso no manda nada" do
      user = user_fixture()
      sin_correos()
      Avisos.de_seguridad(%Mapo.Accounts.Evento{tipo: "salida", user_id: user.id})
      refute_email_sent()
    end
  end

  describe "reportes" do
    test "se guarda, avisa al contacto y pide descripción" do
      Application.put_env(:mapo, :contacto_privacidad, "admin@example.com")
      on_exit(fn -> Application.delete_env(:mapo, :contacto_privacidad) end)
      user = user_fixture()
      sin_correos()

      assert {:error, %Ecto.Changeset{}} =
               Reportes.crear(scope(user), %{"fuente" => "DENUE", "descripcion" => "mal"})

      {:ok, r} =
        Reportes.crear(scope(user), %{
          "fuente" => "DENUE",
          "zona" => "14039",
          "descripcion" => "Este negocio cerró en 2023."
        })

      assert r.estado == "nuevo"
      assert_email_sent(to: [{"", "admin@example.com"}], subject: "Reporte de un dato: DENUE")
      assert [%{id: id}] = Reportes.list_del_usuario(scope(user))
      assert id == r.id
    end
  end
end
