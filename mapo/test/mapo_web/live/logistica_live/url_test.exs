defmodule MapoWeb.LogisticaLive.UrlTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mapo.Mapas
  alias MapoWeb.LogisticaLive.Juntos
  alias MapoWeb.LogisticaLive.Url

  @paradas "20.67,-103.35,d1;20.7,-103.4,3,540-780,moto+van;20.6,-103.3,1"
  @plan %{
    "paradas" => @paradas,
    "flota" => "van,2,100,8.0,1;moto,1,10,30.0,1",
    "jornada" => "8",
    "servicio" => "10",
    "cuotas" => "no"
  }

  describe "leer" do
    test "ida y vuelta" do
      plan = Url.leer(@plan)

      assert [
               %{dep: 1, id: 1},
               %{demanda: 3, ventana: %{ini: 540, fin: 780}, tipos: ~w(moto van)},
               _
             ] = plan.paradas

      assert [%{tipo: "van", n: 2}, %{tipo: "moto", n: 1}] = plan.flota
      assert plan.opciones == %{jornada_h: 8, servicio: 10, sin_cuotas: true}
      assert Map.new(Url.plan(plan), fn {k, v} -> {to_string(k), v} end) == @plan
    end

    test "lo que no se entiende se ignora y siempre queda un depósito" do
      assert Url.leer(%{}) == nil
      assert Url.leer(%{"paradas" => "x;99,1"}) == nil

      plan =
        Url.leer(%{
          "paradas" => "20.6,-103.3,2,900-100;20.7,-103.4,nave",
          "flota" => "cohete,1,1,1,1;van,99,1,8,1"
        })

      assert [%{dep: 1, ventana: nil}, %{dep: nil, tipos: nil, demanda: 1}] = plan.paradas
      assert [%{tipo: "van", n: 1, cap: 100, dep: 1}] = plan.flota
      assert plan.opciones == %{jornada_h: nil, servicio: 5, sin_cuotas: false}
    end

    test "no pasa de 50 paradas, 10 vehículos ni repite depósito" do
      muchas = Enum.map_join(1..60, ";", fn _ -> "20.6,-103.3,d1" end)
      plan = Url.leer(%{"paradas" => muchas, "flota" => "van,6,1,8,1;moto,6,1,8,1"})
      assert length(plan.paradas) == 50
      assert Enum.count(plan.paradas, & &1.dep) == 1
      assert [%{tipo: "van"}] = plan.flota
    end
  end

  test "juntar corre los depósitos y las flotas del segundo, dentro de los topes" do
    a = Url.leer(@plan)
    assert {:ok, junto} = Url.juntar(a, a, a.opciones)
    assert [1, 2] = for(p <- junto.paradas, p.dep, do: p.dep)
    assert [1, 1, 2, 2] = Enum.map(junto.flota, & &1.dep)

    leido = junto |> Url.plan() |> Map.new(fn {k, v} -> {to_string(k), v} end) |> Url.leer()
    assert length(leido.paradas) == 6 and length(leido.flota) == 4

    grande = Url.leer(%{"paradas" => Enum.map_join(1..48, ";", fn _ -> "20.6,-103.3" end)})
    assert {:error, "Son 51 paradas" <> _} = Url.juntar(a, grande, a.opciones)
  end

  describe "la vista" do
    setup :register_and_log_in_user

    setup do
      prueba = self()

      Req.Test.stub(Mapo.MapoCore, fn conn ->
        case conn.request_path do
          "/vrp/calcular" ->
            {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
            pedido = Jason.decode!(cuerpo)
            send(prueba, {:vrp, pedido})
            n = length(pedido["paradas"])

            Req.Test.json(conn, %{
              "metodo" => "carretera_real",
              "distancia_total_km" => 12.5,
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
              "omitidas" => [],
              "rutas" => [
                %{
                  "vehiculo_id" => 0,
                  "orden_paradas" => Enum.to_list(0..(n - 1)) ++ [0],
                  "distancia_km" => 12.5,
                  "minutos" => 30,
                  "carga" => 4,
                  "combustible" => nil,
                  "casetas" => nil,
                  "km_cuota" => nil,
                  "libre" => nil,
                  "geometria" => nil
                }
              ]
            })

          _ ->
            Plug.Conn.send_resp(conn, 404, "{}")
        end
      end)

      :ok
    end

    defp plan(scope, nombre, params \\ @plan) do
      {:ok, m} =
        Mapas.crear(scope, %{"nombre" => nombre, "vista" => "logistica", "params" => params})

      m
    end

    test "poner paradas escribe el enlace y se guarda", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/logistica")
      render_hook(view, "poner", %{"lat" => 20.67, "lon" => -103.35})
      render_hook(view, "poner", %{"lat" => 20.7, "lon" => -103.4})
      assert assert_patch(view) =~ "paradas=20.67,-103.35,d1"

      view |> form("#guardar_mapa_form", mapa: %{nombre: "Reparto"}) |> render_submit()
      assert [%{vista: "logistica", params: params}] = Mapas.listar(scope)
      assert params["paradas"] == "20.67,-103.35,d1;20.7,-103.4,1"
      refute params["rutas"]
    end

    test "un plan que estaba calculado se calcula al abrir; editarlo quita rutas=1", %{
      conn: conn,
      scope: scope
    } do
      m = plan(scope, "A", Map.put(@plan, "rutas", "1"))
      {:ok, view, _} = live(conn, MapoWeb.GuardarMapa.ruta(m))

      assert_receive {:vrp,
                      %{"jornada_min" => 480, "evitar_cuotas" => true, "paradas" => [_, _, _]}}

      assert render_async(view) =~ "12.5"
      assert has_element?(view, "#guardar-abierto", "guardado el")

      render_hook(view, "demanda", %{"campo" => 3, "d" => 1})
      assert has_element?(view, "#guardar-abierto", "con cambios sin guardar")
    end

    test "un plan sin calcular no se calcula solo", %{conn: conn, scope: scope} do
      {:ok, _view, _} = live(conn, MapoWeb.GuardarMapa.ruta(plan(scope, "A")))
      refute_receive {:vrp, _}, 50
    end

    test "ver juntos calcula cada plan por su cuenta", %{conn: conn, scope: scope} do
      {a, b} =
        {plan(scope, "Guadalajara"),
         plan(scope, "Monterrey", %{@plan | "paradas" => "25.67,-100.31,d1;25.7,-100.3,2"})}

      {:ok, view, html} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{b.id}")
      assert html =~ "Ver juntos"
      view |> form("#combinar") |> render_submit()
      {ruta, _} = assert_redirect(view)
      assert ruta =~ ~r"^/logistica/juntos\?mapa=\d+$"

      {:ok, view, _} = live(conn, ruta)
      assert_receive {:vrp, %{"paradas" => [_, _, _]}}
      assert_receive {:vrp, %{"paradas" => [_, _]}}
      render_async(view)

      assert has_element?(view, "#plan-0", "Guadalajara") and
               has_element?(view, "#plan-1", "12.5 km")

      assert_push_event(view, "rutas", %{rutas: [%{k: 0}, %{k: 1, nombre: "Monterrey: " <> _}]})

      # Lo que el plano avisa no cambia nada.
      render_hook(view, "poner", %{"lat" => 20.0, "lon" => -103.0})
    end

    test "recalcular juntos avisa lo lejos, pide opciones y deja un solo plan", %{
      conn: conn,
      scope: scope
    } do
      b = %{@plan | "paradas" => "25.67,-100.31,d1;25.7,-100.3,2", "servicio" => "5"}
      {a, b} = {plan(scope, "A"), plan(scope, "B", b)}
      {:ok, view, _} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{b.id}")
      html = view |> form("#combinar", %{"modo" => "recalcular"}) |> render_change()
      assert html =~ "3 paradas, 2 depósitos"
      assert html =~ "km en línea recta"
      assert view |> form("#combinar") |> render_submit() =~ "Falta decidir"

      view |> form("#combinar", %{"elegido" => %{"opciones" => "b"}}) |> render_submit()
      assert_redirect(view)
      nuevo = Enum.find(Mapas.listar(scope), &(&1.origenes != []))
      assert nuevo.vista == "logistica" and nuevo.params["rutas"] == "1"
      assert nuevo.params["servicio"] == "5"
      assert length(Url.leer(nuevo.params).paradas) == 5
    end

    test "lo que no cabe solo se puede ver junto", %{conn: conn, scope: scope} do
      grande = %{"paradas" => Enum.map_join(1..48, ";", fn _ -> "20.6,-103.3" end)}
      {a, b} = {plan(scope, "A"), plan(scope, "B", grande)}
      {:ok, view, _} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{b.id}")
      view |> form("#combinar", %{"modo" => "recalcular"}) |> render_change()
      assert has_element?(view, "#planes-recalcular", "Son 51 paradas y caben 50")
      refute has_element?(view, "#combinar button")
    end

    test "un plan no se combina con un mapa ni con una zona de reparto", %{
      conn: conn,
      scope: scope
    } do
      a = plan(scope, "A")
      zona = plan(scope, "Z", %{"modo" => "zona", "zona" => "mun:14039"})

      {:ok, mapa} =
        Mapas.crear(scope, %{
          "nombre" => "M",
          "vista" => "mapa",
          "params" => %{"zona" => "ent:14"}
        })

      {:ok, _, html} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{mapa.id}")
      assert html =~ "solo se combina con otro plan"
      {:ok, _, html} = live(conn, ~p"/mapas/combinar?a=#{a.id}&b=#{zona.id}")
      assert html =~ "es una zona de reparto"
    end
  end

  test "los planes juntos guardan y leen su nombre" do
    planes = [{"A & B", @plan}, {"C", %{"paradas" => "20.6,-103.3,d1"}}]
    assert planes |> Juntos.a_params() |> Juntos.de_params() == planes
  end
end
