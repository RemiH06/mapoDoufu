defmodule Mapo.PasskeysTest do
  use Mapo.DataCase, async: true

  import Mapo.AccountsFixtures

  alias Mapo.Accounts.{Passkey, Passkeys, Scope}
  alias Mapo.AutenticadorFalso, as: Falso

  defp agregar(user, a \\ Falso.nuevo(), nombre \\ "Mi laptop") do
    {reto, user, opciones} = Passkeys.reto_registro(Scope.for_user(user))
    {a, params} = Falso.crear(a, opciones)
    {Passkeys.registrar(user, reto, params, nombre), a, user}
  end

  defp entrar(a, opts \\ []) do
    {reto, publicas} = Passkeys.reto_entrada(opts[:para])
    Passkeys.verificar_entrada(reto, Falso.firmar(a, publicas.challenge, opts))
  end

  test "se agrega y con ella se entra sin decir de quién es" do
    user = user_fixture()
    {{:ok, pk}, a, _} = agregar(user)

    assert pk.nombre == "Mi laptop"
    assert pk.transportes == ["internal"]
    assert [%Passkey{}] = Passkeys.list(user)

    assert {:ok, entra, usada} = entrar(a)
    assert entra.id == user.id
    assert usada.usada_en
  end

  test "el identificador para el autenticador no es el id ni el correo" do
    user = user_fixture()
    {_reto, user, opciones} = Passkeys.reto_registro(Scope.for_user(user))

    # Es el handle aleatorio, ni el id ni el correo. Con `=~` contra el id fallaba al azar:
    # 22 caracteres al azar traen un dígito como "4" muy seguido.
    assert byte_size(user.passkey_handle) == 16
    assert opciones.user.id == Base.url_encode64(user.passkey_handle, padding: false)
    refute opciones.user.id in [to_string(user.id), user.email]
    assert opciones.authenticatorSelection.userVerification == "required"
  end

  test "una firma hecha para otro sitio no sirve" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    assert {:error, :invalida} = entrar(a, origen: "https://mapo.ejemplo.com")
  end

  test "una firma no sirve con otro reto" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    {_reto, publicas} = Passkeys.reto_entrada()
    {otro, _} = Passkeys.reto_entrada()

    assert {:error, :invalida} =
             Passkeys.verificar_entrada(otro, Falso.firmar(a, publicas.challenge))
  end

  test "el reto se vence a los cinco minutos" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    {reto, publicas} = Passkeys.reto_entrada(nil, System.os_time(:second) - 301)

    assert {:error, :vencido} =
             Passkeys.verificar_entrada(reto, Falso.firmar(a, publicas.challenge))
  end

  test "si el autenticador lleva contador, tiene que subir" do
    {{:ok, _}, a, _} = agregar(user_fixture())

    assert {:ok, _, %{contador: 5}} = entrar(a, contador: 5)
    assert {:error, :contador} = entrar(a, contador: 5)
    assert {:error, :contador} = entrar(a, contador: 3)
    assert {:ok, _, _} = entrar(a, contador: 6)
  end

  test "sin contador (passkeys sincronizadas) siempre entra" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    assert {:ok, _, _} = entrar(a)
    assert {:ok, _, _} = entrar(a)
  end

  test "en el segundo paso solo valen las de esa cuenta" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    otra = user_fixture()

    assert {:error, :desconocida} = entrar(a, para: otra)
  end

  test "una passkey que no está en Mapo no entra" do
    assert {:error, :desconocida} = entrar(Falso.nuevo())
  end

  test "el userHandle tiene que ser de la misma cuenta que la llave" do
    {{:ok, _}, a, _} = agregar(user_fixture())
    {{:ok, _}, b, _} = agregar(user_fixture())

    assert {:error, :invalida} = entrar(%{a | handle: b.handle})
  end

  test "la misma passkey no se agrega dos veces" do
    user = user_fixture()
    {{:ok, _}, a, user} = agregar(user)
    assert {{:error, :repetida}, _, _} = agregar(user, a)
  end

  test "hasta diez por cuenta" do
    user = user_fixture()

    for i <- 1..Passkeys.max() do
      Repo.insert!(%Passkey{
        user_id: user.id,
        credencial: <<i>>,
        llave: "x",
        nombre: "llave #{i}"
      })
    end

    assert {{:error, :limite}, _, _} = agregar(user)
  end

  test "renombrar y quitar solo las propias" do
    user = user_fixture()
    {{:ok, pk}, _, _} = agregar(user)
    ajena = Scope.for_user(user_fixture())

    assert {:error, :no_existe} = Passkeys.renombrar(ajena, pk.id, "Robada")
    assert {:error, :no_existe} = Passkeys.quitar(ajena, pk.id)

    scope = Scope.for_user(user)
    assert {:error, %Ecto.Changeset{}} = Passkeys.renombrar(scope, pk.id, "  ")
    assert {:ok, %{nombre: "Teléfono"}} = Passkeys.renombrar(scope, pk.id, " Teléfono ")
    assert {:ok, _} = Passkeys.quitar(scope, pk.id)
    assert Passkeys.list(user) == []
  end

  test "se van con la cuenta" do
    user = user_fixture()
    {{:ok, _}, _, _} = agregar(user)
    Repo.delete!(user)
    assert Repo.aggregate(Passkey, :count) == 0
  end
end
