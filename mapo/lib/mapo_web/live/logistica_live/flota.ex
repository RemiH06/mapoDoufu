defmodule MapoWeb.LogisticaLive.Flota do
  @moduledoc """
  Los tipos de vehículo de /logistica (docs/producto/logistica.md): su clase
  de caseta de CAPUFE, su combustible de la CRE y los valores de partida de
  capacidad y rendimiento, que cada quien cambia.
  """

  import MapoWeb.LogisticaLive.Formato, only: [mayuscula: 1]

  # Tipos de vehículo: clase de caseta de CAPUFE, combustible de la CRE y valores
  # de partida de capacidad y rendimiento (km por litro), que cada quien cambia.
  # La camioneta de reparto es de rodada sencilla: paga como automóvil.
  @tipos [
    %{clave: "moto", nombre: "Moto", clase: "motocicleta", comb: "regular", cap: 10, rend: 30.0},
    %{clave: "auto", nombre: "Auto", clase: "automovil", comb: "regular", cap: 30, rend: 13.0},
    %{
      clave: "van",
      nombre: "Camioneta",
      clase: "automovil",
      comb: "regular",
      cap: 100,
      rend: 8.0
    },
    %{
      clave: "camion2",
      nombre: "Camión de 2 ejes",
      clase: "camion_2_ejes",
      comb: "diesel",
      cap: 400,
      rend: 5.0
    },
    %{
      clave: "camion3",
      nombre: "Camión de 3 ejes",
      clase: "camion_3_ejes",
      comb: "diesel",
      cap: 800,
      rend: 3.5
    }
  ]

  @combustibles %{"regular" => "gasolina regular", "premium" => "premium", "diesel" => "diésel"}

  def claves_tipo, do: Enum.map(@tipos, & &1.clave)

  def tipo(clave), do: Enum.find(@tipos, &(&1.clave == clave))

  @doc "Un grupo de la flota con los valores de partida de su tipo."
  def grupo(id, clave) do
    t = tipo(clave)
    %{id: id, tipo: clave, n: 1, cap: t.cap, rend: t.rend, dep: 1}
  end

  def nombre_tipo(clave), do: tipo(clave).nombre

  def opciones_tipo, do: Enum.map(@tipos, &{&1.nombre, &1.clave})

  def combustible_nombre(producto), do: @combustibles[producto] |> mayuscula()
end
