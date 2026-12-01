defmodule Mapo.Accounts.Foto do
  @moduledoc """
  Foto de perfil (sesión 29, docs/producto/configuracion.md): sirve para ver quién
  está conectado a una sesión del equipo.

  El navegador la recorta cuadrada, la reduce a 256 px y la vuelve a codificar en
  JPEG (assets/js/foto_perfil.js): así no sube la foto original ni su EXIF, que
  en un celular trae el lugar donde se tomó. Aquí solo se revisa que sea JPEG y
  que pese menos de `@max_bytes`; se sirve con su tipo y `nosniff`, nunca como
  otra cosa. Solo la ve quien comparte equipo con la persona (`visible?/2`).
  """

  use Ecto.Schema

  import Ecto.Query

  alias Mapo.Repo
  alias Mapo.Teams.Membership

  @primary_key {:user_id, :id, autogenerate: false}
  schema "fotos_perfil" do
    field :imagen, :binary, redact: true
    timestamps(type: :utc_datetime)
  end

  # 256 x 256 en JPEG al 85 % pesa de 10 a 40 KB.
  @max_bytes 100_000

  def max_bytes, do: @max_bytes

  # El navegador la manda de 256 px; algo de holgura por si cambia, pero no tanta
  # como para que un JPEG chico que declara 65,535 x 65,535 le reviente la pestaña a
  # quien la ve (sesión 30b).
  @max_lado 1024

  @doc """
  Revisa que sea un JPEG del tamaño esperado: peso, lados declarados en su cabecera
  (SOF) y sin EXIF (APP1), que es lo que trae el lugar donde se tomó. El navegador ya
  lo quita al recodificar; esto es para quien suba sin pasar por él. No decodifica
  los píxeles.
  """
  def valida?(<<0xFF, 0xD8, resto::binary>> = imagen) when byte_size(imagen) <= @max_bytes,
    do: segmentos_validos?(resto)

  def valida?(_imagen), do: false

  # Cada segmento: FF, marcador, largo de 2 bytes (contándose) y datos. Hasta el SOS,
  # donde empiezan los datos comprimidos; antes tiene que haber salido el SOF.
  defp segmentos_validos?(bin, sof? \\ false)
  defp segmentos_validos?(<<0xFF, 0xDA, _::binary>>, sof?), do: sof?
  defp segmentos_validos?(<<0xFF, 0xE1, _::binary>>, _sof?), do: false

  defp segmentos_validos?(<<0xFF, m, largo::16, resto::binary>>, sof?)
       when largo >= 2 and byte_size(resto) >= largo - 2 do
    <<datos::binary-size(largo - 2), sigue::binary>> = resto

    cond do
      m in [0xC4, 0xC8, 0xCC] or m not in 0xC0..0xCF -> segmentos_validos?(sigue, sof?)
      lados_validos?(datos) -> segmentos_validos?(sigue, true)
      true -> false
    end
  end

  defp segmentos_validos?(_bin, _sof?), do: false

  defp lados_validos?(<<_precision, alto::16, ancho::16, _::binary>>),
    do: alto in 1..@max_lado and ancho in 1..@max_lado

  defp lados_validos?(_datos), do: false

  @doc "Guarda (o cambia) la foto de una cuenta. `{:error, motivo}` si no sirve."
  def guardar(user_id, imagen) do
    if valida?(imagen) do
      ahora = DateTime.utc_now(:second)

      Repo.insert(
        %__MODULE__{user_id: user_id, imagen: imagen, inserted_at: ahora, updated_at: ahora},
        on_conflict: [set: [imagen: imagen, updated_at: ahora]],
        conflict_target: :user_id
      )
    else
      {:error, "La foto tiene que ser una imagen JPEG de menos de 100 KB."}
    end
  end

  def quitar(user_id), do: Repo.delete_all(from f in __MODULE__, where: f.user_id == ^user_id)

  def obtener(user_id), do: Repo.get(__MODULE__, user_id)

  @doc """
  La versión de la foto de cada cuenta (segundos de su última actualización),
  para la URL: cambia cuando cambia la foto y el navegador no usa la vieja.
  Las cuentas sin foto no salen.
  """
  def versiones(user_ids) do
    from(f in __MODULE__,
      where: f.user_id in ^user_ids,
      select: {f.user_id, f.updated_at}
    )
    |> Repo.all()
    |> Map.new(fn {id, t} -> {id, DateTime.to_unix(t)} end)
  end

  @doc "Quien la pide la puede ver si es su foto o comparten algún equipo."
  def visible?(quien_id, de_id) when quien_id == de_id, do: true

  def visible?(quien_id, de_id) do
    Repo.exists?(
      from a in Membership,
        join: b in Membership,
        on: b.team_id == a.team_id,
        where: a.user_id == ^quien_id and b.user_id == ^de_id
    )
  end
end
