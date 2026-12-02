defmodule MapoWeb.BasuraTest do
  @moduledoc """
  Basura en los enlaces (sesión 30b): cada pantalla GET del router, con valores raros
  en cada parámetro que alguna pantalla lee de la URL, no puede tronar ni devolver el
  marcador sin escapar. Las rutas salen del router, así que una pantalla nueva entra
  sola; mapo_core responde 503 a todo.
  """
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  # Con la cuenta que administra (config/test.exs): así también entra a /reportes.
  setup %{conn: conn} do
    user = Mapo.AccountsFixtures.user_fixture(%{email: "admin@mapo.test"})
    %{conn: log_in_user(conn, user)}
  end

  # El marcador: si sale tal cual en el HTML, algo se pintó sin escapar.
  @marcador ~s(zqa"zqb'<zqx>)
  @raros [
    @marcador,
    "",
    "²",
    String.duplicate("9", 40),
    "{{7*7}}",
    "c:/Windows/system.ini",
    "-1",
    "NaN",
    "1e308",
    "ent:14;mun:14039",
    "pol:1,1;2,2;3",
    "cir:20.6,-103.3,9999999"
  ]

  # Lo que las pantallas leen de la URL (handle_params y los enlaces permanentes).
  @parametros ~w(zona capa capas sesion vista esc escala sesc vesc acc ver viv q apartado
                 meta criterios giro clase_actividad indicador censo censo2 modo modo2 como
                 como2 peligro peligros cerca cerca_m servicio servicios minutos umbral
                 lat lon radio_km punto transporte rubro sector municipios intencion
                 riesgos_capa servicios_capa vivienda_capa coropleta_capa d n sim
                 parecidas margen donde orden sentido edad estado que publicos)

  defp pantallas do
    for %{verb: :get, path: path, plug: plug} <- MapoWeb.Router.__routes__(),
        plug == Phoenix.LiveView.Plug,
        not String.contains?(path, ":"),
        not String.starts_with?(path, "/dev"),
        uniq: true,
        do: path
  end

  defp revisar(conn, ruta) do
    case live(conn, ruta) do
      {:ok, _lv, html} ->
        refute html =~ "<zqx>", "#{ruta}: el marcador salió sin escapar"

      {:error, {tipo, _}} when tipo in [:redirect, :live_redirect] ->
        :ok
    end
  end

  setup do
    Req.Test.stub(Mapo.MapoCore, &Plug.Conn.send_resp(&1, 503, ""))
    :ok
  end

  test "un id de la ruta que no cabe en bigint, o que no es número, es 404", %{conn: conn} do
    for id <- [String.duplicate("9", 40), "abc", "-1"],
        ruta <- [
          "/teams/#{id}",
          "/teams/#{id}/datos",
          "/sesiones/#{id}",
          "/fotos/#{id}",
          "/capas/#{id}/cruce.csv"
        ] do
      assert get(conn, ruta).status == 404, ruta
    end
  end

  test "un valor raro en cada parámetro de cada pantalla", %{conn: conn} do
    for ruta <- pantallas(), p <- @parametros do
      revisar(conn, ruta <> "?" <> URI.encode_query(%{p => @marcador}))
    end
  end

  test "todos los parámetros a la vez con cada valor raro", %{conn: conn} do
    for ruta <- pantallas(), raro <- @raros do
      revisar(conn, ruta <> "?" <> URI.encode_query(Map.new(@parametros, &{&1, raro})))
    end
  end
end
