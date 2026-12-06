defmodule MapoWeb.PerfilFichaTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.PerfilFicha

  # Lo mínimo de un perfil de colonia: censo estimado, vivienda sin precio y sin
  # delitos; lo municipal, de un municipio que no es la zona.
  defp perfil do
    %{
      "zona" => %{
        "clave" => "col:14039_0010",
        "nombre" => "Colonia Americana",
        "tipo" => "colonia",
        "entera" => false,
        "km2" => 0.8,
        "municipios" => [%{"cvegeo" => "14039", "nombre" => "Guadalajara"}]
      },
      "demografia" => %{
        "pobtot" => 3_973,
        "densidad" => 4_966,
        "graproes" => 12.4,
        "sin_salud_pct" => 21.0,
        "nacidos_fuera_pct" => 9.5,
        "estimada" => true,
        "error_pct" => 13
      },
      "rezago_social" => %{
        "grados" => [%{"grado" => "Muy bajo", "agebs" => 3}, %{"grado" => "Alto", "agebs" => 1}]
      },
      "vivienda" => %{"habitadas" => 1_500, "deshabitadas_pct" => 8.0, "precio" => nil},
      "servicios" => [%{"titulo" => "Centro de salud", "calculado" => true, "cerca_pct" => 61.2}],
      "comercio" => %{"total_negocios" => 420, "top_clases_actividad" => [["Restaurantes", 37]]},
      "consumo" => %{"estado" => %{"mediana" => 491.0}},
      "seguridad" => nil,
      "empleo_formal" => %{
        "puestos" => 694_493,
        "salario_diario" => 619.0,
        "periodo" => "2024-12-01"
      },
      "hacienda" => %{"anio" => 2023, "total_ingresos" => 11_358_708_621, "propios_pct" => 38.8},
      "calle" => %{
        "entorno" => [%{"clave" => "banqueta", "todos" => 3, "algunos" => 1, "ninguno" => 0}],
        "red" => %{"cruces_km2" => 158}
      }
    }
  end

  test "resume cada documento con su nivel, dice lo que falta y cita sus fuentes" do
    html = render_component(&PerfilFicha.ficha/1, perfil: perfil())

    assert html =~ "Colonia Americana"
    assert html =~ "±13 %"
    assert html =~ "AGEB con rezago social alto o muy alto: <b>1 de 4</b>"
    assert html =~ "De Guadalajara entero, no de la zona"
    assert html =~ "De todo el estado"
    # Lo que no hay se dice dos veces: en su renglón y en la lista de faltas.
    assert html =~ ~r/class="falta"[^>]*>\s*Delitos denunciados: <b>sin dato<\/b>/

    assert html =~
             "Precio de oferta (mediana de anuncios, IIEG) (Vivienda); Delitos denunciados (Incidencia delictiva)."

    assert html =~ "Gente con banqueta en todos los frentes de su manzana: <b>75.0 %</b>"
    assert html =~ "Censo de Población y Vivienda 2020"
    assert html =~ "/perfil?zona=col"
  end

  test "el botón pide imprimir la ficha" do
    html = render_component(&PerfilFicha.boton/1, %{})
    assert html =~ "mapo:imprimir"
    assert html =~ "ficha-a4"
  end
end
