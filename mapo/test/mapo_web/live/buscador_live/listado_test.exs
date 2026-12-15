defmodule MapoWeb.BuscadorLive.ListadoTest do
  @moduledoc "Ordenar, comparar, colonias y metas en /buscador (sesión 60)."
  use MapoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mapo.ZonaFixtures

  alias MapoWeb.BuscadorLive.{AlMapa, Url}

  setup :register_and_log_in_user

  @datos [
    %{
      "dato" => "robo_mil",
      "nombre" => "Robos",
      "unidad" => "por mil hab. al año",
      "tema" => "Delitos",
      "niveles" => ["municipio"],
      "giro" => false
    },
    %{
      "dato" => "descargas",
      "nombre" => "Descargas",
      "unidad" => "puntos",
      "tema" => "Agua",
      "niveles" => ["municipio", "colonia"],
      "giro" => false
    },
    %{
      "dato" => "giro",
      "nombre" => "Negocios de un giro",
      "unidad" => "negocios",
      "tema" => "Negocios",
      "niveles" => ["municipio", "colonia"],
      "giro" => true
    }
  ]

  @catalogo %{
    "intenciones" => [
      %{"intencion" => "cuantos", "nombre" => "Contar", "huecos" => ["rubro", "municipios"]},
      %{"intencion" => "listado", "nombre" => "Ordenar", "huecos" => ["nivel", "dato"]},
      %{"intencion" => "comparar", "nombre" => "Comparar", "huecos" => ["varios"]},
      %{"intencion" => "perfil", "nombre" => "Perfil", "huecos" => ["municipio"]},
      %{"intencion" => "meta", "nombre" => "Meta", "huecos" => ["meta"]}
    ],
    "sectores" => [
      %{
        "sector" => "salud",
        "nombre" => "Salud",
        "buscar" => "salud",
        "rubros" => [%{"rubro" => "farmacia", "nombre" => "Farmacia", "buscar" => "farmacia"}]
      }
    ],
    "edades" => [],
    "datos" => @datos,
    "max_filtros" => 4,
    "indicadores_zonas" => []
  }

  defp feature(props), do: %{"type" => "Feature", "properties" => props, "geometry" => %{}}

  defp entendida(plantilla, extra \\ %{}) do
    base = %{"intencion" => nil, "rubro" => nil, "sector" => nil, "municipios" => []}

    Map.merge(
      %{
        "plantilla" => Map.merge(base, plantilla),
        "faltan" => [],
        "avisos" => [],
        "reconocidos" => [],
        "zona" => nil,
        "meta_ofrecida" => nil,
        "colonias" => []
      },
      extra
    )
  end

  defp listado do
    %{
      "intencion" => "listado",
      "capas" => %{
        "coropleta" => %{
          "geojson" => %{
            "type" => "FeatureCollection",
            "features" => [feature(%{"valor_choropleth" => 9.1, "area_km2" => 150.0})]
          },
          "etiqueta" => "Robos, por mil hab. al año"
        },
        "puntos" => nil
      },
      "cifras" => %{
        "que" => "Robos",
        "nivel" => "municipio",
        "orden" => "mas",
        "dato" => %{
          "clave" => "robo_mil",
          "etiqueta" => "Robos",
          "unidad" => "por mil hab. al año",
          "decimales" => 1
        },
        "columnas" => [],
        "casos" => true,
        "total" => 125,
        "cumplen" => 2,
        "fuera" => [
          %{
            "clave" => "poblacion",
            "etiqueta" => "Habitantes",
            "unidad" => "personas",
            "decimales" => 0,
            "op" => ">=",
            "valor" => 50_000.0,
            "fuera" => 101,
            "sin_dato" => 0
          }
        ],
        "nota" => "Carpetas de investigación",
        "filas" => [
          %{
            "clave" => "mun:14039",
            "nombre" => "Guadalajara",
            "detalle" => nil,
            "poblacion" => 1_385_629,
            "valor" => 9.1,
            "casos" => 12_605,
            "extras" => %{},
            "lat" => 20.6,
            "lon" => -103
          },
          %{
            "clave" => "mun:14120",
            "nombre" => "Zapopan",
            "detalle" => nil,
            "poblacion" => 1_476_491,
            "valor" => 4.1,
            "casos" => 6_053,
            "extras" => %{},
            "lat" => nil,
            "lon" => nil
          }
        ],
        "fuentes" => [
          %{"fuente" => "sesnsp", "evento" => nil, "datos" => nil, "que" => "Robos"}
        ]
      },
      "avisos" => []
    }
  end

  defp stub(opts) do
    yo = self()

    Req.Test.stub(Mapo.MapoCore, fn conn ->
      responder_zona(conn) || por_ruta(conn, yo, opts)
    end)
  end

  defp por_ruta(conn, yo, opts) do
    case conn.request_path do
      "/geo/estados" ->
        Req.Test.json(conn, %{
          "features" => [feature(%{"cvegeo" => "14", "nomgeo" => "Jalisco"})]
        })

      "/geo/municipios" ->
        Req.Test.json(conn, %{
          "features" => [
            feature(%{"cve_mun" => "120", "nomgeo" => "Zapopan"}),
            feature(%{"cve_mun" => "039", "nomgeo" => "Guadalajara"})
          ]
        })

      "/buscador/catalogo" ->
        Req.Test.json(conn, @catalogo)

      "/buscador/interpretar" ->
        Req.Test.json(conn, opts[:interpretar] || entendida(%{}))

      "/buscador/resolver" ->
        {:ok, cuerpo, conn} = Plug.Conn.read_body(conn)
        send(yo, {:resolver, Jason.decode!(cuerpo)["plantilla"]})
        Req.Test.json(conn, opts[:resolver])
    end
  end

  test "una lista se resuelve sola, dice a cuántos deja fuera y se puede volver a abrir",
       %{conn: conn} do
    stub(
      resolver: listado(),
      interpretar:
        entendida(
          %{
            "intencion" => "listado",
            "nivel" => "municipio",
            "dato" => "robo_mil",
            "orden" => "mas",
            "filtros" => [%{"dato" => "poblacion", "op" => ">=", "valor" => 50_000.0}]
          },
          %{"zona" => "ent:14"}
        )
    )

    {:ok, lv, _} = live(conn, ~p"/buscador?#{[q: "municipios con más robos"]}")
    assert_receive {:resolver, %{"dato" => "robo_mil", "municipios" => []}}
    html = render_async(lv)

    assert has_element?(lv, "#tabla-listado a[href='/perfil?zona=mun:14039']", "Guadalajara")
    assert html =~ "12,605"
    assert html =~ "Deja fuera 101 municipios."
    assert html =~ "SESNSP"
    # Una tasa no se pinta por km².
    refute html =~ "al año por km²"
    # El enlace lleva el estado: sin él, al abrirlo tomaría la zona guardada.
    ruta = assert_patch(lv)
    assert ruta =~ "zona=ent:14"
    assert ruta =~ "dato=robo_mil"
    assert ruta =~ "filtros=poblacion:min:50000"
  end

  test "la plantilla se llena a mano: nivel, dato y una condición con su número", %{conn: conn} do
    stub(resolver: listado())
    {:ok, lv, _} = live(conn, ~p"/buscador")
    form = fn p -> lv |> form("#plantilla_form", plantilla: p) |> render_change() end

    form.(%{"intencion" => "listado"})
    form.(%{"nivel" => "municipio", "dato" => "robo_mil"})
    refute has_element?(lv, "#plantilla_form button[disabled]", "Resolver")

    form.(%{"nuevo_filtro" => "descargas"})
    # Una condición sin número no se resuelve a medias.
    assert has_element?(lv, "#plantilla_form button[disabled]", "Resolver")
    form.(%{"filtros" => %{"0" => %{"valor" => "1,500", "op" => "<="}}})
    lv |> form("#plantilla_form") |> render_submit()

    assert_receive {:resolver,
                    %{"filtros" => [%{"dato" => "descargas", "op" => "<=", "valor" => 1500}]}}
  end

  test "al pasar a colonias se va el dato que solo existe por municipio", %{conn: conn} do
    stub(resolver: listado())
    {:ok, lv, _} = live(conn, ~p"/buscador")
    form = fn p -> lv |> form("#plantilla_form", plantilla: p) |> render_change() end
    form.(%{"intencion" => "listado"})
    form.(%{"nivel" => "municipio", "dato" => "robo_mil"})
    html = form.(%{"nivel" => "colonia"})

    assert html =~ "Falta: el dato."
    refute has_element?(lv, "option[value=robo_mil]")
  end

  test "comparar pone los municipios en columnas y no resalta a ninguno", %{conn: conn} do
    stub(
      interpretar: entendida(%{"intencion" => "comparar", "municipios" => ["120", "039"]}),
      resolver: %{
        "intencion" => "comparar",
        "capas" => %{"coropleta" => listado()["capas"]["coropleta"]},
        "cifras" => %{
          "que" => "Zapopan y Guadalajara",
          "municipios" => [
            %{"clave" => "14120", "nombre" => "Zapopan"},
            %{"clave" => "14039", "nombre" => "Guadalajara"}
          ],
          "temas" => [
            %{
              "tema" => "Delitos",
              "filas" => [
                %{
                  "clave" => "robo_mil",
                  "etiqueta" => "Robos",
                  "unidad" => "por mil hab.",
                  "decimales" => 1,
                  "nota" => "Lo denunciado.",
                  "valores" => [4.1, nil]
                }
              ]
            }
          ],
          "fuentes" => [
            %{"fuente" => "sesnsp", "evento" => nil, "datos" => nil, "que" => "Robos"}
          ]
        },
        "avisos" => []
      }
    )

    {:ok, lv, _} = live(conn, ~p"/buscador?#{[q: "compara Zapopan con Guadalajara"]}")
    html = render_async(lv)
    assert html =~ "no dice cuál municipio es mejor"
    assert html =~ "4.1"
    assert html =~ "sin dato"
  end

  test "varias colonias con el mismo nombre se ofrecen y al elegir se cuenta ahí", %{conn: conn} do
    stub(
      interpretar:
        entendida(%{"intencion" => "cuantos", "rubro" => "farmacia"}, %{
          "colonias" => [
            %{
              "colonia" => "14098_0135",
              "nombre" => "Lopez Cotilla",
              "municipio" => "Tlaquepaque",
              "poblacion" => 5000.0
            }
          ]
        }),
      resolver: %{
        "intencion" => "cuantos",
        "capas" => %{
          "isocrona" => %{"poligono" => %{"type" => "Polygon", "coordinates" => []}},
          "puntos" => []
        },
        "cifras" => %{
          "que" => "Farmacia",
          "unidad" => "negocios",
          "total_negocios" => 7,
          "colonia" => %{
            "clave" => "col:14098_0135",
            "nombre" => "Lopez Cotilla",
            "municipio" => "Tlaquepaque",
            "poblacion" => 5000
          }
        },
        "avisos" => []
      }
    )

    {:ok, lv, _} =
      live(conn, ~p"/buscador?#{[q: "cuántas farmacias hay en la colonia lopez cotilla"]}")

    # Con la colonia sin elegir no se contesta por el municipio de la zona.
    refute_received {:resolver, _}
    lv |> element("button[phx-click=elegir_colonia]") |> render_click()
    assert_receive {:resolver, %{"colonia" => "14098_0135", "municipios" => []}}
    html = render_async(lv)
    assert html =~ "donde viven"
    assert has_element?(lv, "#respuesta a[href='/perfil?zona=col:14098_0135']")
    refute has_element?(lv, "#respuesta .patron")
  end

  test "una meta no se abre sola: se enseña y el botón la lleva llena a /mapa", %{conn: conn} do
    stub(
      interpretar:
        entendida(%{"intencion" => "meta", "meta" => "arboles", "municipios" => ["120"]})
    )

    {:ok, lv, _} = live(conn, ~p"/buscador?#{[q: "dónde plantar árboles en Zapopan"]}")
    assert has_element?(lv, "#plantilla_form", "Dónde hace más calor")

    {:error, {:live_redirect, %{to: ruta}}} = lv |> element("#abrir-meta") |> render_click()
    assert ruta =~ "/mapa?zona=mun:14120&meta=arboles&meta_val=copa:"
    refute_received {:resolver, _}
  end

  test "una meta con giro o con punto los pide antes de abrirse", %{conn: conn} do
    stub(
      interpretar:
        entendida(%{"intencion" => "meta", "meta" => "sucursal", "municipios" => ["120"]})
    )

    {:ok, lv, _} = live(conn, ~p"/buscador?#{[q: "abrir otra sucursal en Zapopan"]}")
    refute has_element?(lv, "#abrir-meta")
    assert render(lv) =~ "Falta: el rubro."
    render_click(lv, "elegir_que", %{"que" => "rubro:farmacia"})
    render_click(lv, "click_mapa", %{"lat" => 20.7, "lon" => -103.4})

    {:error, {:live_redirect, %{to: ruta}}} = lv |> element("#abrir-meta") |> render_click()
    assert ruta =~ "meta_giro=Farmacia"
    assert ruta =~ "meta_punto=20.7,-103.4"
  end

  test "el enlace ignora lo que no existe en ese nivel" do
    leer = &Url.leer(Map.put(&1, "que", "listado"), @catalogo)

    assert leer.(%{"nivel" => "colonia", "dato" => "robo_mil"})["dato"] == nil

    assert leer.(%{
             "nivel" => "municipio",
             "dato" => "robo_mil",
             "filtros" => "descargas:max:3,robo_mil:min:x,giro:min:1,nada:min:2"
           })["filtros"] == [%{"dato" => "descargas", "op" => "<=", "valor" => 3}]

    assert Url.leer(%{"que" => "perfil", "colonia" => "<script>"}, @catalogo)["colonia"] == nil
    assert Url.leer(%{"que" => "meta", "meta" => "cruce"}, @catalogo)["meta"] == nil
  end

  test "un listado sigue en /mapa con el acetato de su dato, si la zona cabe" do
    a = %{
      resultado: %{"intencion" => "listado"},
      resuelta: %{"dato" => "descargas", "colonia" => nil},
      zona: %{"clave" => "zm:14.1.01"},
      catalogo: @catalogo
    }

    assert AlMapa.ruta(a) == "/mapa?zona=zm:14.1.01&riesgos=descargas&ver=riesgos"
    assert AlMapa.ruta(%{a | zona: %{"clave" => "ent:14"}}) == nil
    assert AlMapa.ruta(put_in(a, [:resuelta, "dato"], "robo_mil")) == nil
  end

  # Las mismas claves que reconoce mapo_core (tests/test_buscador_listado.py).
  test "las metas son las que reconoce el analizador" do
    assert MapoWeb.Metas.plantillas() |> Enum.map(& &1.clave) |> Enum.sort() ==
             ~w(agua arboles biblioteca brechas consultorio escuela guarderia mayores noche proteccion_civil rentar restaurante sin_auto sucursal transporte)
  end
end
