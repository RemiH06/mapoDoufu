defmodule Mapo.Accounts.Seguridad do
  @moduledoc """
  Seguridad de una cuenta (sesión 29j, docs/producto/configuracion.md):
  registro de actividad, sesiones abiertas y segundo factor (TOTP con códigos
  de recuperación).

  El secreto TOTP se guarda cifrado con la `secret_key_base` del endpoint
  (Plug.Crypto): quien solo lee la base no puede generar códigos. Si la llave
  cambia, los secretos ya no se descifran y cada quien tiene que entrar con un
  código de recuperación y volver a activar el segundo factor.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.{Evento, Scope, User, UserToken}
  alias Mapo.Repo

  @dias_eventos 90
  @max_eventos 50
  @codigos 10
  @periodo 30
  @sal "mapo totp"
  @tipos Evento.tipos()

  ## Registro de actividad

  @doc """
  Anota un evento de la cuenta. `meta` trae `ip` y `agente` de la petición;
  `detalle`, lo propio del evento (por ejemplo, con qué entró). Nunca truena:
  un registro que no se pudo escribir no debe tumbar una entrada.
  """
  def registrar(user_or_id, tipo, meta \\ %{}, detalle \\ %{}) when tipo in @tipos do
    user_id = if is_integer(user_or_id), do: user_or_id, else: user_or_id.id

    %Evento{
      user_id: user_id,
      tipo: tipo,
      detalle: detalle,
      ip: corto(meta[:ip], 64),
      agente: corto(meta[:agente], 300)
    }
    |> Repo.insert()
    |> case do
      {:ok, evento} ->
        Mapo.Accounts.Avisos.de_seguridad(evento)
        {:ok, evento}

      error ->
        error
    end
  rescue
    _ -> {:error, :no_registrado}
  end

  @doc "Los últimos eventos de la cuenta, del más reciente al más viejo."
  def list_eventos(%Scope{user: %User{id: id}}, max \\ @max_eventos) do
    Repo.all(
      from e in Evento,
        where: e.user_id == ^id,
        order_by: [desc: e.inserted_at, desc: e.id],
        limit: ^max
    )
  end

  @doc "Borra los eventos de más de 90 días. Regresa cuántos."
  def purgar_eventos(ahora \\ DateTime.utc_now()) do
    limite = DateTime.add(ahora, -@dias_eventos, :day)
    {n, _} = Repo.delete_all(from e in Evento, where: e.inserted_at < ^limite)
    n
  end

  def dias_eventos, do: @dias_eventos

  ## Sesiones abiertas

  @doc """
  Las sesiones vigentes de la cuenta (cookies de sesión que todavía sirven),
  de la más reciente a la más vieja. Una sesión que se renueva cada 7 días deja
  la anterior viva hasta que vence: por eso un mismo navegador puede salir dos veces.
  """
  def list_sesiones(%Scope{user: %User{id: id}}) do
    Repo.all(
      from t in UserToken,
        where: t.user_id == ^id and t.context == "session",
        where: t.inserted_at > ago(^UserToken.dias_sesion(), "day"),
        order_by: [desc: t.inserted_at, desc: t.id]
    )
  end

  @doc """
  Cierra una sesión de la cuenta (nunca la de otra persona). Regresa los tokens
  borrados para desconectar sus LiveViews.
  """
  def cerrar_sesion(%Scope{user: %User{id: id}}, token_id) do
    {_, tokens} =
      Repo.delete_all(
        from(t in UserToken,
          where: t.id == ^token_id and t.user_id == ^id and t.context == "session",
          select: t
        )
      )

    tokens
  end

  @doc "Cierra todas las sesiones de la cuenta menos la que tiene `token_actual`."
  def cerrar_demas(%Scope{user: %User{id: id}}, token_actual) when is_binary(token_actual) do
    {_, tokens} =
      Repo.delete_all(
        from(t in UserToken,
          where: t.user_id == ^id and t.context == "session" and t.token != ^token_actual,
          select: t
        )
      )

    tokens
  end

  ## Segundo factor

  def totp_activo?(%User{totp_secreto: s}), do: is_binary(s)
  def totp_activo?(_), do: false

  @doc "Un secreto nuevo de 20 bytes (sin guardar: se guarda al confirmar con un código)."
  def nuevo_secreto, do: NimbleTOTP.secret()

  @doc "La dirección `otpauth://` que lee la app del teléfono."
  def uri(%User{email: email}, secreto),
    do: NimbleTOTP.otpauth_uri("Mapo:#{email}", secreto, issuer: "Mapo")

  @doc "El secreto en base32, en grupos de 4, para escribirlo a mano."
  def secreto_legible(secreto) do
    secreto
    |> Base.encode32(padding: false)
    |> String.graphemes()
    |> Enum.chunk_every(4)
    |> Enum.map_join(" ", &Enum.join/1)
  end

  @doc "El QR de la dirección, como SVG."
  def qr_svg(uri), do: uri |> EQRCode.encode() |> EQRCode.svg(width: 200, viewbox: true)

  @doc """
  Activa el segundo factor si `codigo` es de `secreto` (así se sabe que la app lo
  tiene bien). Regresa los códigos de recuperación en claro: es la única vez
  que se pueden ver.
  """
  def activar_totp(
        %Scope{user: %User{} = user},
        secreto,
        codigo,
        ahora \\ System.os_time(:second)
      ) do
    with {:ok, paso} <- paso_valido(secreto, codigo, nil, ahora) do
      {codigos, hashes} = generar_codigos()

      user
      |> Ecto.Changeset.change(
        totp_secreto: cifrar(secreto),
        totp_desde: DateTime.utc_now(:second),
        totp_ultimo: paso,
        codigos_recuperacion: hashes
      )
      |> Repo.update()
      |> case do
        {:ok, user} -> {:ok, user, codigos}
        error -> error
      end
    end
  end

  @doc "Quita el segundo factor y sus códigos. Pide un código vigente (o uno de recuperación)."
  def desactivar_totp(%Scope{user: %User{} = user}, codigo) do
    with {:ok, user, _como} <- verificar(user, codigo) do
      user
      |> Ecto.Changeset.change(
        totp_secreto: nil,
        totp_desde: nil,
        totp_ultimo: nil,
        codigos_recuperacion: []
      )
      |> Repo.update()
    end
  end

  @doc "Diez códigos de recuperación nuevos; los anteriores dejan de servir."
  def regenerar_codigos(%Scope{user: %User{} = user}) do
    {codigos, hashes} = generar_codigos()

    case user |> Ecto.Changeset.change(codigos_recuperacion: hashes) |> Repo.update() do
      {:ok, user} -> {:ok, user, codigos}
      error -> error
    end
  end

  @doc """
  Revisa el código del segundo paso: uno de la app (el periodo actual o el
  anterior, por si el reloj del teléfono va atrasado) o uno de recuperación,
  que se gasta. Un código de la app tampoco sirve dos veces. Regresa
  `{:ok, user, :totp | :recuperacion}` o `{:error, :codigo}`.
  """
  def verificar(user, codigo, ahora \\ System.os_time(:second))

  def verificar(%User{} = user, codigo, ahora) when is_binary(codigo) do
    limpio = codigo |> String.downcase() |> String.replace(~r/[^a-z0-9]/, "")

    cond do
      not totp_activo?(user) ->
        {:error, :codigo}

      String.match?(limpio, ~r/^\d{6}$/) ->
        with {:ok, secreto} <- descifrar(user.totp_secreto),
             {:ok, paso} <- paso_valido(secreto, limpio, user.totp_ultimo, ahora),
             {1, _} <- marcar_paso(user, paso) do
          {:ok, %{user | totp_ultimo: paso}, :totp}
        else
          _ -> {:error, :codigo}
        end

      String.length(limpio) == 10 ->
        gastar_codigo(user, limpio)

      true ->
        {:error, :codigo}
    end
  end

  def verificar(_user, _codigo, _ahora), do: {:error, :codigo}

  # El inicio del periodo de 30 s del código, si vale y es posterior al último usado.
  defp paso_valido(secreto, codigo, ultimo, ahora) do
    [ahora, ahora - @periodo]
    |> Enum.map(&(&1 - rem(&1, @periodo)))
    |> Enum.find(fn paso ->
      (is_nil(ultimo) or paso > ultimo) and NimbleTOTP.valid?(secreto, codigo, time: paso)
    end)
    |> case do
      nil -> {:error, :codigo}
      paso -> {:ok, paso}
    end
  end

  # Atómico: si dos peticiones traen el mismo código, solo una lo gasta.
  defp marcar_paso(%User{id: id}, paso) do
    Repo.update_all(
      from(u in User, where: u.id == ^id and (is_nil(u.totp_ultimo) or u.totp_ultimo < ^paso)),
      set: [totp_ultimo: paso]
    )
  end

  defp gastar_codigo(%User{id: id} = user, limpio) do
    hash = hash_codigo(limpio)

    {n, _} =
      Repo.update_all(
        from(u in User,
          where: u.id == ^id and fragment("? = ANY(?)", ^hash, u.codigos_recuperacion),
          update: [
            set: [
              codigos_recuperacion: fragment("array_remove(?, ?)", u.codigos_recuperacion, ^hash)
            ]
          ]
        ),
        []
      )

    if n == 1,
      do:
        {:ok, %{user | codigos_recuperacion: List.delete(user.codigos_recuperacion, hash)},
         :recuperacion},
      else: {:error, :codigo}
  end

  # 10 caracteres de base32 (50 bits) por código, en dos grupos de 5.
  defp generar_codigos do
    codigos =
      for _ <- 1..@codigos do
        <<a::binary-size(5), b::binary-size(5), _::binary>> =
          :crypto.strong_rand_bytes(7) |> Base.encode32(case: :lower, padding: false)

        a <> "-" <> b
      end

    {codigos, Enum.map(codigos, &(&1 |> String.replace("-", "") |> hash_codigo()))}
  end

  defp hash_codigo(limpio), do: :crypto.hash(:sha256, limpio)

  defp cifrar(secreto), do: Plug.Crypto.encrypt(llave(), @sal, secreto)

  defp descifrar(cifrado) do
    case Plug.Crypto.decrypt(llave(), @sal, cifrado, max_age: :infinity) do
      {:ok, secreto} -> {:ok, secreto}
      _ -> {:error, :llave}
    end
  end

  defp llave, do: Application.fetch_env!(:mapo, MapoWeb.Endpoint)[:secret_key_base]

  defp corto(nil, _), do: nil
  defp corto(texto, max), do: texto |> to_string() |> String.slice(0, max)
end
