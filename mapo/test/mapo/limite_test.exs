defmodule Mapo.LimiteTest do
  use ExUnit.Case, async: true

  alias Mapo.Limite

  test "permite hasta el máximo y corta después" do
    clave = {:prueba, make_ref()}

    assert Enum.map(1..4, fn _ -> Limite.permitir?(clave, 3, 3600) end) ==
             [true, true, true, false]
  end

  test "las claves no se estorban entre sí" do
    a = {:prueba, make_ref()}
    b = {:prueba, make_ref()}

    refute Enum.all?(1..2, fn _ -> Limite.permitir?(a, 1, 3600) end)
    assert Limite.permitir?(b, 1, 3600)
  end

  test "una consulta pesada corre hasta el tope y después responde como un 422 de mapo_core" do
    scope = %{user: %{id: make_ref()}}
    consulta = fn -> {:ok, :hecha} end

    assert Limite.pesada(scope, :prueba, consulta, 2) == {:ok, :hecha}
    assert Limite.pesada(scope, :prueba, consulta, 2) == {:ok, :hecha}

    assert {:error, {:status, 422, %{"detail" => %{"mensaje" => "Llevas 2 consultas" <> _}}}} =
             Limite.pesada(scope, :prueba, consulta, 2)

    # Otra cuenta no comparte el contador.
    assert Limite.pesada(%{user: %{id: make_ref()}}, :prueba, consulta, 2) == {:ok, :hecha}
  end

  test "la limpieza borra ventanas terminadas y deja la vigente" do
    # En su propia tabla: limpiar la común le reiniciaba el tope a las pruebas en paralelo
    # (el segundo paso dejó entrar al sexto intento en el CI del 2026-12-06).
    tabla = :ets.new(:limite_prueba, [:set, :public])
    ahora = System.system_time(:second)
    vigente = {{:prueba, :a}, 3600, div(ahora, 3600)}
    vieja = {{:prueba, :b}, 3600, div(ahora, 3600) - 2}
    :ets.insert(tabla, [{vigente, 1}, {vieja, 1}])

    Limite.limpiar(ahora, tabla)

    assert :ets.lookup(tabla, vigente) == [{vigente, 1}]
    assert :ets.lookup(tabla, vieja) == []
  end
end
