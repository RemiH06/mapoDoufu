defmodule MapoWeb.PerfilLive.GradosTest do
  # Rezago social y marginación urbana en la cédula de /perfil (sesión 32): cada uno en su
  # anexo, sin juntarlos, con lo que falta dicho.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.PerfilDocumentos.Cedula

  defp perfil(marginacion) do
    %{
      "zona" => %{"nombre" => "Guadalajara", "entera" => true, "municipios" => []},
      "demografia" => nil,
      "rezago_social" => %{"anio" => 2020, "grados" => [%{"grado" => "Bajo", "agebs" => 2, "personas" => 900}]},
      "marginacion" => marginacion
    }
  end

  test "la marginación va en su propio anexo, junto al rezago" do
    m = %{"anio" => 2020, "grados" => [%{"grado" => "Alto", "agebs" => 4, "personas" => 10_432}]}
    html = render_component(&Cedula.cedula/1, perfil: perfil(m))

    assert html =~ "Rezago social por AGEB urbana"
    assert html =~ "Marginación urbana por AGEB"
    assert html =~ "10,432 personas en 4 AGEB"
    assert html =~ "no se suma ni se promedia con el rezago social"
    assert html =~ "CONAPO · Índice de marginación urbana 2020"
  end

  test "sin AGEB de CONAPO lo dice; sin la tabla no sale" do
    assert render_component(&Cedula.cedula/1, perfil: perfil(%{"sin_dato" => true})) =~
             "CONAPO no publica AGEB urbanas de esta zona."

    refute render_component(&Cedula.cedula/1, perfil: perfil(nil)) =~ "Marginación urbana"
  end

  test "la cita de la cédula lleva a CONAPO si hay marginación" do
    citas = MapoWeb.PerfilLive.Citas.de(perfil(%{"sin_dato" => true}), "demografia", "x")
    assert Enum.any?(citas, &(&1.apa =~ "Índice de marginación urbana 2020"))

    refute Enum.any?(
             MapoWeb.PerfilLive.Citas.de(perfil(nil), "demografia", "x"),
             &(&1.apa =~ "marginación")
           )
  end
end
