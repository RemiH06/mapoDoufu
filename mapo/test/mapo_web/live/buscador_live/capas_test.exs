defmodule MapoWeb.BuscadorLive.CapasTest do
  use ExUnit.Case, async: true

  alias MapoWeb.BuscadorLive.Capas

  # `_isocrona` de mapa_tecnico.js recorre `isocronas`: con la forma vieja (un solo
  # polígono suelto) el plano fallaba en silencio y la isócrona no salía.
  test "la isócrona va como lista de alcances, con su punto de salida y su tinta" do
    capa = %{"poligono" => %{"type" => "Polygon"}, "metodo" => "osrm_real"}

    assert Capas.datos("isocrona", capa, nil, %{"lat" => 20.7, "lon" => -103.4}) == %{
             activa: true,
             isocronas: [
               %{
                 poligono: %{"type" => "Polygon"},
                 metodo: "osrm_real",
                 origen: %{lat: 20.7, lon: -103.4},
                 tinta: "movilidad"
               }
             ],
             interseccion: nil
           }
  end

  test "una capa que no viene se apaga" do
    assert Capas.datos("isocrona", nil) == %{activa: false}
  end
end
