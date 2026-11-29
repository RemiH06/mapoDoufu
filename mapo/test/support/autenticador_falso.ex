defmodule Mapo.AutenticadorFalso do
  @moduledoc """
  Un autenticador de WebAuthn para pruebas: llave P-256 real, atestación
  "none" y firmas ECDSA como las de un dispositivo. Así las pruebas pasan por
  la verificación completa de wax_ y no por un simulacro.
  """

  @rp "localhost"
  @origen "http://localhost:4000"

  def nuevo do
    {<<4, x::binary-32, y::binary-32>>, priv} = :crypto.generate_key(:ecdh, :prime256v1)
    %{id: :crypto.strong_rand_bytes(16), x: x, y: y, priv: priv, handle: nil}
  end

  @doc "Lo que el navegador mandaría tras `navigator.credentials.create` con `opciones`."
  def crear(a, opciones, origen \\ @origen) do
    cose =
      CBOR.encode(%{1 => 2, 3 => -7, -1 => 1, -2 => bytes(a.x), -3 => bytes(a.y)})

    datos =
      :crypto.hash(:sha256, @rp) <>
        <<0x45, 0::32>> <> <<0::128>> <> <<byte_size(a.id)::16>> <> a.id <> cose

    att = CBOR.encode(%{"fmt" => "none", "attStmt" => %{}, "authData" => bytes(datos)})

    cliente =
      Jason.encode!(%{
        "type" => "webauthn.create",
        "challenge" => opciones.challenge,
        "origin" => origen
      })

    {%{a | handle: opciones.user.id},
     %{
       "attestationObject" => b64(att),
       "clientDataJSON" => b64(cliente),
       "transports" => ["internal"]
     }}
  end

  @doc "Lo que mandaría tras `navigator.credentials.get` con el reto `challenge` (base64url)."
  def firmar(a, challenge, opts \\ []) do
    contador = Keyword.get(opts, :contador, 0)
    origen = Keyword.get(opts, :origen, @origen)

    datos = :crypto.hash(:sha256, @rp) <> <<0x05, contador::32>>

    cliente =
      Jason.encode!(%{"type" => "webauthn.get", "challenge" => challenge, "origin" => origen})

    firma =
      :crypto.sign(:ecdsa, :sha256, datos <> :crypto.hash(:sha256, cliente), [
        a.priv,
        :prime256v1
      ])

    %{
      "rawId" => b64(a.id),
      "authenticatorData" => b64(datos),
      "signature" => b64(firma),
      "clientDataJSON" => b64(cliente),
      "userHandle" => a.handle || ""
    }
  end

  defp bytes(b), do: %CBOR.Tag{tag: :bytes, value: b}
  defp b64(b), do: Base.url_encode64(b, padding: false)
end
