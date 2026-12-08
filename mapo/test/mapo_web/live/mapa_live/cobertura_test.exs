defmodule MapoWeb.MapaLive.CoberturaTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias MapoWeb.MapaLive.Cobertura

  # Tres municipios: el censo en todos, CLUES en uno, el transporte en ninguno.
  @cobertura %{
    "municipios" => 3,
    "fuentes" => %{
      "censo_ageb" => 3,
      "clues" => 1,
      "accesibilidad" => 0,
      "gtfs" => 0,
      "rutas" => 0
    },
    "nombres" => %{
      "clues" => "CLUES",
      "accesibilidad" => "Accesibilidad",
      "gtfs" => "GTFS",
      "rutas" => "Rutas"
    }
  }
  @zona %{"estados" => ["14"], "municipios" => [%{"cvegeo" => "14039"}, %{"cvegeo" => "14120"}]}

  test "cada acetato dice si la zona tiene dato, una parte o nada" do
    assert Cobertura.estado(@cobertura, "coropleta") == :todo
    assert Cobertura.estado(@cobertura, "servicios") == :parte
    assert Cobertura.estado(@cobertura, "transporte") == :nada
    assert Cobertura.rotulo(@cobertura, "transporte") == "sin dato aquí"
    assert Cobertura.rotulo(@cobertura, "servicios") == "en parte"
    # Sin cobertura todavía, o un acetato que no sale de una fuente por lugar: nada que decir.
    assert Cobertura.estado(nil, "coropleta") == nil
    assert Cobertura.rotulo(@cobertura, "isocrona") == "en la charola"
  end

  test "la cinta nombra lo que falta y enlaza a /datos" do
    html =
      render_component(&Cobertura.aviso/1, cobertura: @cobertura, capa: "servicios", zona: @zona)

    assert html =~ "Sin dato aquí: Accesibilidad."
    assert html =~ "CLUES: en 1 de 3 municipios."
    assert html =~ ~s(href="/datos?lugar=14")

    html =
      render_component(&Cobertura.aviso/1, cobertura: @cobertura, capa: "transporte", zona: @zona)

    assert html =~ "Esta zona no tiene dato para este acetato."

    assert render_component(&Cobertura.aviso/1,
             cobertura: @cobertura,
             capa: "coropleta",
             zona: @zona
           ) == ""
  end
end
