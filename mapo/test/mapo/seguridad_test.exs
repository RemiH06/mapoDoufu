defmodule Mapo.SeguridadTest do
  use Mapo.DataCase, async: true

  import Mapo.AccountsFixtures

  alias Mapo.Accounts
  alias Mapo.Accounts.{Evento, Scope, Seguridad}

  # Un instante fijo al inicio de un periodo de 30 s.
  @t 1_795_000_020

  defp codigo(secreto, t), do: NimbleTOTP.verification_code(secreto, time: t)

  defp con_totp do
    user = user_fixture()
    secreto = Seguridad.nuevo_secreto()

    {:ok, user, codigos} =
      Seguridad.activar_totp(Scope.for_user(user), secreto, codigo(secreto, @t), @t)

    %{user: user, secreto: secreto, codigos: codigos}
  end

  describe "activar" do
    test "con el código de la app: guarda el secreto cifrado y diez códigos" do
      %{user: user, secreto: secreto, codigos: codigos} = con_totp()

      assert Seguridad.totp_activo?(user)
      refute user.totp_secreto =~ Base.encode32(secreto, padding: false)
      assert length(codigos) == 10
      assert Enum.all?(codigos, &(&1 =~ ~r/^[a-z2-7]{5}-[a-z2-7]{5}$/))
      assert length(Accounts.get_user!(user.id).codigos_recuperacion) == 10
    end

    test "con un código equivocado, no" do
      user = user_fixture()
      secreto = Seguridad.nuevo_secreto()

      assert {:error, :codigo} =
               Seguridad.activar_totp(Scope.for_user(user), secreto, "000000", @t)

      refute Seguridad.totp_activo?(Accounts.get_user!(user.id))
    end
  end

  describe "verificar" do
    test "el código vigente sirve una vez; el del periodo anterior también, el de antes no" do
      %{user: user, secreto: secreto} = con_totp()
      user = Accounts.get_user!(user.id)

      # El del activado ya se gastó.
      assert {:error, :codigo} = Seguridad.verificar(user, codigo(secreto, @t), @t + 5)

      siguiente = @t + 30

      assert {:ok, user, :totp} =
               Seguridad.verificar(user, codigo(secreto, siguiente), siguiente + 40)

      assert {:error, :codigo} =
               Seguridad.verificar(
                 Accounts.get_user!(user.id),
                 codigo(secreto, siguiente),
                 siguiente + 40
               )

      lejos = @t + 300
      assert {:error, :codigo} = Seguridad.verificar(user, codigo(secreto, lejos - 60), lejos)
    end

    test "un código de recuperación sirve una sola vez, con mayúsculas o espacios" do
      %{user: user, codigos: [c | _]} = con_totp()
      user = Accounts.get_user!(user.id)
      escrito = c |> String.upcase() |> String.replace("-", " ")

      assert {:ok, user, :recuperacion} = Seguridad.verificar(user, escrito, @t)
      assert length(user.codigos_recuperacion) == 9
      assert {:error, :codigo} = Seguridad.verificar(Accounts.get_user!(user.id), c, @t)
    end

    test "sin segundo factor no hay código que sirva" do
      assert {:error, :codigo} = Seguridad.verificar(user_fixture(), "123456")
    end
  end

  test "desactivar pide un código y borra todo" do
    %{user: user, codigos: [c | _]} = con_totp()
    scope = Scope.for_user(Accounts.get_user!(user.id))

    assert {:error, :codigo} = Seguridad.desactivar_totp(scope, "nada")
    assert {:ok, user} = Seguridad.desactivar_totp(scope, c)
    refute Seguridad.totp_activo?(user)
    assert user.codigos_recuperacion == []
  end

  test "regenerar cambia los diez códigos" do
    %{user: user, codigos: viejos} = con_totp()

    {:ok, _user, nuevos} =
      Seguridad.regenerar_codigos(Scope.for_user(Accounts.get_user!(user.id)))

    assert MapSet.disjoint?(MapSet.new(viejos), MapSet.new(nuevos))
    assert {:error, :codigo} = Seguridad.verificar(Accounts.get_user!(user.id), hd(viejos))
  end

  describe "sesiones" do
    test "se listan, se cierra una propia y no una ajena; se cierran las demás" do
      user = user_fixture()
      otra = user_fixture()
      actual = Accounts.generate_user_session_token(user, %{ip: "10.0.0.1", agente: "Firefox/1"})
      _segunda = Accounts.generate_user_session_token(user)
      ajena = Accounts.generate_user_session_token(otra)
      scope = Scope.for_user(user)

      [_, _] = sesiones = Seguridad.list_sesiones(scope)
      assert Enum.any?(sesiones, &(&1.ip == "10.0.0.1" and &1.agente == "Firefox/1"))

      [de_otra] = Seguridad.list_sesiones(Scope.for_user(otra))
      assert Seguridad.cerrar_sesion(scope, de_otra.id) == []
      assert Accounts.get_user_by_session_token(ajena)

      [cerrada] = Seguridad.cerrar_demas(scope, actual)
      refute cerrada.token == actual
      assert [%{token: ^actual}] = Seguridad.list_sesiones(scope)
    end
  end

  describe "registro" do
    test "anota y borra lo de más de 90 días" do
      user = user_fixture()
      {:ok, e} = Seguridad.registrar(user, "salida", %{ip: "1.2.3.4", agente: "x"})
      viejo = DateTime.add(DateTime.utc_now(:second), -91, :day)
      {:ok, v} = Seguridad.registrar(user.id, "entrada", %{}, %{"con" => "enlace"})
      Repo.update_all(from(x in Evento, where: x.id == ^v.id), set: [inserted_at: viejo])

      assert [%{id: id}] =
               Seguridad.list_eventos(Scope.for_user(user)) |> Enum.filter(&(&1.id == e.id))

      assert id == e.id
      assert Mapo.Limpieza.limpiar() == %{eventos: 1}
      assert [%{tipo: "salida"}] = Seguridad.list_eventos(Scope.for_user(user))
    end
  end
end
