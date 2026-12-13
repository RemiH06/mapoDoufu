defmodule MapoWeb.CruceTest do
  use ExUnit.Case, async: true

  alias MapoWeb.Mapas.Combinar
  alias MapoWeb.Mapas.Cruce
  alias MapoWeb.Metas

  @catalogo %{
    "intenciones" => [%{"intencion" => "donde_poner"}, %{"intencion" => "perfil"}],
    "edades" => [],
    "sectores" => [
      %{
        "sector" => "comercio",
        "nombre" => "Comercio",
        "rubros" => [%{"rubro" => "floreria", "nombre" => "Florería"}]
      }
    ],
    "indicadores_zonas" => [%{"indicador" => "pobtot", "nombre" => "Población total"}]
  }

  @florerias %{
    "zona" => "mun:14120",
    "candidatas" => "rubro:floreria",
    "c_minimo" => "4000",
    "c_lejos" => "5",
    "c_ocultas" => "1412000010001"
  }

  describe "criterios" do
    test "las zonas candidatas son dos; lo vacío se queda vacío" do
      assert [
               %{tipo: "gente", indicador: "pobtot", op: ">=", valor: 4000},
               %{tipo: "giro", rubro: "floreria", op: ">=", valor: 5, solo_publicos: false}
             ] = Cruce.criterios(@florerias)

      assert [%{valor: nil}, %{op: "<=", valor: 3}] =
               Cruce.criterios(%{"candidatas" => "sector:comercio", "c_cerca" => "3"})
    end

    test "servicios, riesgos con punto y cada alcance" do
      assert [
               %{tipo: "servicio", servicio: "centro_salud", modo: "pie", op: "<=", valor: 15},
               %{tipo: "riesgo", peligros: ["retc"], op: ">=", cerca_m: 500},
               %{tipo: "alcance", lat: 20.7, lon: -103.4, valor: 10},
               %{tipo: "alcance", lat: 20.6, valor: 5}
             ] =
               Cruce.criterios(%{
                 "servicio" => "centro_salud",
                 "modo" => "pie",
                 "umbral" => "15",
                 "riesgos" => "retc,acuifero",
                 "cerca" => "500",
                 "alcance" => "20.7,-103.4,10;20.6,-103.3,5"
               })
    end

    test "de una meta, los apagados no entran" do
      params = %{
        "meta" => "transporte",
        "meta_val" => "densos:100,frecuente:10,sin_auto:",
        "meta_fuera" => "frecuente"
      }

      assert [%{tipo: "densidad", valor: 100}, %{tipo: "censo", valor: nil}] =
               Cruce.criterios(params)
    end

    test "lo que solo se pinta no trae ninguno" do
      params = %{"censo" => "pobtot", "negocios" => "Florería", "calle" => "banqueta"}
      assert Cruce.criterios(params) == []
      assert Combinar.sin_cruce(params) == ~w(voronoi calle coropleta)
    end
  end

  test "lo que piden los dos va una vez y dice que es de los dos" do
    a = Cruce.criterios(@florerias)
    b = Cruce.criterios(%{@florerias | "c_lejos" => "9"})
    assert [12, 1, 2] = Enum.map(Cruce.juntar(a, b), & &1.origen)
  end

  test "el lado se voltea en servicios y en riesgos" do
    [s, r] =
      Cruce.criterios(%{
        "servicio" => "umf_imss",
        "modo" => "auto",
        "umbral" => "10",
        "riesgos" => "retc"
      })

    assert Cruce.lado(s) == "cerca" and Cruce.lado(r) == "cerca"
    assert Cruce.poner_lado(s, "lejos").op == ">"
    assert Cruce.poner_lado(r, "lejos").op == "<"
    assert Cruce.poner_lado(s, "nada") == s
  end

  describe "el enlace" do
    test "ida y vuelta de todos los tipos" do
      criterios =
        Cruce.juntar(
          Cruce.criterios(
            Map.merge(@florerias, %{
              "servicio" => "centro_salud",
              "modo" => "pie",
              "umbral" => "15",
              "riesgos" => "retc,fuego",
              "cerca" => "500",
              "alcance" => "20.7,-103.4,10"
            })
          ),
          Cruce.criterios(%{
            "meta" => "sucursal",
            "meta_val" => "gente:,competencia:5,ocupada:40.5,lejos:15",
            "meta_giro" => "café; té ~ más",
            "meta_punto" => "20.7,-103.4"
          })
        )

      assert {:ok, leidos} = criterios |> Cruce.a_texto() |> Cruce.de_texto()

      limpiar = fn lista ->
        Enum.map(lista, &if(&1[:giro], do: %{&1 | giro: "x"}, else: &1))
      end

      assert limpiar.(leidos) == limpiar.(criterios)

      params =
        Map.new(Metas.a_url(%{plantilla: "cruce", cruce: criterios}, ["c_b"]), fn {k, v} ->
          {to_string(k), v}
        end)

      assert {:ok, %{plantilla: "cruce"} = estado, ["c_b"]} = Metas.de_url(params)
      assert ["c_a", "c_b" | _] = Enum.map(Metas.criterios(estado), & &1.id)
      refute Enum.any?(Metas.criterios(estado), &is_map_key(&1, :origen))
    end

    test "uno que no se entiende tira todo el cruce" do
      bueno = "1~densidad~min~100"
      assert {:ok, [_]} = Cruce.de_texto(bueno)

      for malo <- [
            "",
            "#{bueno};2~nada~min~1",
            "3~densidad~min~100",
            "1~densidad~igual~100",
            "1~servicio~umf_imss~pie~max~",
            "1~alcance~auto~x~-103~max~10",
            "1~giro~floreria~~min~5",
            Enum.map_join(1..13, ";", fn n -> "1~densidad~min~#{n}" end)
          ],
          do: assert(Cruce.de_texto(malo) == :error, malo)
    end
  end

  test "cada criterio dice de qué mapa viene" do
    {:ok, c} = Cruce.de_texto("1~densidad~min~1;12~densidad~min~2")

    assert Cruce.de_quien(c, [%{"nombre" => "A"}, %{"nombre" => "B"}]) ==
             %{"c_a" => "A", "c_b" => "A y B"}

    assert Cruce.de_quien(c, nil)["c_a"] == "el primer mapa"
  end

  test "en palabras" do
    [gente, giro] = Cruce.criterios(@florerias)
    assert Cruce.texto(gente, @catalogo) == "Población total: 4,000 o más"
    assert Cruce.texto(giro, @catalogo) == "«Florería» más cercano en auto: 5 min o más"
    assert Cruce.texto(%{gente | valor: nil}, @catalogo) =~ "la mediana o más"
  end

  describe "agregar" do
    test "sin choques quedan los acetatos de los dos" do
      b = %{"zona" => "mun:14120", "riesgos" => "retc", "cerca" => "500", "ver" => "riesgos"}
      assert Combinar.choques(@florerias, b, @catalogo) == []
      assert {:ok, junto} = Combinar.agregar(@florerias, b, "mun:14120", %{})
      assert junto == Map.merge(@florerias, b)
    end

    test "un choque sin decidir no se resuelve solo" do
      b = %{@florerias | "c_minimo" => "100"}

      assert [%{que: "zonas", opciones: [{"a", de_a}, {"b", _}]}] =
               Combinar.choques(@florerias, b, @catalogo)

      assert de_a =~ "Florería" and de_a =~ "1 ocultas"
      assert {:error, "zonas"} = Combinar.agregar(@florerias, b, "mun:14120", %{})

      assert {:ok, %{"c_minimo" => "100"}} =
               Combinar.agregar(@florerias, b, "mun:14120", %{"zonas" => "b"})
    end

    test "los ajustes del que no queda no se mezclan" do
      a = %{"candidatas" => "rubro:floreria", "c_lejos" => "5"}
      b = %{"candidatas" => "rubro:floreria", "c_cerca" => "3"}
      assert {:ok, junto} = Combinar.agregar(a, b, "ent:14", %{"zonas" => "b"})
      refute is_map_key(junto, "c_lejos")
    end

    test "los alcances se pueden juntar mientras quepan" do
      a = %{"alcance" => "20.7,-103.4,10"}
      b = %{"alcance" => "20.6,-103.3,5;20.7,-103.4,10"}
      assert [%{opciones: [_, _, {"juntos", _}]}] = Combinar.choques(a, b, @catalogo)

      assert {:ok, %{"alcance" => "20.7,-103.4,10;20.6,-103.3,5"}} =
               Combinar.agregar(a, b, "ent:14", %{"isocrona" => "juntos"})
    end

    test "las filas fijas siguen a su tabla" do
      a = %{"riesgos" => "retc", "tabla" => "municipios", "fijas" => "x"}
      b = %{"servicio" => "umf_imss", "stabla" => "municipios", "fijas" => "y"}
      assert Combinar.choques(a, b, @catalogo) == []

      assert {:ok, %{"riesgos" => "retc", "servicio" => "umf_imss"}} =
               Combinar.agregar(a, b, nil, %{})
    end
  end

  test "solo se unen zonas de municipios enteros" do
    muns = fn claves ->
      %{"tipo" => "municipios", "municipios" => Enum.map(claves, &%{"cvegeo" => &1})}
    end

    assert Combinar.unir_zonas(muns.(~w(14039 14120)), muns.(~w(14120 14098))) ==
             "mun:14039,14120,14098"

    assert Combinar.unir_zonas(muns.(~w(14039)), %{"tipo" => "colonia", "municipios" => []}) ==
             nil
  end

  test "una respuesta del buscador se lee como acetatos" do
    mapa = %Mapo.Mapas.Mapa{
      vista: "buscador",
      params: %{
        "q" => "x",
        "que" => "donde_poner",
        "rubro" => "floreria",
        "zona" => "mun:14120",
        "minimo" => "4000",
        "lejos" => "5",
        "ocultas" => "1412000010001"
      }
    }

    assert Map.take(Combinar.en_mapa(mapa, @catalogo), Map.keys(@florerias)) == @florerias
    assert Combinar.en_mapa(%{mapa | params: %{"que" => "perfil"}}, @catalogo) == nil
  end
end
