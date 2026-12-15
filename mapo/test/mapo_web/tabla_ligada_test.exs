defmodule MapoWeb.TablaLigadaTest do
  use ExUnit.Case, async: true

  alias MapoWeb.TablaLigada, as: T

  defp filas(claves), do: Enum.map(claves, &%{"cvegeo" => &1})
  defp claves(filas), do: Enum.map(filas, & &1["cvegeo"])

  test "ocultar quita lo elegido de la lista, sube al siguiente y no lo borra" do
    t = T.nueva() |> T.alternar("a", true) |> T.ocultar()
    partes = T.partir(t, filas(~w(a b c)), 2)

    assert claves(partes.listadas) == ~w(b c)
    assert claves(partes.ocultas) == ~w(a)
    assert partes.visibles == 2
    assert MapSet.size(t.elegidas) == 0

    assert claves(T.partir(T.mostrar(t, "a"), filas(~w(a b c)), 2).listadas) == ~w(a b)
  end

  test "lo tocado en el plano que no cabía se trae en su orden y no salta al soltarlo" do
    t = T.nueva() |> T.alternar("d", false)
    assert claves(T.partir(t, filas(~w(a b c d)), 2).listadas) == ~w(a b d)

    t = T.alternar(t, "d", true)
    refute "d" in t.elegidas
    assert claves(T.partir(t, filas(~w(a b c d)), 2).listadas) == ~w(a b d)
  end

  test "con otras filas se suelta lo que ya no está, pero lo oculto se queda" do
    t =
      T.nueva(["x"])
      |> T.alternar("a", true)
      |> T.alternar("b", true)
      |> T.depurar(~w(b c))

    assert Enum.to_list(t.elegidas) == ["b"]
    assert T.partir(t, filas(~w(b c)), 5).ausentes == ["x"]
  end

  test "lo oculto no se elige" do
    t = T.nueva(["a"])
    assert T.alternar(t, "a", true) == t
  end

  test "elegir todas y otra vez las suelta" do
    t = T.alternar_todas(T.nueva(), ~w(a b))
    assert Enum.sort(t.elegidas) == ~w(a b)
    assert Enum.empty?(T.alternar_todas(t, ~w(a b)).elegidas)
  end

  test "un toque que abrió ficha elige, pero no suelta" do
    {t, "a"} = T.aplicar(T.nueva(), "elegir", %{"clave" => "a", "solo" => true}, ~w(a b))
    assert {^t, "a"} = T.aplicar(t, "elegir", %{"clave" => "a", "solo" => true}, ~w(a b))
    {t, nil} = T.aplicar(t, "elegir", %{"clave" => "a", "solo" => false}, ~w(a b))
    assert Enum.empty?(t.elegidas)
  end

  test "con otra zona se olvida lo oculto que ya no existe" do
    assert Enum.to_list(T.limitar(T.nueva(~w(a x)), ~w(a b)).ocultas) == ["a"]
  end

  test "el enlace lleva lo oculto que cabe; lo demás, solo si el mapa abierto guarda lo mismo" do
    forma = ~r/\A\d+\z/
    assert T.a_enlace(T.nueva(), nil) == nil
    assert T.a_enlace(T.nueva(~w(2 1)), nil) == "1,2"
    assert T.de_enlace("1,2,1,nada", nil, forma) == ~w(1 2)

    muchas = T.nueva(Enum.map(1..31, &to_string/1))
    guardadas = T.juntas(muchas.ocultas)
    assert T.a_enlace(muchas, nil) == nil
    assert T.a_enlace(muchas, guardadas) == "mapa"
    assert length(T.de_enlace("mapa", guardadas, forma)) == 31
    assert length(T.de_enlace(guardadas, nil, forma)) == 30
    assert T.de_enlace(nil, nil, forma) == []
  end

  test "regresar lo último cierra el apartado" do
    t = T.nueva(["a"]) |> T.desplegar()
    assert t.abierta?
    refute T.mostrar(t, "a").abierta?
  end
end
