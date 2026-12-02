defmodule Mapo.Fuentes.DiarioTest do
  # Cambia la configuración del módulo: no en paralelo.
  use ExUnit.Case, async: false

  import Swoosh.TestAssertions

  alias Mapo.Fuentes.{Correo, Diario}

  # Un martes y un lunes de diciembre de 2026.
  @martes ~D[2026-12-01]
  @lunes ~D[2026-12-07]

  setup do
    anterior = Application.get_env(:mapo, Diario, [])
    Application.put_env(:mapo, Diario, correo: "datos@mapo.test")
    on_exit(fn -> Application.put_env(:mapo, Diario, anterior) end)
  end

  defp stub(resultados) do
    Req.Test.stub(Mapo.MapoCore, fn
      %{method: "GET", request_path: "/interno/fuentes"} = conn ->
        Req.Test.json(conn, %{
          "fuentes" => [
            %{"clave" => "combustible", "titulo" => "Combustible", "dias" => [], "ultima" => nil},
            %{
              "clave" => "denue:14",
              "titulo" => "DENUE, estado 14",
              "dias" => [1],
              "ultima" => nil
            }
          ]
        })

      %{method: "POST", request_path: "/interno/fuentes/" <> clave} = conn ->
        Req.Test.json(conn, Map.fetch!(resultados, URI.decode(clave)))
    end)
  end

  defp resultado(clave, res, extra \\ %{}),
    do:
      Map.merge(
        %{
          "fuente" => clave,
          "titulo" => clave,
          "resultado" => res,
          "detalle" => %{},
          "avisos" => []
        },
        extra
      )

  test "revisa solo lo que toca ese día y no escribe si nada cambió" do
    stub(%{"combustible" => resultado("combustible", "igual")})
    assert [%{"fuente" => "combustible"}] = Diario.correr(@martes)
    assert_no_email_sent()
  end

  test "el lunes también revisa DENUE y avisa lo que falló y lo recargado" do
    stub(%{
      "combustible" =>
        resultado("combustible", "recargada", %{
          "detalle" => %{"con_punto" => 12_000, "fecha" => "2026-12-07"}
        }),
      "denue:14" =>
        resultado("DENUE, estado 14", "fallo", %{"detalle" => %{"error" => "OSError: sin red"}})
    })

    assert length(Diario.correr(@lunes)) == 2

    assert_email_sent(fn correo ->
      assert correo.to == [{"", "datos@mapo.test"}]
      assert correo.subject == "Fuentes de Mapo, 2026-12-07: 1 fallaron, 1 recargadas"

      assert correo.text_body =~
               "Fallaron (se quedó la versión anterior):\n\n- DENUE, estado 14: OSError: sin red"

      assert correo.text_body =~ "- combustible: con_punto 12000, fecha \"2026-12-07\""
    end)
  end

  test "un aviso sin cambios también se manda" do
    stub(%{
      "combustible" => resultado("combustible", "igual", %{"avisos" => ["vence el 2026-12-31"]})
    })

    Diario.correr(@martes)

    assert_email_sent(fn correo ->
      assert correo.subject =~ "avisos"

      assert correo.text_body =~
               "Sin cambios, con avisos:\n\n- combustible\n    aviso: vence el 2026-12-31"
    end)
  end

  test "si mapo_core no responde, avisa" do
    Req.Test.stub(Mapo.MapoCore, &Plug.Conn.send_resp(&1, 503, "no"))
    assert [%{"resultado" => "fallo"}] = Diario.correr(@martes)
    assert_email_sent(subject: "Fuentes de Mapo, 2026-12-01: 1 fallaron")
  end

  test "días y horas" do
    assert Diario.toca?(%{"dias" => []}, @martes)
    refute Diario.toca?(%{"dias" => [1]}, @martes)
    assert Diario.toca?(%{"dias" => [1]}, @lunes)

    # 10:00 UTC: faltan 60 minutos para las 11:00 (las 5:00 de Guadalajara).
    assert Diario.hasta_la_siguiente(~U[2026-12-01 10:00:00Z]) == :timer.hours(1)
    assert Diario.hasta_la_siguiente(~U[2026-12-01 11:00:00Z]) == :timer.hours(24)

    # Mapo arranca a las 15:00 UTC: sin revisión hoy, está atrasada; antes de las 11, no.
    refute Diario.atrasada?(~U[2026-12-01 10:00:00Z], nil)
    assert Diario.atrasada?(~U[2026-12-01 15:00:00Z], nil)
    assert Diario.atrasada?(~U[2026-12-01 15:00:00Z], ~U[2026-11-30 11:05:00Z])
    refute Diario.atrasada?(~U[2026-12-01 15:00:00Z], ~U[2026-12-01 11:05:00Z])
  end

  test "sin correo configurado no manda nada" do
    Application.put_env(:mapo, Diario, [])
    Correo.enviar([resultado("x", "fallo")], @martes)
    assert_no_email_sent()
  end
end
