defmodule MapoWeb.MapaLive.SinCuentaTest do
  @moduledoc "/mapa sin cuenta (docs/producto/mapa-sin-cuenta.md)."
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  # Cada prueba con su IP: el tope vive en una tabla compartida.
  setup %{conn: conn} do
    ip = "10.#{:rand.uniform(250)}.#{:rand.uniform(250)}.#{System.unique_integer([:positive])}"
    %{conn: Plug.Conn.put_req_header(conn, "x-forwarded-for", ip)}
  end

  defp voronoi(lv) do
    lv
    |> form("#voronoi_capa_form", voronoi_capa: %{"clase_actividad" => ""})
    |> render_submit()
  end

  test "abre sin cuenta, sin descarga, datos propios ni marcas", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
    {:ok, lv, html} = live(conn, ~p"/mapa")

    refute has_element?(lv, "#abrir-lamina")
    refute has_element?(lv, ".pestana-lamina")
    refute has_element?(lv, "#descarga")
    assert html =~ "Entra para descargar"
    assert has_element?(lv, "#cinta-propios", "Tus datos se suben a un equipo")
    assert has_element?(lv, "#cinta-marcas", "Las marcas se guardan en una sesión de equipo")
    refute has_element?(lv, "#sesion_marcas_form")
  end

  test "los eventos de cuenta se ignoran sin tronar", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
    {:ok, lv, _html} = live(conn, ~p"/mapa")

    render_hook(lv, "agregar_capa", %{"id" => "1"})
    render_hook(lv, "escala_propia:1", %{})
    render_hook(lv, "elegir_sesion", %{"sesion" => "1"})
    assert render_hook(lv, "lamina", %{}) =~ "mapa-tecnico"
  end

  test "un enlace con sesión pide entrar", %{conn: conn} do
    stub_estados_y_municipio(fn _conn -> raise "no debería llamarse" end)
    {:ok, _lv, html} = live(conn, ~p"/mapa?sesion=1")

    assert html =~ "Entra con tu cuenta para ver las marcas de tu equipo."
  end

  test "las consultas pesadas tienen tope por IP", %{conn: conn} do
    lv =
      montar_con_ubicacion(conn, fn conn ->
        Req.Test.json(conn, %{
          "celdas" => %{"type" => "FeatureCollection", "features" => []},
          "metodo" => "recortado_a_limite"
        })
      end)

    for _ <- 1..10, do: refute(voronoi(lv) =~ "Sin cuenta, las consultas tienen un tope")
    assert voronoi(lv) =~ "Sin cuenta, las consultas tienen un tope"
  end
end
