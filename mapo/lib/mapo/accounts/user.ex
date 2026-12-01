defmodule Mapo.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  schema "users" do
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :confirmed_at, :utc_datetime
    field :authenticated_at, :utc_datetime, virtual: true
    # Clave de la zona común: mun:14039, zm:14.1.01... (docs/producto/zona.md).
    field :zona_operacion, :string
    field :totp_secreto, :string, redact: true
    field :totp_desde, :utc_datetime
    field :totp_ultimo, :integer
    # Cuándo se borra la cuenta (29j): 30 días después de pedirlo; nil si no.
    field :eliminar_en, :utc_datetime
    field :passkey_handle, :binary
    has_many :passkeys, Mapo.Accounts.Passkey
    field :codigos_recuperacion, {:array, :binary}, default: [], redact: true

    embeds_one :preferencias, Mapo.Accounts.Preferencias,
      on_replace: :update,
      defaults_to_struct: true

    timestamps(type: :utc_datetime)
  end

  @doc """
  La zona en la que opera (o `nil` para quitarla). Solo se revisa la forma:
  si la zona existe lo dice mapo_core al resolverla.
  """
  def zona_changeset(user, attrs) do
    user
    |> cast(attrs, [:zona_operacion])
    |> validate_length(:zona_operacion, max: 6_000)
    |> validate_format(:zona_operacion, ~r/^(ent|mun|zm|cp|col|pol|cir):[0-9.,;_\-]+$/,
      message: "no es una zona"
    )
  end

  @doc "Accesibilidad, cifras y fechas (Mapo.Accounts.Preferencias)."
  def preferencias_changeset(user, attrs) do
    user
    |> cast(%{preferencias: attrs}, [])
    |> cast_embed(:preferencias)
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email])
    |> validate_email(opts)
  end

  @doc """
  El correo como se guarda y se busca: sin espacios a los lados y en Unicode NFC, para
  que "é" compuesta y "e" más acento sean el mismo correo (sesión 30b).
  """
  def normalizar_email(email) when is_binary(email),
    do: email |> String.trim() |> :unicode.characters_to_nfc_binary()

  def normalizar_email(email), do: email

  # Sin espacios ni caracteres invisibles o de control (\p{C}: un espacio de ancho
  # cero haría dos correos que se ven iguales en la lista del equipo).
  @formato_email ~r/^[^@,;\s\p{C}]+@[^@,;\s\p{C}]+$/u
  def formato_email, do: @formato_email

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> update_change(:email, &normalizar_email/1)
      |> validate_required([:email])
      |> validate_format(:email, @formato_email, message: "debe tener un signo @ y sin espacios")
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:email, Mapo.Repo)
      |> unique_constraint(:email)
      |> validate_email_changed()
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "no cambió")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "no coincide con la contraseña")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    # Examples of additional password validation:
    # |> validate_format(:password, ~r/[a-z]/, message: "at least one lower case character")
    # |> validate_format(:password, ~r/[A-Z]/, message: "at least one upper case character")
    # |> validate_format(:password, ~r/[!?@#$%^&*_0-9]/, message: "at least one digit or punctuation character")
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = DateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%Mapo.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end
end
