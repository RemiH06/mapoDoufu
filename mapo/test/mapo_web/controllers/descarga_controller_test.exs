defmodule MapoWeb.DescargaControllerTest do
  use MapoWeb.ConnCase, async: true

  @cuerpo Jason.encode!(%{
            "zona" => "Guadalajara, Jalisco",
            "tablas" => [%{"nombre" => "censo", "objetos" => []}]
          })

  defp pedir(conn, formato, cuerpo \\ @cuerpo) do
    conn
    |> put_req_header("content-type", "application/octet-stream")
    |> post(~p"/mapa/descarga?formato=#{formato}&nombre=Guadalajara, Jalisco", cuerpo)
  end

  test "sin sesión no hay descarga", %{conn: conn} do
    conn = pedir(conn, "csv")
    assert redirected_to(conn) == ~p"/users/log-in"
  end

  describe "con sesión" do
    setup :register_and_log_in_user

    test "manda el cuerpo tal cual a mapo_core y regresa el archivo", %{conn: conn} do
      yo = self()

      Req.Test.stub(Mapo.MapoCore, fn c ->
        {:ok, cuerpo, c} = Plug.Conn.read_body(c)
        send(yo, {:pedido, c.request_path, c.query_string, cuerpo})

        c
        |> Plug.Conn.put_resp_header("x-extension", "zip")
        |> Plug.Conn.put_resp_content_type("application/zip", nil)
        |> Plug.Conn.send_resp(200, "PK\x03\x04datos")
      end)

      conn = pedir(conn, "csv")

      assert response(conn, 200) == "PK\x03\x04datos"
      assert get_resp_header(conn, "content-type") == ["application/zip"]

      assert [disposicion] = get_resp_header(conn, "content-disposition")
      assert disposicion =~ "guadalajara-jalisco-csv.zip"
      assert_receive {:pedido, "/exportar", "formato=csv", @cuerpo}
    end

    test "el error de mapo_core llega como texto", %{conn: conn} do
      Req.Test.stub(Mapo.MapoCore, fn c ->
        c
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(422, ~s({"detail": "no hay acetatos con datos"}))
      end)

      assert response(pedir(conn, "gpkg"), 422) == "no hay acetatos con datos"
    end

    test "formato desconocido no llega a mapo_core", %{conn: conn} do
      Req.Test.stub(Mapo.MapoCore, fn _ -> raise "no debería llamarse" end)
      assert response(pedir(conn, "exe"), 422) == "Formato desconocido."
    end
  end
end
