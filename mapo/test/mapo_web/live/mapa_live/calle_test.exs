defmodule MapoWeb.MapaLive.CalleTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  defp lugar(cvegeo, nivel, v, pob) do
    %{
      "type" => "Feature",
      "properties" => %{
        "cvegeo" => cvegeo,
        "nivel" => nivel,
        "valor_choropleth" => v,
        "pobtot" => pob
      },
      "geometry" => %{
        "type" => "Polygon",
        "coordinates" => [[[-103.4, 20.6], [-103.39, 20.6], [-103.39, 20.61], [-103.4, 20.6]]]
      }
    }
  end

  defp mapo_core(conn) do
    case {conn.request_path, conn.params["indicador"]} do
      {"/caminabilidad", "banqueta"} ->
        assert conn.params["zona"] == "mun:14039"

        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" => [
            lugar("1403900010010001", "manzana", 100, 80),
            lugar("1403900010010002", "manzana", 100, nil),
            lugar("1403900010010003", "manzana", 40, 20),
            lugar("1403900010010004", "manzana", nil, 5)
          ]
        })

      {"/caminabilidad", "cruces"} ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" =>
            for(
              {c, v} <- [{"1", 60.0}, {"2", 158.0}, {"3", 284.0}],
              do: lugar("140390001001" <> c, "ageb", v, nil)
            )
        })

      {"/caminabilidad", sombra}
      when sombra in [
             "sombra_dic_09",
             "sombra_total_dic_09",
             "sombra_total_jun_12",
             "sombra_total_dic_12",
             "sombra_total_jun_15"
           ] ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" =>
            for(
              {c, v} <- [{"1", 5.0}, {"2", 30.0}, {"3", 80.0}],
              do: lugar("140390001001000" <> c, "manzana", v, 10)
            )
        })

      {"/caminabilidad", metros} when metros in ["alumbrado_calle", "copa"] ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" =>
            for(
              {c, v} <- [{"1", 0.0}, {"2", 30.0}, {"3", 100.0}, {"4", 12.0}],
              do: lugar("140390001001000" <> c, "manzana", v, 10)
            )
        })

      {"/caminabilidad", "banqueta_metros"} ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" =>
            for(
              {c, v} <- [{"1", 0.0}, {"2", 75.0}, {"3", 100.0}],
              do: lugar("140390001001000" <> c, "manzana", v, 10)
            )
        })

      {"/caminabilidad", "temperatura"} ->
        conn
        |> Plug.Conn.put_status(422)
        |> Req.Test.json(%{
          "detail" => "la zona tiene 41,000 manzanas; el tope es 30,000, elige una más chica"
        })

      {"/fuentes/carga", _} ->
        Req.Test.json(conn, %{"cargada" => "2026-12-06"})

      {"/caminabilidad/metropolis", _} ->
        Req.Test.json(conn, %{
          "metropolis" => [%{"nombre" => "Campeche"}, %{"nombre" => "Guadalajara"}],
          "localidades" => [
            %{"estado" => "Jalisco", "cuantas" => 1210, "grandes" => ["Arandas", "Tequila"]},
            %{"estado" => "Tlaxcala", "cuantas" => 3, "grandes" => []}
          ]
        })

      {"/caminabilidad/centro", _} ->
        assert conn.params["zona"] == "mun:14039"
        assert conn.params["oeste"] == "-103.5"
        Req.Test.json(conn, %{"centro" => [-103.29, 20.69]})

      {"/perfil_zona/clima_hora", _} ->
        assert conn.params["zona"] == "mun:14039"

        Req.Test.json(conn, %{
          "horas" => %{
            "dic_09" => %{"de" => 45, "rumbo" => "del noreste", "ms" => 2.0, "t" => 14.26},
            "jun_16" => %{"t" => 27.0, "nubes" => 58},
            "dic_22" => %{"t" => 9.5}
          },
          "nivel" => "municipio",
          "anios" => 30
        })
    end
  end

  test "los frentes van en tres clases fijas con su gente, su cita y su enlace", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    html = lv |> form("#calle_capa_form", calle_capa: %{indicador: "banqueta"}) |> render_submit()

    # Una manzana sin población publicada no se cuenta como cero personas.
    assert html =~ "Todos los frentes: 2 manzanas, 80 personas"
    assert html =~ "Algunos frentes: 1 manzanas, 20 personas"
    assert html =~ "Sin dato: 1 manzanas"
    refute html =~ "Ningún frente:"

    assert_push_event(lv, "capa_calle", %{
      activa: true,
      titulo: "Banqueta",
      unidad: "% de los frentes",
      escala: %{cortes: [0.5, 99.5]}
    })

    assert_patch(lv) =~ "calle=banqueta"
    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Banqueta por manzana, Guadalajara")
    assert has_element?(lv, "#cita-calle", "entorno urbano")

    render_click(lv, "quitar_calle", %{})
    assert_push_event(lv, "capa_calle", %{activa: false})
  end

  test "lo de AGEB va en cuantiles con su rango y cita OSM", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "cruces"}})
    html = lv |> element("#cinta-calle") |> render()
    assert html =~ "AGEB"
    refute html =~ "personas"
    assert_push_event(lv, "capa_calle", %{activa: true, titulo: "Cruces de calles por km²"})
    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "OpenStreetMap")
  end

  test "la sombra va en cortes fijos y cita a Google", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)

    html =
      render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "sombra_dic_09"}})

    assert html =~ "Frentes de manzana (censo 2020)"

    assert_push_event(lv, "capa_calle", %{
      titulo: "Sombra en la banqueta, diciembre, 9 h",
      escala: %{cortes: [10, 25, 50, 75]}
    })

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Open Buildings")
  end

  test "la sombra de todo junto pide su clave, cita a sus tres fuentes y vuelve del enlace",
       %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)

    # En "Qué" la sombra es una sola opción: al elegirla aparece de qué (todo junto de
    # entrada); la hora (diciembre a las 9 h de entrada) no tiene selector: la da la barra.
    refute has_element?(lv, ~s|#calle_capa_form option[value="sombra_dic_09"]|)

    html =
      lv
      |> form("#calle_capa_form", calle_capa: %{indicador: "sombra"})
      |> render_change()

    assert html =~ "Sombra de"

    assert has_element?(
             lv,
             ~s|#calle_capa_form input[type="hidden"][name="calle_capa[hora]"][value="dic_09"]|
           )

    refute has_element?(lv, ~s|#calle_capa_form select[name="calle_capa[hora]"]|)

    lv
    |> form("#calle_capa_form", calle_capa: %{indicador: "sombra", de: "total", hora: "dic_09"})
    |> render_submit()

    assert_push_event(lv, "capa_calle", %{
      titulo: "Sombra de todo en la banqueta, diciembre, 9 h",
      escala: %{cortes: [10, 25, 50, 75]}
    })

    assert_patch(lv) =~ "calle=sombra_total_dic_09"
    lv |> element("#citar-calle") |> render_click()

    for fuente <- ["Open Buildings", "Canopy Height", "Copernicus DEM"],
        do: assert(has_element?(lv, "#cita-calle", fuente))

    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&calle=sombra_total_dic_09")

    assert_push_event(lv, "capa_calle", %{titulo: "Sombra de todo en la banqueta, diciembre, 9 h"})

    assert has_element?(
             lv,
             ~s|#calle_capa_form select[name="calle_capa[de]"] option[value="total"][selected]|
           )

    assert has_element?(
             lv,
             ~s|#calle_capa_form select[name="calle_capa[indicador]"] option[value="sombra"][selected]|
           )

    # Sin 3D, la temporada y la barra de la sombra puesta, solo en sus tres horas.
    assert has_element?(lv, ~s|#calle_sol_form[data-marcas][data-mes="dic"][data-minuto="540"]|)
    refute has_element?(lv, "#calle_sol_form [data-recorrer]")

    lv |> form("#calle_sol_form", %{"mes" => "jun", "minuto" => "900"}) |> render_change()
    assert_push_event(lv, "capa_calle", %{titulo: "Sombra de todo en la banqueta, junio, 15 h"})
    ruta = assert_patch(lv)
    assert ruta =~ "calle=sombra_total_jun_15"
    refute ruta =~ "sol="
  end

  test "el alumbrado de la calle va en clases con nombre y cita al Marco",
       %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)

    html =
      render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "alumbrado_calle"}})

    assert html =~ "Calles en metros (censo 2020 y Marco Geoestadístico)"
    assert html =~ "Ninguna de sus calles: 1 manzanas"
    assert html =~ "Todas sus calles: 1 manzanas"

    assert_push_event(lv, "capa_calle", %{
      unidad: "% de los metros de calle",
      escala: %{cortes: [0.5, 49.5, 99.5]}
    })

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Marco Geoestadístico")

    # La copa: metros de cada 100 de banqueta, en cortes fijos (0, 30, 100 y 12).
    html = render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "copa"}})
    assert html =~ "Sin copa: 1 manzanas"
    assert html =~ "10 a 25 m de cada 100: 1 manzanas"
    assert html =~ "Más de la mitad: 1 manzanas"
    assert_push_event(lv, "capa_calle", %{unidad: "m de cada 100 m de banqueta bajo copa"})
  end

  test "la banqueta en metros va de su lado, en clases con nombre", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)

    html =
      render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "banqueta_metros"}})

    assert html =~ "Banqueta, de su lado"
    assert html =~ "En nada de su frente: 1 manzanas"
    assert html =~ "En la mitad o más: 1 manzanas"
    assert html =~ "En todo su frente: 1 manzanas"

    assert_push_event(lv, "capa_calle", %{
      unidad: "% de los metros de frente",
      escala: %{cortes: [0.5, 49.5, 99.5]}
    })

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Marco Geoestadístico")
  end

  test "el tope de manzanas se dice y un indicador fuera de catálogo no pide nada", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    html = render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "temperatura"}})
    assert html =~ "41,000 manzanas"

    lv = montar_con_municipio(conn, fn _conn -> raise "no debería llamarse" end)
    render_submit(lv, "mostrar_calle", %{"calle_capa" => %{"indicador" => "puntaje"}})
    refute has_element?(lv, "#citar-calle")
  end

  test "los edificios en 3D se prenden sin indicador, van al enlace y citan a Overture y Google",
       %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    html = render_click(lv, "edificios_3d", %{})
    assert_push_event(lv, "edificios_3d", %{activa: true})
    assert html =~ "Quitar edificios en 3D" and html =~ "error de 4.2 m"
    assert_patch(lv) =~ "edificios=1"

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Overture")
    assert has_element?(lv, "#cita-calle", "Open Buildings")

    render_click(lv, "edificios_3d", %{})
    assert_push_event(lv, "edificios_3d", %{activa: false})

    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&edificios=1")
    assert_push_event(lv, "edificios_3d", %{activa: true})
  end

  test "dice cuáles ciudades están medidas, sin cuenta y solo al pedirlo", %{conn: _} do
    Req.Test.stub(Mapo.MapoCore, &mapo_core/1)
    {:ok, lv, _html} = live(build_conn(), ~p"/mapa?ver=calle")
    refute has_element?(lv, "#calle-medidas", "Campeche")

    lv |> element("#calle-cuales") |> render_click()
    assert has_element?(lv, "#calle-medidas", "2 metrópolis:")
    assert has_element?(lv, "#calle-medidas p", "Campeche, Guadalajara.")
    assert has_element?(lv, "#calle-medidas p", "1,213 localidades fuera de ellas")
    assert has_element?(lv, "#calle-medidas li", "Jalisco (1,210):")
    assert has_element?(lv, "#calle-medidas li", "Arandas, Tequila.")
    assert has_element?(lv, "#calle-medidas li", "Tlaxcala (3).")

    lv |> element("#calle-cuales[aria-expanded=true]") |> render_click()
    refute has_element?(lv, "#calle-medidas", "Campeche")
  end

  test "al acercar el 3D desde lejos, contesta dónde vive gente; con basura, nada", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    render_click(lv, "edificios_3d", %{})

    vista = %{
      "lat" => 20.6,
      "lon" => -103.3,
      "oeste" => -103.5,
      "sur" => 20.5,
      "este" => -103.1,
      "norte" => 20.8
    }

    render_hook(lv, "centro_3d", vista)
    assert_reply(lv, %{centro: [-103.29, 20.69]})
    render_hook(lv, "centro_3d", %{vista | "lat" => "x"})
    assert_reply(lv, %{centro: nil})
  end

  test "la temporada y la hora del 3D salen solo con los edificios y van al enlace", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    refute has_element?(lv, "#calle_sol_form")

    render_click(lv, "edificios_3d", %{})
    assert_push_event(lv, "edificios_3d", %{activa: true, hora: "dic_09"})
    assert_push_event(lv, "clima_3d", %{horas: %{"dic_09" => %{"t" => 14.26}}})
    assert has_element?(lv, "#calle_sol_form input[name=mes][value=dic][checked]")
    assert has_element?(lv, "#calle_sol_form label", "Verano")
    assert has_element?(lv, "#calle_sol_marcas option[value='720']")
    assert has_element?(lv, "#calle_sol_form[data-minuto='540']")
    html = render(lv)
    assert html =~ "Sombra de los edificios" and html =~ "Recorrer el día"
    assert html =~ "14.3 °C a 2 m; viento a 10 m del noreste, 2.0 m/s."
    assert html =~ "Promedio de 30 años de ERA5 de diciembre a esa hora, por municipio"

    # Verano a las 15:45, con la temperatura de la hora más cercana.
    html = lv |> form("#calle_sol_form", %{"mes" => "jun", "minuto" => "945"}) |> render_change()
    assert_push_event(lv, "sol_3d", %{hora: "jun_1545"})
    assert_patch(lv) =~ "sol=jun_1545"
    assert html =~ "27.0 °C a 2 m; nubes en el 58 % del cielo."
    assert has_element?(lv, "#calle_sol_form[data-mes='jun'][data-minuto='945']")

    # Lo que manda la barra va en pasos de 5 minutos; fuera de rango, de temporada o del paso, nada.
    render_change(lv, "sol_3d", %{"sol" => "jun_2005"})
    assert_push_event(lv, "sol_3d", %{hora: "jun_2005"})

    for mala <- ["jun_2130", "jun_0912", "jul_09", "xyz_09", "jun_18x"] do
      render_change(lv, "sol_3d", %{"sol" => mala})
      refute_push_event(lv, "sol_3d", %{hora: ^mala})
    end

    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&edificios=1&sol=jun_15")
    assert_push_event(lv, "edificios_3d", %{activa: true, hora: "jun_15"})
    assert has_element?(lv, "#calle_sol_form input[name=mes][value=jun][checked]")
    assert has_element?(lv, "#calle_sol_form[data-minuto='900']")
  end

  test "la sombra puesta sigue la hora del 3D si es de las seis, con su de qué", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    sombra = %{"indicador" => "sombra_dic_09", "de" => "total"}
    render_submit(lv, "mostrar_calle", %{"calle_capa" => sombra})
    assert_push_event(lv, "capa_calle", %{encuadrar: true, acercar: true})
    render_click(lv, "edificios_3d", %{})
    assert_push_event(lv, "edificios_3d", %{activa: true, hora: "dic_09"})
    lv |> form("#calle_sol_form", %{"mes" => "jun", "minuto" => "720"}) |> render_change()
    # Solo cambia la hora: el plano se queda en el zoom del 3D, sin volver a la zona entera.
    assert_push_event(lv, "capa_calle", %{
      titulo: "Sombra de todo en la banqueta, junio, 12 h",
      encuadrar: false
    })

    assert_patch(lv) =~ "calle=sombra_total_jun_12"

    # Entre marcas, el acetato se queda en su hora y la leyenda lo dice.
    html = lv |> form("#calle_sol_form", %{"mes" => "jun", "minuto" => "750"}) |> render_change()
    assert_patch(lv) =~ "calle=sombra_total_jun_12&edificios=1&sol=jun_1230"
    assert html =~ "A esta hora no hay indicador: el acetato sigue en junio, 12 h."

    # Entre marcas, cambiar de temporada cambia el mes de la sombra y deja su hora.
    lv |> form("#calle_sol_form", %{"mes" => "dic", "minuto" => "750"}) |> render_change()

    assert_push_event(lv, "capa_calle", %{
      titulo: "Sombra de todo en la banqueta, diciembre, 12 h"
    })

    assert_patch(lv) =~ "calle=sombra_total_dic_12&edificios=1&sol=dic_1230"
  end

  test "el viento de ERA5 va con la hora, al enlace y a la cita", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    refute has_element?(lv, "button", "Viento")
    render_click(lv, "edificios_3d", %{})
    html = render_click(lv, "viento_3d", %{})
    assert_push_event(lv, "viento_3d", %{activo: true})
    assert html =~ "Todas las partículas llevan el rumbo de la zona"
    assert_patch(lv) =~ "viento=1"

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "ERA5 hourly data")

    # A una hora sin dato, lo dice.
    html = lv |> form("#calle_sol_form", %{"mes" => "jun", "minuto" => "960"}) |> render_change()
    assert html =~ "Sin viento de ERA5 a esa hora."

    render_click(lv, "viento_3d", %{})
    assert_push_event(lv, "viento_3d", %{activo: false})

    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&edificios=1&viento=1")
    assert_push_event(lv, "viento_3d", %{activo: true})
  end

  test "la noche apaga la barra, enciende el alumbrado y va al enlace y a la cita", %{conn: conn} do
    lv = montar_con_municipio(conn, &mapo_core/1)
    render_click(lv, "edificios_3d", %{})
    assert has_element?(lv, "#calle_sol_form button", "Noche")

    html = render_click(lv, "noche_3d", %{})
    assert_push_event(lv, "noche_3d", %{activa: true})
    assert_patch(lv) =~ "noche=1"
    assert has_element?(lv, "#calle_sol_form[data-noche]")
    assert has_element?(lv, "#calle_sol_form button", "Volver al día")
    refute html =~ "Recorrer el día"
    refute html =~ "Sombra de los edificios"
    assert html =~ "Calle con alumbrado, de cualquier lado"
    assert html =~ "viento de las 22 h."
    assert html =~ "9.5 °C a 2 m."

    lv |> element("#citar-calle") |> render_click()
    assert has_element?(lv, "#cita-calle", "Alumbrado de la calle por frente")

    render_click(lv, "noche_3d", %{})
    assert_push_event(lv, "noche_3d", %{activa: false})
    refute has_element?(lv, "#calle_sol_form[data-noche]")

    # Al quitar el 3D, la noche se va con él.
    render_click(lv, "noche_3d", %{})
    render_click(lv, "edificios_3d", %{})
    refute render(lv) =~ "Volver al día"

    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&edificios=1&noche=1")
    assert_push_event(lv, "edificios_3d", %{activa: true, noche: true})
    assert has_element?(lv, "#calle_sol_form[data-noche]")
  end

  test "el enlace pone el acetato", %{conn: conn} do
    stub_estados_y_municipio(&mapo_core/1)
    {:ok, lv, _html} = live(conn, ~p"/mapa?zona=mun:14039&calle=cruces")
    assert_push_event(lv, "capa_calle", %{activa: true, titulo: "Cruces de calles por km²"})
  end
end
