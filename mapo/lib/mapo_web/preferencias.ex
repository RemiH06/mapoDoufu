defmodule MapoWeb.Preferencias do
  @moduledoc """
  Las preferencias de la cuenta (Mapo.Accounts.Preferencias) en la página.

  Las de accesibilidad y las cifras van como `data-*` en `<html>` (root.html.heex),
  para que el CSS y el JS las lean sin preguntar. Las cifras y fechas que arma el
  servidor (MapoWeb.Cifras) las leen del proceso: el plug y el `on_mount` de
  MapoWeb.UserAuth las dejan ahí con `usar/1`, porque `cifra/1` se llama desde
  cientos de lugares sin la cuenta a la mano. Cada petición y cada LiveView es su
  propio proceso, así que no se cruzan entre personas.
  """

  alias Mapo.Accounts.{Preferencias, Scope, User}

  @llave :mapo_preferencias

  @doc "Deja las preferencias de la cuenta (o las de omisión) para este proceso."
  def usar(%Scope{user: %User{preferencias: %Preferencias{} = p}}), do: usar(p)
  def usar(%Preferencias{} = p), do: Process.put(@llave, p)
  def usar(_), do: Process.delete(@llave)

  @doc "Las preferencias de este proceso; las de omisión si no hay cuenta."
  def actuales, do: Process.get(@llave) || %Preferencias{}

  @doc "Los `data-*` de `<html>`: solo los que no son el valor por omisión."
  def atributos(%Scope{user: %User{preferencias: %Preferencias{} = p}}), do: atributos(p)

  def atributos(%Preferencias{} = p) do
    [
      {"data-movimiento", p.movimiento != "sistema" && p.movimiento},
      {"data-contraste", p.contraste != "normal" && p.contraste},
      {"data-daltonismo", p.daltonismo && "si"},
      {"data-cifras", p.cifras != "coma" && p.cifras}
    ]
    |> Enum.filter(&elem(&1, 1))
  end

  def atributos(_), do: []

  @doc "Lo mismo, como mapa para `push_event` (con `nil` para quitar el atributo)."
  def evento(%Preferencias{} = p) do
    quitar = %{"movimiento" => nil, "contraste" => nil, "daltonismo" => nil, "cifras" => nil}

    Enum.reduce(atributos(p), quitar, fn {"data-" <> k, v}, acc -> Map.put(acc, k, v) end)
  end
end
