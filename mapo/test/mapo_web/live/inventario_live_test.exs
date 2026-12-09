defmodule MapoWeb.InventarioLiveTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  setup :register_and_log_in_user

  @catalogo %{
    "temas" => ["Población y territorio", "Salud"],
    "fuentes" => [
      %{
        "clave" => "censo_ageb",
        "nombre" => "Censo 2020 por AGEB urbana",
        "tema" => "Población y territorio",
        "origen" => "INEGI",
        "nivel" => "ageb",
        "unidad" => nil,
        "nota" => nil
      },
      %{
        "clave" => "codigos_postales",
        "nombre" => "Códigos postales con polígono",
        "tema" => "Población y territorio",
        "origen" => "SEPOMEX",
        "nivel" => "registros",
        "unidad" => "códigos postales",
        "nota" => nil
      },
      %{
        "clave" => "clues",
        "nombre" => "Establecimientos de salud (CLUES)",
        "tema" => "Salud",
        "origen" => "Secretaría de Salud",
        "nivel" => "registros",
        "unidad" => "establecimientos",
        "nota" => nil
      },
      %{
        "clave" => "morbilidad",
        "nombre" => "Enfermedades de origen hídrico",
        "tema" => "Salud",
        "origen" => "Secretaría de Salud",
        "nivel" => "estado",
        "unidad" => nil,
        "nota" => nil
      }
    ]
  }

  defp fila(clave, alcance, extra \\ %{}),
    do:
      Map.merge(
        %{
          "clave" => clave,
          "alcance" => alcance,
          "con" => nil,
          "total" => nil,
          "cargada" => nil,
          "en_estado" => nil
        },
        extra
      )

  defp ficha("14", "039") do
    %{
      "lugar" => %{
        "cve_ent" => "14",
        "cve_mun" => "039",
        "nombre" => "Guadalajara",
        "estado" => "Jalisco"
      },
      "temas" => @catalogo["temas"],
      "calculado_en" => "2026-12-07T10:00:00+00:00",
      "fuentes" => [
        fila("censo_ageb", "lugar", %{"con" => 431, "total" => 434, "cargada" => "2026-12-04"}),
        fila("clues", nil, %{"en_estado" => true}),
        fila("morbilidad", "estado", %{"con" => 1, "total" => 1}),
        fila("codigos_postales", "estado", %{"con" => 1295})
      ]
    }
  end

  defp ficha(nil, nil) do
    %{
      "lugar" => %{"cve_ent" => nil, "cve_mun" => nil, "nombre" => "México", "estado" => nil},
      "temas" => @catalogo["temas"],
      "calculado_en" => nil,
      "fuentes" => [
        fila("censo_ageb", "lugar", %{"con" => 32, "total" => 32}),
        fila("clues", nil),
        fila("morbilidad", "lugar", %{"con" => 31, "total" => 32}),
        fila("codigos_postales", "lugar", %{"con" => 32, "total" => 32})
      ]
    }
  end

  setup do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      q = Plug.Conn.fetch_query_params(conn).query_params

      case conn.request_path do
        "/inventario/catalogo" ->
          Req.Test.json(conn, @catalogo)

        "/inventario/lugar" ->
          Req.Test.json(conn, ficha(q["cve_ent"], q["cve_mun"]))

        "/inventario/cobertura" ->
          Req.Test.json(conn, %{
            "fuente" => q["fuente"],
            "nivel" => "ageb",
            "pais" => nil,
            "lugares" => %{}
          })

        geo when geo in ["/geo/estados", "/geo/municipios"] ->
          Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
      end
    end)

    :ok
  end

  test "el país: cada fuente en cuántos estados, y lo que no está cargado", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos")
    html = render_async(view)

    assert html =~ "Datos de México"
    assert has_element?(view, "#fuente-censo_ageb .inv-estado", "En 32 de 32 estados")
    assert has_element?(view, "#fuente-clues .inv-falta .inv-estado", "No cargada")
    assert has_element?(view, "#fuente-morbilidad .inv-estado", "En 31 de 32 estados")
    # Las opciones del selector van por tema.
    assert has_element?(view, ~s|#fuente optgroup[label="Salud"] option[value="clues"]|)
    # En el país, los enlaces a las vistas van sin zona.
    assert has_element?(
             view,
             ~s|#fuente-censo_ageb .inv-acciones a[href="/perfil"]|,
             "Abrir en Perfil"
           )

    assert has_element?(view, ~s|#fuente-censo_ageb .inv-acciones a[href="/mapa?ver=coropleta"]|)
  end

  test "un municipio: parte de sus AGEB, lo del estado y lo que falta aquí", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos?fuente=clues&lugar=14039")
    render_async(view)

    assert has_element?(view, "#t-hoja", "Datos de Guadalajara")
    assert has_element?(view, "#migas a", "Jalisco")
    assert has_element?(view, "#fuente-censo_ageb .inv-estado", "431 de 434 AGEB urbanas (99 %)")

    assert has_element?(
             view,
             "#fuente-censo_ageb .procedencia",
             "INEGI, cargada el 4 de diciembre de 2026"
           )

    assert has_element?(view, "#fuente-clues .inv-estado", "Sin dato aquí; sí hay en el estado")
    assert has_element?(view, "#fuente-morbilidad .inv-estado", "Del estado entero")

    assert has_element?(
             view,
             "#fuente-codigos_postales .inv-estado",
             "1,295 códigos postales en el estado"
           )

    assert has_element?(view, ~s|#fuente-clues button[aria-pressed="true"]|)

    # Dónde se usa: abre la vista ya en el municipio; sin dato aquí, sin enlaces.
    assert has_element?(
             view,
             ~s|#fuente-censo_ageb .inv-acciones a[href="/perfil?zona=mun%3A14039"]|,
             "Abrir en Perfil"
           )

    assert has_element?(
             view,
             ~s|#fuente-censo_ageb .inv-acciones a[href="/mapa?ver=coropleta&zona=mun%3A14039"]|
           )

    assert has_element?(view, "#fuente-morbilidad .inv-acciones a", "Abrir en Perfil")
    refute has_element?(view, "#fuente-clues .inv-acciones a")
    refute has_element?(view, "#fuente-codigos_postales .inv-acciones a")
  end

  test "elegir otra fuente y tocar un lugar cambian la URL", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos")
    render_async(view)

    view |> element("#fuente-clues button") |> render_click()
    assert_patch(view, ~p"/datos?#{[fuente: "clues"]}")

    render_hook(view, "elegir", %{"clave" => "14039"})
    assert_patch(view, ~p"/datos?#{[fuente: "clues", lugar: "14039"]}")
  end

  test "una fuente o un lugar inválidos caen en lo de inicio", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos?fuente=x;DROP&lugar=1a")
    render_async(view)

    assert has_element?(view, ~s|#fuente-censo_ageb button[aria-pressed="true"]|)
    assert has_element?(view, "#t-hoja", "Datos de México")
  end

  test "la tabla de fuentes: cada fuente con su tema, lo de aquí y sus capas", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos?#{[ver: "fuentes", lugar: "14039"]}")
    render_async(view)

    assert has_element?(view, ~s|.inv-vistas a[aria-current="page"]|, "Tabla de fuentes")
    assert has_element?(view, "#fila-censo_ageb .inv-pastilla", "431 de 434 AGEB urbanas")
    assert has_element?(view, "#fila-censo_ageb .inv-tema-chico", "Población y territorio")
    # Las capas que la leen, y el menú con los mapas de cada una, ya en el municipio.
    assert has_element?(view, "#fila-censo_ageb .inv-capa-chica", "Censo por AGEB")

    assert has_element?(
             view,
             ~s|a#abrir-censo_ageb[href="/mapa?ver=coropleta&zona=mun%3A14039"]|,
             "Abrir en el mapa"
           )

    # CLUES la dibujan /mapa y /accesibilidad, servicio por servicio.
    assert has_element?(
             view,
             ~s|#abrir-clues a[href="/accesibilidad?servicio=hospital_publico&zona=mun%3A14039"]|
           )

    assert has_element?(view, "#fila-morbilidad", "Sin capa")
    assert has_element?(view, ".inv-resumen", "4 fuentes")
    refute has_element?(view, "#ficha")
  end

  test "la tabla de capas: por grupo, con sus fuentes y lo que falta aquí", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos?#{[ver: "capas", lugar: "14039"]}")
    render_async(view)

    assert has_element?(view, "#grupo-acetatos .inv-grupo", "Acetatos de /mapa")

    assert has_element?(
             view,
             "#grupo-servicios #capa-servicio-hospital_publico",
             "Hospital público"
           )

    # CLUES no tiene dato en el municipio: su botón sale en gris.
    assert has_element?(
             view,
             "#capa-servicio-hospital_publico .inv-fuente-chica.inv-falta",
             "Establecimientos de salud (CLUES)"
           )

    assert has_element?(view, "#capa-isocrona", "OSRM, calculada al momento")

    # Una capa que solo dibuja /mapa va directo; un peligro, también a /riesgos.
    assert has_element?(
             view,
             ~s|a#abrir-coropleta[href="/mapa?ver=coropleta&zona=mun%3A14039"]|
           )

    assert has_element?(
             view,
             ~s|details#abrir-peligro-fuego a[href="/riesgos?peligro=fuego&zona=mun%3A14039"]|,
             "Riesgos, solo este peligro"
           )

    assert has_element?(view, ~s|details#abrir-riesgos a[href="/riesgos?zona=mun%3A14039"]|)

    view |> element("#capa-coropleta .inv-fuente-chica") |> render_click()
    assert_patch(view, ~p"/datos?#{[fuente: "censo_ageb", lugar: "14039", ver: "capas"]}")

    # En el país, sin zona.
    {:ok, view, _html} = live(conn, ~p"/datos?#{[ver: "capas"]}")
    render_async(view)
    assert has_element?(view, ~s|details#abrir-riesgos a[href="/riesgos"]|)
    assert has_element?(view, ~s|a#abrir-coropleta[href="/mapa?ver=coropleta"]|)
  end

  test "el filtro por tema deja solo ese tema y va en la URL", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/datos")
    render_async(view)

    view |> element(".inv-tema-boton", "Salud") |> render_click()
    assert_patch(view, ~p"/datos?#{[fuente: "censo_ageb", tema: "Salud"]}")

    assert has_element?(view, "#tema-salud")
    refute has_element?(view, "#tema-poblacion-y-territorio")
    assert has_element?(view, ~s|.inv-tema-boton[aria-current="true"]|, "Salud")

    # Un tema que no existe se ignora.
    {:ok, view, _html} = live(conn, ~p"/datos?#{[tema: "Nada"]}")
    render_async(view)
    assert has_element?(view, "#tema-salud")
    assert has_element?(view, "#tema-poblacion-y-territorio")
  end
end
