defmodule MapoWeb.MapaLive.ViviendaTest do
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import MapoWeb.MapaHelpers

  setup :register_and_log_in_user

  describe "vivienda por municipio" do
    defp catalogo_vivienda do
      %{
        "indicadores" => [
          %{
            "clave" => "eic_alqui",
            "fuente" => "INEGI · Intercensal 2025",
            "etiqueta" => "Viviendas rentadas",
            "unidad" => "% de las habitadas"
          },
          %{
            "clave" => "sniiv_acciones",
            "fuente" => "SNIIV · Financiamientos",
            "etiqueta" => "Créditos y subsidios otorgados",
            "unidad" => "acciones en el año"
          }
        ],
        "segmentos" => ["Media", "Residencial"],
        "anios_sniiv" => [%{"anio" => 2026, "meses" => 8}, %{"anio" => 2025, "meses" => 12}]
      }
    end

    defp municipios_vivienda(conn) do
      Req.Test.json(conn, %{
        "type" => "FeatureCollection",
        "features" => [
          %{
            "properties" => %{"cve_mun" => "039", "valor_choropleth" => 34.1, "cv" => 3.3},
            "geometry" => %{}
          },
          %{"properties" => %{"cve_mun" => "098", "valor_choropleth" => nil}, "geometry" => %{}}
        ],
        "indicador" => hd(catalogo_vivienda()["indicadores"]),
        "nivel" => "municipio",
        "metodo" => "Estimación por muestra de la Intercensal 2025."
      })
    end

    defp shf_de("101") do
      %{
        "nivel" => "zm",
        "nombre" => "Guadalajara",
        "serie" => [[2005, 1, 50.0], [2026, 2, 235.65]],
        "ultimo" => %{"anio" => 2026, "trimestre" => 2, "indice" => 235.65},
        "variacion_anual" => 9.5,
        "avaluos" => %{
          "anio" => 2025,
          "total" => 41_514,
          "minimo" => %{"anio" => 2010, "total" => 31_738},
          "sin_indice" => %{"municipios" => 6, "total" => 9372}
        }
      }
    end

    defp shf_de(_cve_mun) do
      %{
        "nivel" => "municipio",
        "nombre" => "Guadalajara",
        "serie" => [[2005, 1, 50.0], [2026, 2, 238.62]],
        "ultimo" => %{"anio" => 2026, "trimestre" => 2, "indice" => 238.62},
        "variacion_anual" => 9.64,
        "avaluos" => %{
          "anio" => 2025,
          "total" => 4492,
          "minimo" => %{"anio" => 2010, "total" => 2253}
        }
      }
    end

    defp ficha(conn) do
      Req.Test.json(conn, %{
        "nombre" => "Guadalajara",
        "shf" => shf_de(conn.params["cve_mun"]),
        "sniiv" => %{
          "anio" => 2025,
          "segmentos" => [
            %{
              "segmento" => "No disponible",
              "acciones" => 1011,
              "monto" => 40500.0,
              "con_monto" => 3,
              "promedio" => 13500.0
            }
          ],
          "destinos" => [["Mejoramientos", 1007]]
        },
        "eic" => [
          %{
            "indicador" => "PCN_VPH_ALQUI",
            "etiqueta" => "Rentadas",
            "unidad" => "% de las habitadas",
            "valor" => 34.1,
            "cv" => 3.3,
            "nota" => nil
          },
          %{
            "indicador" => "PCN_VPH_NOESCRI",
            "etiqueta" => "Sin escrituras",
            "unidad" => "% de las propias",
            "valor" => nil,
            "cv" => nil,
            "nota" => "MI"
          }
        ],
        "envi" => [
          %{
            "indicador" => "renta_mensual_mediana",
            "etiqueta" => "Renta mensual, mediana",
            "unidad" => "pesos",
            "valor" => 2000.0,
            "error_estandar" => nil
          }
        ]
      })
    end

    defp montar_vivienda(
           conn,
           extra \\ fn conn -> raise "no debería llamarse: #{conn.request_path}" end
         ) do
      lv =
        montar_con_ubicacion(conn, fn conn ->
          case conn.request_path do
            "/vivienda/catalogo" -> Req.Test.json(conn, catalogo_vivienda())
            "/vivienda/municipios" -> municipios_vivienda(conn)
            "/vivienda/ficha" -> ficha(conn)
            _ -> extra.(conn)
          end
        end)

      lv |> element(".pestana[aria-controls=cinta-vivienda]") |> render_click()
      lv
    end

    test "abrir la cinta trae el catálogo por fuente; año y segmento solo con el SNIIV", %{
      conn: conn
    } do
      lv = montar_vivienda(conn)
      html = render(lv)

      assert html =~ ~s(<optgroup label="INEGI · Intercensal 2025">)
      refute html =~ "Último completo"

      html =
        lv
        |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "sniiv_acciones"})
        |> render_change()

      assert html =~ "Último completo"
      assert html =~ "2026 (8 de 12 meses)"
    end

    test "poner pinta el acetato con su método y deja los sin dato aparte", %{conn: conn} do
      lv = montar_vivienda(conn)

      html =
        lv
        |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
        |> render_submit()

      assert_push_event(lv, "capa_vivienda", %{activa: true, etiqueta: "Viviendas rentadas"})
      assert html =~ "Estimación por muestra de la Intercensal 2025."
      assert html =~ "Sin dato: 1"
      # La Intercensal trae su CV: la confianza va como transparencia.
      assert html =~ "Precisión de la Intercensal"
    end

    test "con un indicador del censo no manda año ni segmento", %{conn: conn} do
      lv =
        montar_con_ubicacion(conn, fn conn ->
          case conn.request_path do
            "/vivienda/catalogo" ->
              Req.Test.json(conn, catalogo_vivienda())

            "/vivienda/municipios" ->
              refute Map.has_key?(conn.params, "anio")
              refute Map.has_key?(conn.params, "segmento")
              municipios_vivienda(conn)
          end
        end)

      lv |> element(".pestana[aria-controls=cinta-vivienda]") |> render_click()

      lv
      |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
      |> render_submit(%{vivienda_capa: %{"anio" => "2025", "segmento" => "Media"}})

      assert_push_event(lv, "capa_vivienda", %{activa: true})
    end

    test "el clic en un municipio abre su ficha con cada fuente y su nivel", %{conn: conn} do
      lv = montar_vivienda(conn)

      lv
      |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
      |> render_submit()

      html = render_hook(lv, "ficha_vivienda", %{"cvegeo" => "14039"})

      assert html =~ "Guadalajara"
      assert html =~ "Del municipio"
      assert html =~ "9.6 %"
      assert html =~ "1,011 · $13,500 (3 con monto)"
      # Serie del SHF: la línea, la base 2018 y la tabla plegada.
      assert html =~ ~s(class="serie-linea")
      assert html =~ "Índice SHF de Guadalajara: de 50.0 en 2005 T1 a 238.6 en 2026 T2"
      assert html =~ "Avalúos en 2025" and html =~ "4,492"
      refute html =~ "sin índice propio"
      assert html =~ "<title>2026 T2: 238.6</title>"
      assert html =~ "Ver la serie"
      assert html =~ "34.1 % · CV 3.3"
      assert html =~ "sin dato (MI)"
      assert html =~ "Del estado: la ENVI no llega a municipio."
      assert html =~ "$2,000"

      html = lv |> element("#ficha-vivienda button", "Cerrar") |> render_click()
      refute html =~ ~s(id="ficha-vivienda")
    end

    test "sin serie propia, la ficha trae la de la zona y cuántos avalúos la sostienen", %{
      conn: conn
    } do
      lv = montar_vivienda(conn)

      lv
      |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
      |> render_submit()

      html = render_hook(lv, "ficha_vivienda", %{"cvegeo" => "14101"})

      assert html =~ "De la zona metropolitana de Guadalajara (SUN 2018)"

      assert html =~
               "9,372 de los 41,514 avalúos de la zona son de sus 6 municipios sin índice propio"

      assert html =~ "Menos avalúos, 2010"
    end

    test "el precio de oferta va por AGEB y sin datos del estado lo dice", %{conn: conn} do
      precio = fn features ->
        fn conn ->
          case conn.request_path do
            "/vivienda/catalogo" ->
              Req.Test.json(conn, catalogo_vivienda())

            "/vivienda/municipios" ->
              Req.Test.json(conn, %{
                "type" => "FeatureCollection",
                "features" => features,
                "indicador" => %{
                  "clave" => "precio_ageb",
                  "fuente" => "IIEG, anuncios de venta · Mapo",
                  "etiqueta" => "Precio de oferta",
                  "unidad" => "pesos por vivienda, julio de 2024"
                },
                "nivel" => "AGEB",
                "metodo" => "Precio pedido por vivienda; no es precio de cierre ni avalúo."
              })
          end
        end
      end

      lv =
        montar_con_ubicacion(
          conn,
          precio.([
            %{
              "properties" => %{
                "cve_mun" => "039",
                "valor_choropleth" => 2_704_000,
                "fuente" => "anuncios"
              },
              "geometry" => %{}
            },
            %{"properties" => %{"cve_mun" => "098", "fuente" => "sin_base"}, "geometry" => %{}}
          ])
        )

      lv |> element(".pestana[aria-controls=cinta-vivienda]") |> render_click()

      html =
        lv
        |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
        |> render_submit(%{vivienda_capa: %{"indicador" => "precio_ageb"}})

      assert_push_event(lv, "capa_vivienda", %{activa: true, etiqueta: "Precio de oferta"})
      assert html =~ "por AGEB."
      assert html =~ "no es precio de cierre ni avalúo"
      assert html =~ "Toca una AGEB"
      assert html =~ "Sin dato: 1"
      assert html =~ "Precio estimado por rango"

      lv = montar_con_ubicacion(conn, precio.([]))
      lv |> element(".pestana[aria-controls=cinta-vivienda]") |> render_click()

      html =
        lv
        |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
        |> render_submit(%{vivienda_capa: %{"indicador" => "precio_ageb"}})

      assert html =~ "Todavía no hay precio de oferta por AGEB en esa zona."
    end

    test "quitar apaga el acetato y su ficha", %{conn: conn} do
      lv = montar_vivienda(conn)

      lv
      |> form("#vivienda_capa_form", vivienda_capa: %{"indicador" => "eic_alqui"})
      |> render_submit()

      render_hook(lv, "ficha_vivienda", %{"cvegeo" => "14039"})
      html = lv |> element("#cinta-vivienda button", "Quitar") |> render_click()

      assert_push_event(lv, "capa_vivienda", %{activa: false})
      refute html =~ ~s(id="ficha-vivienda")
    end

    test "sin mapo_core la cinta lo dice en vez de un formulario vacío", %{conn: conn} do
      lv =
        montar_con_ubicacion(conn, fn conn ->
          conn |> Plug.Conn.put_status(500) |> Req.Test.json(%{"detail" => "caído"})
        end)

      html = lv |> element(".pestana[aria-controls=cinta-vivienda]") |> render_click()

      assert html =~ "No se pudo leer la lista de indicadores"
    end
  end
end
