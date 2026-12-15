defmodule MapoWeb.PerfilCalleTest do
  # La libreta de levantamiento de /perfil (MapoWeb.PerfilDocumentos.Calle) y lo que cita.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.PerfilDocumentos.Calle
  alias MapoWeb.PerfilLive.Citas

  @zona %{
    "clave" => "mun:14039",
    "nombre" => "Guadalajara",
    "tipo" => "municipios",
    "entera" => true,
    "municipios" => [%{"cvegeo" => "14039", "nombre" => "Guadalajara"}]
  }

  @calle %{
    "anio" => 2020,
    "manzanas" => 3,
    "con_entorno" => 2,
    "personas" => 200,
    "personas_entorno" => 150,
    "entorno" => [
      %{"clave" => "banqueta", "todos" => 100, "algunos" => 0, "ninguno" => 50},
      %{"clave" => "rampa", "todos" => 0, "algunos" => 0, "ninguno" => 0}
    ],
    "ambiente" => nil,
    "sombra" => nil,
    "viento" => nil,
    "red" => %{
      "agebs" => 2,
      "cruces_km2" => 158,
      "puntas_pct" => 12,
      "perimetro_manzana_m" => 312,
      "negocios" => 40,
      "mezcla" => nil,
      "agebs_con_mezcla" => 0
    }
  }

  defp html(calle),
    do: render_component(&Calle.calle/1, perfil: %{"zona" => @zona, "calle" => calle})

  test "la gente por frente se cuenta sobre quien tiene dato y lo que falta se dice" do
    h = html(@calle)
    assert h =~ "150 de 200 personas"
    # Banqueta: 100 de 150 en todos los frentes, 50 en ninguno.
    assert h =~ "66.7 %" and h =~ "33.3 %"
    # La rampa sin gente con dato no se vuelve cero.
    assert h =~ "sin dato"
    assert h =~ "158 por km²" and h =~ "312 m"
    # Sin calor ni dosel, se dice dónde sí hay.
    assert h =~ ~s(href="/datos?fuente=ambiente_manzana")
    refute h =~ "Landsat"
  end

  test "sin manzanas o sin el recorrido del censo, lo dice" do
    assert html(nil) =~ "No hay manzanas del censo"
    assert html(%{@calle | "entorno" => nil, "red" => nil}) =~ "El censo no recorrió"
  end

  test "con calor y dosel los muestra y cita solo lo que salió" do
    amb = %{
      "manzanas" => 3,
      "temperatura_c" => 40.0,
      "temperatura_p10" => 36.2,
      "temperatura_p90" => 44.1,
      "dosel_franja_pct" => 2.5
    }

    h = html(%{@calle | "ambiente" => amb})
    assert h =~ "40.0 °C" and h =~ "entre 36.2 y 44.1 °C" and h =~ "2.5 %"

    perfil = %{"zona" => @zona, "calle" => %{@calle | "ambiente" => amb}}
    citas = Citas.de(perfil, "calle", "https://mapo.remlam.dev/perfil")
    assert length(citas) == 5
    assert Enum.any?(citas, &(&1.apa =~ "entorno urbano"))

    assert Citas.de(%{"zona" => @zona, "calle" => nil}, "calle", "x") == []
  end

  test "con edificios y viento muestra la sombra por mes y hora y cita a Google y al DTU" do
    s = %{
      "manzanas" => 12,
      "altura_m" => 6.4,
      "sombra_jun_09" => 31.0,
      "sombra_jun_12" => 2.0,
      "sombra_jun_15" => 28.5,
      "sombra_dic_09" => 55.0,
      "sombra_dic_12" => nil,
      "sombra_dic_15" => 47.0
    }

    v = %{"agebs" => 3, "viento_ms" => 2.4, "min_ms" => 2.1, "max_ms" => 3.0}
    c = %{@calle | "sombra" => s, "viento" => v}
    h = html(c)
    assert h =~ "6.4 m" and h =~ "55.0 %" and h =~ "sin dato"
    assert h =~ "2.4 m/s" and h =~ "de 2.1 a 3.0" and h =~ "DTU"

    citas = Citas.de(%{"zona" => @zona, "calle" => c}, "calle", "x")
    assert Enum.any?(citas, &(&1.apa =~ "Open Buildings"))
    assert Enum.any?(citas, &(&1.apa =~ "Global Wind Atlas"))
    refute html(@calle) =~ "m/s"
  end
end
