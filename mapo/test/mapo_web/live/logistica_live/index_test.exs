defmodule MapoWeb.LogisticaLive.IndexTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  setup :register_and_log_in_user

  @cdmx %{"lat" => 19.4326, "lon" => -99.1332}
  @puebla %{"lat" => 19.0414, "lon" => -98.2063}
  @toluca %{"lat" => 19.2826, "lon" => -99.6557}

  defp con_paradas(conn, puntos) do
    {:ok, lv, _html} = live(conn, ~p"/logistica")
    Enum.each(puntos, &render_hook(lv, "poner", &1))
    lv
  end

  # Contesta como mapo_core y manda a este proceso lo que le pidieron.
  defp stub_vrp(rutas, extra \\ %{}) do
    yo = self()

    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/vrp/calcular"
      {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
      send(yo, {:solicitud, Jason.decode!(cuerpo)})

      Req.Test.json(
        conn,
        Map.merge(
          %{
            "rutas" => rutas,
            "distancia_total_km" => rutas |> Enum.map(& &1["distancia_km"]) |> Enum.sum(),
            "metodo" => "linea_recta_aproximada",
            "totales" => %{
              "combustible" => %{
                "costo" => 0,
                "costo_min" => 0,
                "costo_max" => 0,
                "rutas_sin_costo" => 0
              },
              "casetas" => nil,
              "km_cuota" => nil
            },
            "omitidas" => []
          },
          extra
        )
      )
    end)
  end

  defp ruta(vehiculo, orden, km, extra \\ %{}),
    do:
      Map.merge(
        %{
          "vehiculo_id" => vehiculo,
          "orden_paradas" => orden,
          "distancia_km" => km,
          "minutos" => 75.0,
          "carga" => 1,
          "geometria" => nil,
          "km_cuota" => nil,
          "casetas" => nil,
          "libre" => nil,
          "combustible" => nil
        },
        extra
      )

  defp calcular(lv) do
    lv |> element("button", "Calcular rutas") |> render_click()
    html = render_async(lv)
    assert_received {:solicitud, solicitud}
    {html, solicitud}
  end

  test "mounts with an empty hoja de ruta", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/logistica")

    assert html =~ "Sin paradas. La primera que pongas será el depósito."
    assert html =~ "0 paradas"
  end

  test "the first point is depósito 1 and the next ones are numbered", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    assert has_element?(lv, "[data-fila='1'] .pin.deposito", "D1")
    assert has_element?(lv, "[data-fila='2'] .pin.pendiente", "2")
    assert render(lv) =~ "1 paradas"

    assert_push_event(lv, "paradas", %{
      paradas: [
        %{id: 1, deposito: true, etiqueta: "D1"},
        %{id: 2, deposito: false, ruta: nil, demanda: 1}
      ]
    })
  end

  test "points that are not numbers are ignored", %{conn: conn} do
    lv = con_paradas(conn, [%{"lat" => "x", "lon" => nil}])

    assert render(lv) =~ "Sin paradas"
  end

  test "a parada keeps its number when an earlier one is removed", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])

    lv |> element("[data-fila='2'] .quitar") |> render_click()

    refute has_element?(lv, "[data-fila='2']")
    assert has_element?(lv, "[data-fila='3'] .pin", "3")
  end

  test "removing the only depósito makes the next parada the depósito", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])

    lv |> element("[data-fila='1'] .quitar") |> render_click()

    assert has_element?(lv, "[data-fila='2'] .pin.deposito", "D1")
  end

  test "demanda goes up and down from the hoja, never below zero", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    lv |> element("[data-fila='2'] button[aria-label^='Más']") |> render_click()
    assert has_element?(lv, "[data-fila='2'] output", "2")

    for _ <- 1..3, do: render_click(lv, "demanda", %{"campo" => "2", "d" => "-1"})
    assert has_element?(lv, "[data-fila='2'] output", "0")
  end

  test "dragging a marker moves the parada", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    render_hook(lv, "mover", %{"id" => 2, "lat" => 20.0, "lon" => -98.5})

    assert render(lv) =~ "20.0000, -98.5000"
  end

  test "volver_deposito adds a second depósito and the fleet can leave from it", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])

    render_hook(lv, "volver_deposito", %{"id" => 3})

    assert has_element?(lv, "[data-fila='3'] .pin.deposito", "D2")
    assert has_element?(lv, "select[name='g[dep]'] option[value='2']", "D2")
    assert render(lv) =~ "1 paradas"

    render_hook(lv, "dejar_deposito", %{"id" => 3})
    assert has_element?(lv, "[data-fila='3'] .pin", "3")
    refute has_element?(lv, "select[name='g[dep]']")
  end

  test "the fleet goes by groups: how many, capacity and type", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/logistica")

    render_click(lv, "grupo_paso", %{"campo" => "n:1", "d" => "1"})
    render_click(lv, "grupo_paso", %{"campo" => "cap:1", "d" => "-1"})
    assert has_element?(lv, "[data-grupo='1'] output[aria-label='cuántos']", "2")
    assert has_element?(lv, "[data-grupo='1'] output[aria-label='capacidad de cada uno']", "95")

    render_click(lv, "agregar_grupo", %{})
    assert has_element?(lv, "[data-grupo='2']")
    assert render(lv) =~ "Flota: 3 vehículos"

    # Otro tipo trae su capacidad y rendimiento de partida.
    lv |> form("#grupo-2", g: %{tipo: "camion2"}) |> render_change(%{"g" => %{"id" => "2"}})
    assert has_element?(lv, "[data-grupo='2'] output[aria-label='capacidad de cada uno']", "400")
    assert has_element?(lv, "#grupo-2-rend[value='5.0']")
  end

  test "calcular sends the fleet with its depósito and groups the paradas by vehículo", %{
    conn: conn
  } do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])
    render_click(lv, "grupo_paso", %{"campo" => "n:1", "d" => "1"})

    combustible = %{
      "costo" => 520.4,
      "costo_min" => 520.4,
      "costo_max" => 520.4,
      "producto" => "regular",
      "precio" => 23.99
    }

    casetas = %{
      "casetas" => [%{"cruza" => true}, %{"cruza" => true}],
      "min" => 89.0,
      "max" => 120.0,
      "sin_tarifa" => 1,
      "cerca" => 0
    }

    stub_vrp(
      [
        ruta(0, [0, 2, 1, 0], 250.5, %{
          "combustible" => combustible,
          "casetas" => casetas,
          "km_cuota" => 80.2,
          "libre" => %{"km" => 280.5, "minutos_manejo" => 200.0, "minutos_manejo_cuota" => 150.0}
        }),
        ruta(1, [0, 0], 0.0)
      ],
      %{"metodo" => "carretera_real"}
    )

    {html, solicitud} = calcular(lv)

    assert [
             %{
               "deposito" => 0,
               "tipo" => "van",
               "clase" => "automovil",
               "rendimiento_km_l" => 8.0
             },
             _
           ] =
             solicitud["vehiculos"]

    assert hd(solicitud["paradas"])["demanda"] == 0
    assert Enum.at(solicitud["paradas"], 1)["servicio_min"] == 5

    assert html =~ "Vehículo A · Camioneta"
    refute html =~ "Vehículo B"
    assert html =~ "Carretera real · OSRM"
    assert html =~ "250.5"
    assert html =~ "Gasolina regular $520"
    assert html =~ "casetas $89 a $120 · 1 caseta de 2 sin tarifa abierta"
    assert html =~ "Sin cuotas: 280.5 km (+30.0), +50 min de manejo"
    assert has_element?(lv, "[data-fila='3'] .pin:not(.pendiente)")

    assert_push_event(lv, "rutas", %{rutas: [%{geometria: nil, puntos: [_, _, _, _]}]})
    assert_push_event(lv, "paradas", %{vigente: true})
  end

  test "what does not fit comes back with its reason", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])

    stub_vrp([ruta(0, [0, 1, 0], 120.0)], %{
      "omitidas" => [%{"parada" => 2, "motivo" => "ir, atenderla y volver pasa de la jornada"}]
    })

    {html, _} = calcular(lv)

    assert html =~ "No entraron"
    assert has_element?(lv, ".omitidas [data-fila='3'] .motivo", "pasa de la jornada")
    assert_push_event(lv, "paradas", %{paradas: [_, %{omitida: false}, %{id: 3, omitida: true}]})
  end

  test "jornada, servicio and sin cuotas go to mapo_core", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    lv
    |> form("#opciones", op: %{jornada_h: "8", servicio: "12", sin_cuotas: "true"})
    |> render_change()

    stub_vrp([ruta(0, [0, 1, 0], 120.0)])
    {html, solicitud} = calcular(lv)

    assert solicitud["jornada_min"] == 480
    assert solicitud["evitar_cuotas"] == true
    assert Enum.at(solicitud["paradas"], 1)["servicio_min"] == 12
    assert html =~ "jornada de 8 h"
  end

  test "a parada can have a ventana and say which vehicles can reach it", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])
    render_click(lv, "agregar_grupo", %{})

    render_hook(lv, "ventana", %{"id" => 2, "ini" => "09:00", "fin" => "13:30"})
    render_hook(lv, "tipo_parada", %{"id" => 2, "tipo" => "van"})

    assert has_element?(lv, "[data-fila='2'] .condiciones", "de 09:00 a 13:30 · solo moto")

    stub_vrp([ruta(1, [0, 1, 0], 10.0)])
    {_html, solicitud} = calcular(lv)

    assert %{"ventana_inicio_min" => 540, "ventana_fin_min" => 810, "tipos" => ["moto"]} =
             Enum.at(solicitud["paradas"], 1)

    # Una ventana al revés o vacía la quita.
    render_hook(lv, "ventana", %{"id" => 2, "ini" => "14:00", "fin" => "10:00"})
    refute has_element?(lv, "[data-fila='2'] .condiciones", "de 14:00")
  end

  test "a depósito without vehicles does not go to mapo_core", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])
    render_hook(lv, "volver_deposito", %{"id" => 3})

    stub_vrp([ruta(0, [0, 1, 0], 120.0)])
    {_html, solicitud} = calcular(lv)

    assert length(solicitud["paradas"]) == 2
  end

  test "editing after calcular keeps the rutas but asks to recalculate", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])
    stub_vrp([ruta(0, [0, 1, 0], 12.5)], %{"metodo" => "carretera_real"})

    {html, _} = calcular(lv)
    assert html =~ "Carretera real · OSRM"
    assert has_element?(lv, "button[disabled]", "Recalcular rutas")

    render_hook(lv, "poner", @toluca)

    assert render(lv) =~ "Cambiaste paradas"
    assert has_element?(lv, ".sin-ruta [data-fila='3']")
    refute has_element?(lv, "button[disabled]", "Recalcular rutas")
    assert_push_event(lv, "paradas", %{vigente: false})
  end

  test "calcular with only the depósito shows a flash", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx])

    assert render_click(lv, "calcular", %{}) =~ "Agrega al menos 2 paradas"
  end

  test "calcular with a 422 shows the detail message", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    Req.Test.stub(Mapo.MapoCore, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(
        422,
        Jason.encode!(%{
          "detail" => "No se encontro una solucion factible con esas restricciones."
        })
      )
    end)

    lv |> element("button", "Calcular rutas") |> render_click()

    assert render_async(lv) =~ "No se encontro una solucion factible"
  end

  test "limpiar empties the hoja and the rutas", %{conn: conn} do
    lv = con_paradas(conn, [@cdmx, @puebla])

    lv |> element("button", "Limpiar") |> render_click()

    assert render(lv) =~ "Sin paradas"
    assert_push_event(lv, "rutas", %{rutas: []})
  end

  describe "zona de reparto" do
    @zona %{
      "clave" => "mun:14039",
      "tipo" => "municipios",
      "nombre" => "Guadalajara",
      "geojson" => %{"type" => "Polygon", "coordinates" => []},
      "municipios" => [%{"cvegeo" => "14039", "nombre" => "Guadalajara"}]
    }

    defp en_zona(conn) do
      {:ok, lv, _html} = live(conn, ~p"/logistica")
      lv |> element("#modo-zona") |> render_click()
      lv
    end

    test "a click puts the depósito instead of a parada", %{conn: conn} do
      lv = en_zona(conn)

      render_hook(lv, "poner", @cdmx)

      assert render(lv) =~ "Depósito en 19.4326, -99.1332"
      assert_push_event(lv, "entregas", %{deposito: [-99.1332, 19.4326]})
      lv |> element("#modo-paradas") |> render_click()
      assert render(lv) =~ "Sin paradas"
    end

    test "simular asks for the zona and the depósito first", %{conn: conn} do
      lv = en_zona(conn)

      assert has_element?(lv, "#reparto-form button[disabled]", "Simular el reparto")
      assert render_submit(lv, "simular", %{"zona" => %{"entregas" => "50"}}) =~ "Elige una zona."
    end

    test "simular shows vehicles and costs as ranges between draws", %{conn: conn} do
      lv = en_zona(conn)
      send(lv.pid, {:zona_elegida, @zona})
      render_hook(lv, "poner", %{"lat" => 20.7, "lon" => -103.4})
      yo = self()

      Req.Test.stub(Mapo.MapoCore, fn conn ->
        assert conn.request_path == "/vrp/zona"
        {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
        send(yo, {:solicitud, Jason.decode!(cuerpo)})

        sorteo = fn n, km ->
          %{
            "sorteo" => n,
            "metodo" => "carretera_real",
            "entregas" => 3,
            "vehiculos" => 1,
            "km" => km,
            "sin_flota" => 0,
            "puntos" => [[-103.41, 20.71], [-103.42, 20.72], [-103.43, 20.73]],
            "rutas" => [
              %{
                "orden_paradas" => [0, 1, 2, 0],
                "geometria" => nil,
                "combustible" => %{
                  "producto" => "regular",
                  "precio" => 23.99,
                  "lugar" => "Jalisco",
                  "fecha" => "2026-11-26"
                }
              }
            ]
          }
        end

        Req.Test.json(conn, %{
          "sorteos" => [sorteo.(1, 30.2), sorteo.(2, 34.8)],
          "universo" => 398_965,
          "zona" => %{"clave" => "mun:14039", "nombre" => "Guadalajara"},
          "filtro" => nil,
          "resumen" => %{
            "vehiculos" => [1, 1],
            "km" => [30.2, 34.8],
            "minutos_max" => [95.0, 110.0],
            "atendidas" => [2, 3],
            "fuera_de_alcance" => [0, 1],
            "km_cuota" => [0.0, 0.0],
            "combustible" => [90.5, 104.3],
            "casetas_min" => [0.0, 0.0],
            "casetas_max" => [0.0, 0.0],
            "casetas_sin_tarifa" => [0, 0]
          }
        })
      end)

      lv
      |> form("#reparto-form", zona: %{entregas: "3", jornada_h: "8"})
      |> render_submit()

      html = render_async(lv)
      assert_received {:solicitud, solicitud}

      assert %{
               "zona" => "mun:14039",
               "entregas" => 3,
               "jornada_min" => 480,
               "deposito_lat" => 20.7
             } =
               solicitud

      assert html =~ "2 sorteos de 3 entregas"
      assert html =~ "30 a 35"
      assert html =~ "$91 a $104"
      assert html =~ "0 a 1 fuera de alcance"
      assert html =~ "398,965 viviendas habitadas"
      assert html =~ "Gasolina regular a $23.99 el litro, mediana de Jalisco"
      # El sorteo 1 en el plano: la entrega 3 no entró en la ruta.
      assert_push_event(lv, "entregas", %{puntos: [[_, _, 0], [_, _, 0], [_, _, -1]]})
    end
  end

  test "descargar sale con rutas calculadas, con nombre, km y minutos para la leyenda", %{
    conn: conn
  } do
    lv = con_paradas(conn, [@cdmx, @puebla, @toluca])
    refute has_element?(lv, "#abrir-lamina")
    stub_vrp([ruta(0, [0, 2, 1, 0], 250.5)])
    calcular(lv)

    assert has_element?(lv, "#abrir-lamina")
    assert_push_event(lv, "rutas", %{rutas: [%{nombre: "A, " <> _, km: 250.5}]})
    render_hook(lv, "lamina", %{})
    assert_reply(lv, %{lugar: "Hoja de ruta", fuentes: [osm]})
    assert osm =~ "OpenStreetMap"
  end
end
