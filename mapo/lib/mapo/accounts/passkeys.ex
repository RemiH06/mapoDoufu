defmodule Mapo.Accounts.Passkeys do
  @moduledoc """
  Passkeys (WebAuthn) como otra forma de entrar (docs/producto/configuracion.md).

  El dispositivo guarda la llave privada; aquí solo queda la pública, que sirve
  para revisar firmas y no para hacerlas: quien lea la base no puede entrar con
  ella. Por eso no va cifrada, a diferencia del secreto TOTP.

  - Se pide verificar a la persona (huella, cara o PIN): entrar con passkey ya
    son dos factores y no pide el segundo paso.
  - Son detectables: al entrar no hace falta escribir el correo.
  - Quedan ligadas a un dominio (`config :mapo, :passkeys, rp_id:`): cambiarlo
    deja inservibles todas las que existan.
  - El contador de firmas, si el autenticador lo lleva, tiene que subir en cada
    entrada; si no sube, la firma se rechaza (copia de la llave o repetición).

  La verificación criptográfica (CBOR, COSE, firma, origen) la hace wax_.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.{Passkey, Scope, User}
  alias Mapo.Repo

  @max 10
  # Segundos para completar el gesto en el dispositivo.
  @vigencia 300
  @algoritmos [-7, -257]

  def max, do: @max
  def vigencia, do: @vigencia

  @doc "El dominio al que quedan ligadas."
  def rp_id, do: conf()[:rp_id]

  def list(%Scope{user: user}), do: list(user)

  def list(%User{id: id}) do
    Repo.all(
      from p in Passkey, where: p.user_id == ^id, order_by: [asc: p.inserted_at, asc: p.id]
    )
  end

  def tiene?(%User{id: id}), do: Repo.exists?(from p in Passkey, where: p.user_id == ^id)

  ## Agregar

  @doc """
  Reto para agregar una passkey. Regresa `{reto, user, opciones}`: el reto se
  guarda del lado del servidor hasta `registrar/4`; las opciones van tal cual a
  `navigator.credentials.create` (binarios en base64url).
  """
  def reto_registro(%Scope{user: user}) do
    user = asegurar_handle(user)

    reto =
      Wax.new_registration_challenge(
        opciones(
          attestation: "none",
          trusted_attestation_types: [:none, :self, :basic, :uncertain, :attca, :anonca]
        )
      )

    publicas = %{
      challenge: b64(reto.bytes),
      rp: %{id: reto.rp_id, name: "Mapo"},
      user: %{id: b64(user.passkey_handle), name: user.email, displayName: user.email},
      pubKeyCredParams: Enum.map(@algoritmos, &%{type: "public-key", alg: &1}),
      authenticatorSelection: %{
        residentKey: "required",
        requireResidentKey: true,
        userVerification: "required"
      },
      attestation: "none",
      timeout: @vigencia * 1000,
      excludeCredentials:
        Enum.map(
          list(user),
          &%{type: "public-key", id: b64(&1.credencial), transports: &1.transportes}
        )
    }

    {reto, user, publicas}
  end

  @doc """
  Revisa la respuesta del navegador y guarda la passkey. Errores: `:limite`
  (ya hay #{@max}), `:repetida`, `:invalida`.
  """
  def registrar(%User{} = user, %Wax.Challenge{} = reto, params, nombre) when is_map(params) do
    with :ok <- cupo(user),
         {:ok, att} <- b64d(params["attestationObject"]),
         {:ok, cliente} <- b64d(params["clientDataJSON"]),
         {:ok, {datos, _atestacion}} <- envolver(Wax.register(att, cliente, reto)) do
      cred = datos.attested_credential_data

      %Passkey{
        user_id: user.id,
        credencial: cred.credential_id,
        llave: :erlang.term_to_binary(cred.credential_public_key),
        contador: datos.sign_count,
        transportes: transportes(params["transports"])
      }
      |> Passkey.nombre_changeset(%{nombre: nombre})
      |> Ecto.Changeset.unique_constraint(:credencial)
      |> Repo.insert()
      |> case do
        {:ok, pk} -> {:ok, pk}
        {:error, %{errors: [credencial: _]}} -> {:error, :repetida}
        {:error, _} -> {:error, :invalida}
      end
    end
  end

  def registrar(_user, _reto, _params, _nombre), do: {:error, :invalida}

  ## Entrar

  @doc """
  Reto para entrar. Sin cuenta, cualquier passkey de Mapo (el navegador ofrece
  las que tenga); con cuenta (segundo paso), solo las suyas. Regresa
  `{reto, opciones}`: el reto va en la sesión (cookie firmada) y las opciones a
  `navigator.credentials.get`.
  """
  def reto_entrada(user \\ nil, ahora \\ System.os_time(:second)) do
    bytes = :crypto.strong_rand_bytes(32)
    permitidas = if user, do: list(user), else: []

    reto = %{"bytes" => bytes, "en" => ahora, "user_id" => user && user.id}

    publicas = %{
      challenge: b64(bytes),
      rpId: rp_id(),
      timeout: @vigencia * 1000,
      userVerification: "required",
      allowCredentials:
        Enum.map(
          permitidas,
          &%{type: "public-key", id: b64(&1.credencial), transports: &1.transportes}
        )
    }

    {reto, publicas}
  end

  @doc """
  Revisa la firma de una entrada. Regresa `{:ok, user, passkey}` o `{:error,
  motivo}` (`:vencido`, `:desconocida`, `:invalida`, `:contador`).
  """
  def verificar_entrada(reto, params, ahora \\ System.os_time(:second))

  def verificar_entrada(%{"bytes" => bytes, "en" => en} = reto, params, ahora)
      when is_map(params) do
    with :ok <- vigente(en, ahora),
         {:ok, cred_id} <- b64d(params["rawId"]),
         {:ok, datos_bin} <- b64d(params["authenticatorData"]),
         {:ok, firma} <- b64d(params["signature"]),
         {:ok, cliente} <- b64d(params["clientDataJSON"]),
         {:ok, pk} <- buscar(cred_id, reto["user_id"]),
         :ok <- mismo_handle(pk, params["userHandle"]),
         desafio = Wax.new_authentication_challenge(opciones(bytes: bytes)),
         llaves = [{cred_id, :erlang.binary_to_term(pk.llave, [:safe])}],
         {:ok, datos} <-
           envolver(Wax.authenticate(cred_id, datos_bin, firma, cliente, desafio, llaves)),
         {:ok, pk} <- usar(pk, datos.sign_count) do
      {:ok, pk.user, pk}
    end
  end

  def verificar_entrada(_reto, _params, _ahora), do: {:error, :vencido}

  ## Administrar

  def change_nombre(%Passkey{} = pk, attrs \\ %{}), do: Passkey.nombre_changeset(pk, attrs)

  def renombrar(%Scope{user: %User{id: uid}}, id, nombre) do
    case Repo.get_by(Passkey, id: id, user_id: uid) do
      nil -> {:error, :no_existe}
      pk -> pk |> Passkey.nombre_changeset(%{nombre: nombre}) |> Repo.update()
    end
  end

  def quitar(%Scope{user: %User{id: uid}}, id) do
    case Repo.get_by(Passkey, id: id, user_id: uid) do
      nil -> {:error, :no_existe}
      pk -> Repo.delete(pk)
    end
  end

  ## Internos

  defp conf, do: Application.fetch_env!(:mapo, :passkeys)

  defp opciones(extra) do
    [
      origin: conf()[:origen],
      rp_id: conf()[:rp_id],
      user_verification: "required",
      timeout: @vigencia
    ] ++ extra
  end

  defp asegurar_handle(%User{passkey_handle: h} = user) when is_binary(h), do: user

  defp asegurar_handle(%User{} = user) do
    user
    |> Ecto.Changeset.change(passkey_handle: :crypto.strong_rand_bytes(16))
    |> Repo.update!()
  end

  defp cupo(%User{id: id}) do
    if Repo.aggregate(from(p in Passkey, where: p.user_id == ^id), :count) < @max,
      do: :ok,
      else: {:error, :limite}
  end

  defp vigente(en, ahora) when is_integer(en) and ahora - en <= @vigencia, do: :ok
  defp vigente(_en, _ahora), do: {:error, :vencido}

  defp buscar(cred_id, user_id) do
    q = from p in Passkey, where: p.credencial == ^cred_id, preload: :user
    q = if user_id, do: where(q, [p], p.user_id == ^user_id), else: q

    case Repo.one(q) do
      nil -> {:error, :desconocida}
      pk -> {:ok, pk}
    end
  end

  # Con passkeys detectables el navegador manda de quién es; tiene que ser de la
  # misma cuenta que la llave.
  defp mismo_handle(_pk, h) when h in [nil, ""], do: :ok

  defp mismo_handle(%Passkey{user: %User{passkey_handle: propio}}, h) do
    case b64d(h) do
      {:ok, ^propio} -> :ok
      _ -> {:error, :invalida}
    end
  end

  # El contador en 0 es de los autenticadores que no lo llevan (las passkeys que
  # se sincronizan entre dispositivos). Si lo llevan, tiene que subir; el
  # `where` lo revisa y lo guarda en el mismo paso.
  defp usar(%Passkey{id: id} = pk, n) do
    ahora = DateTime.utc_now(:second)

    {cuantas, _} =
      Repo.update_all(
        from(p in Passkey, where: p.id == ^id and (^n == 0 or p.contador < ^n)),
        set: [contador: n, usada_en: ahora]
      )

    if cuantas == 1,
      do: {:ok, %{pk | contador: n, usada_en: ahora}},
      else: {:error, :contador}
  end

  defp envolver({:ok, _} = ok), do: ok
  defp envolver({:error, _}), do: {:error, :invalida}

  defp transportes(l) when is_list(l),
    do: l |> Enum.filter(&(&1 in ~w(usb nfc ble internal hybrid smart-card))) |> Enum.uniq()

  defp transportes(_), do: []

  def b64(bin), do: Base.url_encode64(bin, padding: false)

  defp b64d(s) when is_binary(s) and byte_size(s) < 8192 do
    case Base.url_decode64(s, padding: false) do
      {:ok, bin} -> {:ok, bin}
      :error -> {:error, :invalida}
    end
  end

  defp b64d(_), do: {:error, :invalida}
end
