defmodule MapoWeb.PerfilLive.AmbienteTest do
  # El papel "Clima y ambiente" de /perfil (sesión 32): cada apartado con su nivel, los
  # avisos de SINAICA, los límites de la RENAMECA y las citas.
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias MapoWeb.PerfilDocumentos.Bitacora
  alias MapoWeb.PerfilLive.Ambiente

  defp perfil(ambiente, estado \\ "14") do
    %{
      "zona" => %{
        "nombre" => "Guadalajara",
        "entera" => true,
        "estados" => [estado],
        "municipios" => [%{"cvegeo" => "#{estado}039", "nombre" => "Guadalajara"}]
      },
      "ambiente" => ambiente
    }
  end

  defp medida(promedio, fuera),
    do: %{
      "anio" => 2025,
      "unidad" => "µg/m³",
      "dias" => 340,
      "fuera_pct" => fuera,
      "promedio" => promedio,
      "peor_dia" => promedio && promedio * 4,
      "aviso" => if(fuera > 5, do: "#{fuera} % fuera de rango")
    }

  defp ambiente(cambios \\ %{}) do
    meses =
      for m <- 1..12, do: %{"mes" => m, "temperatura" => 15.0 + m, "precipitacion" => m * 10}

    viento = for _ <- 1..12, do: for(h <- 0..23, do: %{"de" => 270, "ms" => h / 8})

    Map.merge(
      %{
        "clima" => %{
          "clima" => [
            %{"clave" => "(A)C(w1)(w)", "nombre" => "Templado subhúmedo", "pct" => 100.0}
          ],
          "humedad_suelo" => [%{"clave" => "8 meses", "nombre" => "J-E", "pct" => 90.0}],
          "provincia_fisiografica" => [
            %{"clave" => "X", "nombre" => "EJE NEOVOLCÁNICO", "pct" => 100.0}
          ],
          "canicula_pct" => 0,
          "normales" => %{
            "temperatura_media" => %{"valor" => 20.4, "minimo" => 19.6, "maximo" => 23.8},
            "temperatura_mes_calido" => %{"valor" => 24.1},
            "temperatura_mes_frio" => %{"valor" => 16.3},
            "lluvia_anual" => %{"valor" => 928.5, "minimo" => 857.0, "maximo" => 970.0},
            "lluvia_mes_lluvioso" => %{"valor" => 250.2},
            "lluvia_mes_seco" => %{"valor" => 5.1},
            "lluvia_invernal" => %{"valor" => 3.1},
            "mes_calido" => %{"clases" => [["mayo", 100.0]]},
            "mes_frio" => %{"clases" => [["enero", 100.0]]},
            "mes_lluvioso" => %{"clases" => [["julio", 60.0], ["agosto", 40.0]]},
            "mes_seco" => %{"clases" => [["marzo", 97.6], ["febrero", 2.4]]},
            "epoca_lluvias" => %{"clases" => [["verano", 100.0]]},
            "oscilacion" => %{"clases" => [["extremoso", 100.0]]}
          },
          "extremos" => [
            %{
              "nombre" => "Guadalajara DGE",
              "inicio" => 1934,
              "fin" => 2010,
              "km" => 0.0,
              "indices" => %{
                "su25" => %{
                  "promedio" => 297.8,
                  "cambio" => -52.0,
                  "tendencia" => "no significativa"
                },
                "tr20" => %{"promedio" => 0.9, "cambio" => 0.9, "tendencia" => nil}
              }
            }
          ],
          "lineas" => %{
            "isoyeta" => %{"desde" => 1000.0, "hasta" => 1000.0, "km" => 7.0, "unidad" => "mm"}
          }
        },
        "era5" => %{
          "nivel" => "municipio",
          "claves" => ["14039"],
          "mensual" => %{
            "desde" => 1995,
            "hasta" => 2024,
            "meses" => meses,
            "anios" => [
              %{"anio" => 1995, "dif_temperatura" => -0.9, "dif_precipitacion" => 20},
              %{"anio" => 2024, "dif_temperatura" => 1.1, "dif_precipitacion" => -40}
            ],
            "hechos" => ["Temperatura media de 1995 a 2024: 20.4 °C."]
          },
          "viento" => %{
            "horas" => viento,
            "utc" => -6,
            "anios" => 9,
            "hechos" => ["En abril, el más fuerte a las 17 h."],
            "nota" => "Temperatura por hora: no está cargada."
          },
          "temperatura_hora" => %{
            "horas" => for(_ <- 1..12, do: for(h <- 0..23, do: 10.0 + h)),
            "utc" => -6,
            "anios" => 10,
            "media" => 21.5,
            "hechos" => ["En enero, de 10 °C a las 0 h a 33 °C a las 23 h."]
          },
          "sesgo" => [
            %{"estado" => "Jalisco", "razon" => 1.22, "era5_mm" => 1079, "normal_mm" => 885}
          ]
        },
        "aire" => %{
          "cdmx" => false,
          "hechos" => ["2 estaciones de SINAICA."],
          "estaciones" => [
            %{
              "nombre" => "Centro",
              "metros" => 0,
              "parametros" => %{"PM2.5" => medida(15.4, 0.0)}
            },
            %{
              "nombre" => "Miravalle",
              "metros" => 0,
              "parametros" => %{"PM2.5" => medida(30.2, 8.0), "PM10" => medida(nil, 40.0)}
            }
          ]
        },
        "agua" => %{
          "renameca" => %{
            "sitios" => 2,
            "hechos" => ["2 sitios de la RENAMECA dentro de la zona."],
            "anios" => [
              %{"anio" => 2013, "sitios" => 2, "muestreos" => 8},
              %{"anio" => 2022, "sitios" => 1, "muestreos" => 2}
            ],
            "parametros" => [
              %{
                "clave" => "COLI_FEC",
                "nombre" => "Coliformes fecales",
                "unidad" => "NMP/100 mL",
                "anios" => [
                  %{
                    "anio" => 2013,
                    "valor" => 240.0,
                    "limite" => false,
                    "signo" => nil,
                    "muestras" => 4,
                    "limites" => 0
                  },
                  %{
                    "anio" => 2022,
                    "valor" => 10.0,
                    "limite" => true,
                    "signo" => "<",
                    "muestras" => 1,
                    "limites" => 1
                  }
                ]
              }
            ]
          },
          "cloracion" => [
            %{"cvegeo" => "14039", "nombre" => "Guadalajara", "2010" => 81.82, "2023" => 93.4}
          ]
        },
        "salud" => %{
          "desde" => 2010,
          "hasta" => 2025,
          "hechos" => ["Casos probables por 100 mil habitantes, por estado."],
          "enfermedades" => [
            %{
              "clave" => "037",
              "enfermedad" => "Hepatitis aguda tipo A (B15)",
              "series" => [
                %{"nombre" => "Jalisco", "anios" => [[2010, 32.6], [2019, 5.0], [2025, 1.7]]},
                %{"nombre" => "Nacional", "anios" => [[2010, 20.0], [2025, nil]]}
              ]
            }
          ]
        }
      },
      cambios
    )
  end

  test "mientras llega, dice que se consulta; si falla, lo dice" do
    assert render_component(&Bitacora.bitacora/1, perfil: perfil(nil)) =~ "Consultando el clima"

    assert render_component(&Bitacora.bitacora/1, perfil: perfil(%{"error" => true})) =~
             "No se pudo consultar el clima"
  end

  test "cada apartado con su fuente, su nivel y sus figuras" do
    html = render_component(&Bitacora.bitacora/1, perfil: perfil(ambiente()))

    assert html =~ "Templado subhúmedo, (A)C(w1)(w)"
    assert html =~ "8 meses (J-E) (90 %)"
    assert html =~ "Eje neovolcánico"
    assert html =~ "cerca de 1,000 mm (la isoyeta más cercana, a 7 km)"
    assert html =~ "No: la sequía de medio verano"
    # Normales de INEGI y extremos por estación.
    assert html =~ "20.4 °C de media (de 19.6 a 23.8 °C en la zona)"
    assert html =~ "el mes más lluvioso, julio o agosto (250 mm), y el más seco, marzo (5 mm)"
    assert html =~ "lluvias de verano; extremoso"
    assert html =~ "Guadalajara DGE"
    assert html =~ "-52, no significativa"
    assert html =~ "sin tendencia"
    # Climograma y tiras, con su texto para lector de pantalla.
    assert html =~ ~s(class="temperatura")
    assert html =~ ~s(class="t-2") and html =~ ~s(class="p-3")
    assert html =~ "enero: 10 mm, 16.0 °C"
    assert html =~ "1.22 veces la normal 1991-2020 del SINA"
    # Viento: flechas hacia donde sopla, con su rumbo de origen.
    assert html =~ "abril, 15 h: viene del oeste, 1.9 m/s o más"
    assert html =~ "La velocidad es un mínimo"
    refute html =~ "no está cargada"
    # Temperatura por hora: 0 h son 10 °C, tres pasos abajo del promedio; 21 h, 31 °C.
    assert html =~ "promedio de 21.5 °C"
    assert html =~ ~r/class="c-3"[^>]*>\s*10\s*</
    assert html =~ ~r/class="c3"[^>]*>\s*31\s*</
  end

  test "el aire avisa con muchas horas fuera de rango y sin cifra con demasiadas" do
    html = render_component(&Bitacora.bitacora/1, perfil: perfil(ambiente()))

    assert html =~ "15.4<small"
    assert html =~ "peor día 61.6"
    assert html =~ "30.2*"
    assert html =~ "sin cifra<small"
    assert html =~ "40 % fuera de rango"
    assert html =~ "sin medir"
  end

  test "la Ciudad de México va sin cifras, hacia SIMAT" do
    aire = %{"cdmx" => true, "estaciones" => [], "hechos" => []}

    html =
      render_component(&Bitacora.bitacora/1, perfil: perfil(ambiente(%{"aire" => aire}), "09"))

    assert html =~ "Ciudad de México: sin cifras de SINAICA"
    assert html =~ ~s(href="http://www.aire.cdmx.gob.mx/")
    refute html =~ "Estaciones dentro de la zona"
  end

  test "agua: los límites del laboratorio van huecos; la salud, del estado" do
    html = render_component(&Bitacora.bitacora/1, perfil: perfil(ambiente()))

    assert html =~ ~s(class="punto-agua limite")
    assert html =~ "○"
    assert html =~ "&lt;10"
    assert html =~ "93.4 %"
    assert html =~ "De todo el estado: no hay cifra por municipio"
    assert html =~ "Hepatitis aguda tipo A"
    refute html =~ "(B15)</td>"
  end

  test "las citas son las de lo que trajo la zona" do
    citas =
      MapoWeb.PerfilLive.Citas.de(perfil(ambiente()), "ambiente", "https://mapo.test/perfil")

    assert Enum.any?(citas, &(&1.apa =~ "ERA5-Land"))
    assert Enum.any?(citas, &(&1.apa =~ "SINAICA"))
    assert Enum.any?(citas, &(&1.apa =~ "Anuario de Morbilidad"))

    sin_aire = ambiente(%{"aire" => %{"cdmx" => true, "estaciones" => [], "hechos" => []}})

    refute Enum.any?(
             MapoWeb.PerfilLive.Citas.de(perfil(sin_aire), "ambiente", "x"),
             &(&1.apa =~ "SINAICA")
           )
  end

  test "solo se pega al perfil de la zona que sigue consultada" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, consultada: "mun:14039", perfil: %{}}
    }

    pegado = Ambiente.recibir(socket, {:ok, {"mun:14039", {:ok, %{"clima" => %{}}}}})
    assert pegado.assigns.perfil["ambiente"] == %{"clima" => %{}}

    assert Ambiente.recibir(socket, {:ok, {"mun:14120", {:ok, %{}}}}) == socket

    assert Ambiente.recibir(socket, {:exit, :killed}).assigns.perfil["ambiente"] == %{
             "error" => true
           }
  end
end
