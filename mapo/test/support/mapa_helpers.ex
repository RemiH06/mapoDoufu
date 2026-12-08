defmodule MapoWeb.MapaHelpers do
  @moduledoc """
  Lo que comparten las pruebas de /mapa (una por acetato): mapo_core de
  mentiras con la zona ya resuelta y montar la vista con una zona elegida.
  """

  use MapoWeb, :verified_routes

  @endpoint MapoWeb.Endpoint

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  defp estado_feature(cvegeo, nomgeo) do
    %{
      "type" => "Feature",
      "properties" => %{"cvegeo" => cvegeo, "nomgeo" => nomgeo},
      "geometry" => %{}
    }
  end

  defp municipio_feature(cve_ent, cve_mun, nomgeo) do
    %{
      "type" => "Feature",
      "properties" => %{"cvegeo" => cve_ent <> cve_mun, "cve_mun" => cve_mun, "nomgeo" => nomgeo},
      "geometry" => %{}
    }
  end

  def stub_estados_y_municipio(extra) do
    Req.Test.stub(Mapo.MapoCore, fn conn ->
      responder_zona(conn) || otra_ruta(conn, extra)
    end)
  end

  defp otra_ruta(conn, extra) do
    case conn.request_path do
      "/geo/estados" ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" => [estado_feature("14", "Jalisco")]
        })

      "/geo/municipios" ->
        Req.Test.json(conn, %{
          "type" => "FeatureCollection",
          "features" => [municipio_feature("14", "039", "Guadalajara")]
        })

      # La cobertura que pide /mapa al elegir zona (MapaLive.Cobertura): sin aviso.
      "/inventario/zona" ->
        Req.Test.json(conn, %{"municipios" => 1, "fuentes" => %{}, "nombres" => %{}})

      _ ->
        extra.(conn)
    end
  end

  def montar_con_ubicacion(conn, extra) do
    stub_estados_y_municipio(extra)
    {:ok, lv, _html} = live(conn, ~p"/mapa")
    elegir_zona(lv, "ent:14")
  end

  def montar_con_municipio(conn, extra) do
    stub_estados_y_municipio(extra)
    {:ok, lv, _html} = live(conn, ~p"/mapa")
    elegir_zona(lv, "mun:14039")
  end

  def coleccion_con_una_feature, do: %{"type" => "FeatureCollection", "features" => [%{}]}

  def poblacion(n) do
    cada = for i <- 1..n, do: %{"personas" => 1000 * i, "lugares" => i, "reservados" => 0}

    %{
      "cada_una" => cada,
      "en_todas" => if(n > 1, do: %{"personas" => 500, "lugares" => 1, "reservados" => 2}),
      "en_alguna" => if(n > 1, do: %{"personas" => 2500, "lugares" => 3, "reservados" => 0}),
      "interseccion" => if(n > 1, do: %{"type" => "Polygon", "coordinates" => []}),
      "metodo" => "Censo 2020 por su punto."
    }
  end
end
