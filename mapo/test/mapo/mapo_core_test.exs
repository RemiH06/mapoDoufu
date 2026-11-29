defmodule Mapo.MapoCoreTest do
  use ExUnit.Case, async: true

  alias Mapo.MapoCore

  test "estados/0 pega a /geo/estados sin pedir geometria" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/geo/estados"
      assert conn.params["geometria"] == "false"
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
    end)

    assert {:ok, %{"type" => "FeatureCollection"}} = MapoCore.estados()
  end

  test "municipios/1 manda cve_ent como query param" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/geo/municipios"
      assert conn.params["cve_ent"] == "14"
      assert conn.params["geometria"] == "false"
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
    end)

    assert {:ok, _} = MapoCore.municipios("14")
  end

  test "coropleta_censo_poblacion/2 manda indicador y la clave de la zona" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/censo/choropleth"
      assert conn.params["indicador"] == "pobtot"
      assert conn.params["zona"] == "mun:14039"
      refute Map.has_key?(conn.params, "cve_ent")
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => []})
    end)

    assert {:ok, _} = MapoCore.coropleta_censo_poblacion("pobtot", "mun:14039")
  end

  test "voronoi_denue/2 manda la zona, sin clase_actividad por defecto" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/voronoi/denue"
      assert conn.params["zona"] == "mun:14039"
      refute Map.has_key?(conn.params, "clase_actividad")

      Req.Test.json(conn, %{
        "celdas" => %{"type" => "FeatureCollection", "features" => []},
        "metodo" => "recortado_a_limite"
      })
    end)

    assert {:ok, %{"metodo" => "recortado_a_limite"}} = MapoCore.voronoi_denue("mun:14039")
  end

  test "voronoi_denue/2 incluye clase_actividad cuando se da" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.params["clase_actividad"] == "papeleria"

      Req.Test.json(conn, %{
        "celdas" => %{"type" => "FeatureCollection", "features" => []},
        "metodo" => "recortado_a_limite"
      })
    end)

    assert {:ok, _} = MapoCore.voronoi_denue("mun:14039", "papeleria")
  end

  test "coloreado_municipios/1 manda la zona" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/coloreado/municipios"
      assert conn.params["zona"] == "ent:14"
      Req.Test.json(conn, %{"type" => "FeatureCollection", "features" => [], "num_colores" => 0})
    end)

    assert {:ok, %{"num_colores" => 0}} = MapoCore.coloreado_municipios("ent:14")
  end

  test "perfil_zona/1 manda la clave de zona" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.request_path == "/perfil_zona"
      assert conn.params["zona"] == "col:14098_0135"

      Req.Test.json(conn, %{
        "demografia" => nil,
        "comercio" => %{"total_negocios" => 0},
        "laboral" => nil
      })
    end)

    assert {:ok, %{"laboral" => nil}} = MapoCore.perfil_zona("col:14098_0135")
  end

  test "isocrona_calcular/4 manda un POST con el cuerpo correcto" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/isocronas/calcular"

      {:ok, body, conn} = Plug.Conn.read_body(conn)

      assert Jason.decode!(body) == %{
               "lat" => 19.4,
               "lon" => -99.1,
               "minutos" => 10,
               "num_direcciones" => 16
             }

      Req.Test.json(conn, %{"poligono" => [], "metodo" => "circulo_aproximado"})
    end)

    assert {:ok, %{"metodo" => "circulo_aproximado"}} =
             MapoCore.isocrona_calcular(19.4, -99.1, 10)
  end

  test "vrp_calcular/1 y vrp_zona/1 mandan la solicitud tal cual por POST" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      assert conn.method == "POST"
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      assert %{"vehiculos" => [%{"capacidad" => 100}]} = Jason.decode!(body)
      Req.Test.json(conn, %{"ruta" => conn.request_path})
    end)

    solicitud = %{paradas: [%{lat: 19.4, lon: -99.1, demanda: 0}], vehiculos: [%{capacidad: 100}]}

    assert {:ok, %{"ruta" => "/vrp/calcular"}} = MapoCore.vrp_calcular(solicitud)
    assert {:ok, %{"ruta" => "/vrp/zona"}} = MapoCore.vrp_zona(solicitud)
  end

  test "regresa {:error, _} si mapo_core responde un status distinto de 200" do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      Plug.Conn.send_resp(conn, 502, Jason.encode!(%{"error" => "no disponible"}))
    end)

    assert {:error, {:status, 502, _}} = MapoCore.estados()
  end

  test "indicadores_censo/0 solo trae pares {codigo, etiqueta}" do
    for {codigo, etiqueta} <- MapoCore.indicadores_censo() do
      assert is_binary(codigo)
      assert is_binary(etiqueta)
    end
  end
end
