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

  @doc "Revisa que sea un JPEG del tamaño esperado."
  def valida?(<<0xFF, 0xD8, 0xFF, _::binary>> = imagen), do: byte_size(imagen) <= @max_bytes
  def valida?(_imagen), do: false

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
