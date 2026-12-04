defmodule MapoWeb.PerfilLive.CitasTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.PerfilLive.Citas

  @zona %{
    "clave" => "mun:14039",
    "tipo" => "municipios",
    "nombre" => "Guadalajara",
    "detalle" => "Jalisco",
    "km2" => 151.0,
    "entera" => true,
    "municipios" => [%{"cvegeo" => "14039", "nombre" => "Guadalajara"}],
    "estados" => ["14"],
    "geojson" => %{"type" => "Polygon", "coordinates" => []},
    "aviso" => nil
  }

  @enlace "https://mapo.remlam.dev/perfil?zona=mun:14039#doc-x"

  defp apa(perfil, documento),
    do: perfil |> Citas.de(documento, @enlace) |> Enum.map(& &1.apa)

  test "cada documento cita solo lo que muestra, con el periodo del perfil" do
    lleno = %{
      "zona" => @zona,
      "rezago_social" => %{"grados" => []},
      "vivienda" => %{"precio" => %{}, "tenencia" => [%{}]},
      "economia" => %{"anio_datos" => 2023},
      "seguridad" => %{"anio" => 2025},
      "empleo_formal" => %{"periodo" => "2026-09-30"},
      "laboral" => %{"trimestre" => "trim2", "anio" => 2026},
      "hacienda" => %{"anio" => 2023},
      "planeacion" => %{"anio" => nil}
    }

    assert [censo, coneval] = apa(lleno, "demografia")
    assert censo =~ "INEGI. (2021). Censo de Población y Vivienda 2020"
    assert censo =~ "Procesado por Mapo: Población, perfil de Guadalajara."
    assert censo =~ @enlace
    assert coneval =~ "CONEVAL. (s. f.). Grado de Rezago Social por AGEB urbana 2020"

    assert [_, iieg, eic] = apa(lleno, "vivienda")
    assert iieg =~ "IIEG. (2024)"
    assert eic =~ "Datos de 2025."

    assert [_, ce] = apa(lleno, "comercio")
    assert ce =~ "Censos Económicos 2024 [Conjunto de datos]"
    assert ce =~ "Datos de 2023."

    assert [sesnsp] = apa(lleno, "seguridad")
    assert sesnsp =~ "Datos de 2025."

    assert [imss, enoe] = apa(lleno, "laboral")
    assert imss =~ "Datos de septiembre de 2026."
    assert enoe =~ "Datos de segundo trimestre de 2026."

    assert [efipem, cngmd] = apa(lleno, "hacienda")
    assert efipem =~ "Finanzas Públicas Estatales y Municipales (EFIPEM)"
    assert cngmd =~ "Datos de 2024."

    assert length(apa(lleno, "servicios")) == 4
    assert [enigh] = apa(lleno, "consumo")
    assert enigh =~ "ENIGH) 2024"

    # Sin anexos: solo la fuente principal; sin nada, nada (y nunca "Datos de .").
    vacio = %{"zona" => @zona}
    assert [_] = apa(vacio, "demografia")
    assert [_] = apa(vacio, "vivienda")
    assert [sesnsp] = apa(vacio, "seguridad")
    refute sesnsp =~ "Datos de"
    assert apa(vacio, "laboral") == []
    assert apa(vacio, "hacienda") == []
    assert apa(vacio, "otro") == []
  end

  describe "en la pantalla" do
    setup :register_and_log_in_user

    test "Cómo citar abre al pie del documento con el enlace a él", %{conn: conn} do
      Req.Test.stub(Mapo.MapoCore, fn conn ->
        case conn.request_path do
          "/zona/resolver" ->
            Req.Test.json(conn, @zona)

          "/perfil_zona" ->
            Req.Test.json(conn, %{"zona" => @zona, "agebs" => 0, "localidades" => 0})

          "/perfil_zona/ambiente" ->
            Req.Test.json(conn, %{"error" => true})
        end
      end)

      {:ok, lv, _html} = live(conn, ~p"/perfil?zona=mun:14039")
      render_async(lv)

      html = lv |> element("#citar-demografia") |> render_click()
      assert html =~ "INEGI. (2021). Censo de Población y Vivienda 2020"
      assert has_element?(lv, "#cita-demografia-enlace", "/perfil?zona=mun:14039#doc-demografia")

      lv |> element("#citar-vivienda") |> render_click()
      refute has_element?(lv, "#cita-demografia")
      assert has_element?(lv, "#cita-vivienda")

      lv |> element("#citar-vivienda") |> render_click()
      refute has_element?(lv, "#cita-vivienda")
    end
  end
end
