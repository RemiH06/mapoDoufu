defmodule Mapo.Id do
  @moduledoc """
  Un id que llega de fuera (la URL, un evento) como entero que cabe en `bigint`, o
  `nil`. Sin el tope, uno de 40 cifras tronaba en Postgrex al consultarlo (sesión 30b).
  """

  @max 9_223_372_036_854_775_807

  def entero(id) when is_integer(id) and id > 0 and id <= @max, do: id

  def entero(id) when is_binary(id) do
    case Integer.parse(id) do
      {n, ""} -> entero(n)
      _ -> nil
    end
  end

  def entero(_id), do: nil
end
