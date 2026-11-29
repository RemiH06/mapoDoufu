defmodule Mapo.Accounts.Preferencias do
  @moduledoc """
  Preferencias de una cuenta (sesión 29j, docs/producto/configuracion.md). Se
  guardan en `users.preferencias` (jsonb); lo que no está toma su valor por
  omisión. El tema claro u oscuro no va aquí: es de cada dispositivo.

  - `movimiento`: `"sistema"` sigue al sistema operativo; `"reducido"` apaga
    animaciones y transiciones aunque el sistema no lo pida.
  - `contraste`: `"alto"` lleva el texto secundario y las líneas al color del texto.
  - `daltonismo`: colores de categoría (rutas, peligros, semáforo) de Okabe-Ito.
  - `cifras`: separadores, `"coma"` (1,234.5), `"punto"` (1.234,5) o `"espacio"` (1 234,5).
  - `fechas`: `"larga"` (29 de noviembre de 2026), `"iso"` (2026-11-29) o `"corta"` (29/11/2026).
  - `aviso_entrada`: correo cuando se entra desde un navegador que la cuenta no había usado
    en 90 días.
  - `aviso_sesiones`: correo cuando alguien abre una sesión en uno de tus equipos.

  Los avisos de seguridad (contraseña, correo, segundo factor, borrar la cuenta) no son
  opcionales: llegan siempre (Mapo.Accounts.Avisos).
  """

  use Ecto.Schema
  import Ecto.Changeset

  @movimientos ~w(sistema reducido)
  @contrastes ~w(normal alto)
  @cifras ~w(coma punto espacio)
  @fechas ~w(larga iso corta)

  @primary_key false
  embedded_schema do
    field :movimiento, :string, default: "sistema"
    field :contraste, :string, default: "normal"
    field :daltonismo, :boolean, default: false
    field :cifras, :string, default: "coma"
    field :fechas, :string, default: "larga"
    field :aviso_entrada, :boolean, default: true
    field :aviso_sesiones, :boolean, default: false
  end

  def changeset(preferencias, attrs) do
    preferencias
    |> cast(attrs, [
      :movimiento,
      :contraste,
      :daltonismo,
      :cifras,
      :fechas,
      :aviso_entrada,
      :aviso_sesiones
    ])
    |> validate_inclusion(:movimiento, @movimientos)
    |> validate_inclusion(:contraste, @contrastes)
    |> validate_inclusion(:cifras, @cifras)
    |> validate_inclusion(:fechas, @fechas)
  end
end
