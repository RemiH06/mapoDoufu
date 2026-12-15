defmodule MapoWeb.Mapas.SeguirTest do
  use Mapo.DataCase, async: true

  import Mapo.AccountsFixtures
  import Mapo.TeamsFixtures
  import MapoWeb.MapaHelpers

  alias Mapo.Mapas
  alias Mapo.Teams
  alias MapoWeb.Mapas.Seguir

  @base %{
    "zona" => "mun:14120",
    "candidatas" => "rubro:floreria",
    "c_minimo" => "4000",
    "c_ocultas" => "1412000010010",
    "riesgos" => "retc",
    "cerca" => "500",
    "ver" => "zonas"
  }

  setup do
    stub_estados_y_municipio(fn conn -> Req.Test.json(conn, %{"cargada" => "2026-12-01"}) end)
    %{scope: user_scope_fixture()}
  end

  defp guardar(scope, params, extra \\ %{}) do
    {:ok, m} =
      Mapas.crear(
        scope,
        Map.merge(%{"nombre" => "Original", "vista" => "mapa", "params" => params}, extra)
      )

    m
  end

  defp ligar(scope, original, propias \\ []) do
    {:ok, m} = Seguir.crear(scope, original.id, "Ligado", propias)
    m
  end

  defp cambiar(scope, mapa, params) do
    {:ok, m} = Mapas.actualizar(scope, mapa, %{"params" => params})
    m
  end

  defp estados(scope, mapa) do
    mapa = Mapas.obtener(scope, mapa.id)
    mapa |> Seguir.estados(Seguir.original(scope, mapa)) |> Map.new()
  end

  test "todo parámetro que escribe /mapa es de una parte o es pasajero" do
    # Si un acetato nuevo no entra en `Combinar`, un mapa ligado no lo traería.
    fuente = File.read!("lib/mapo_web/live/mapa_live/url.ex")
    [_, claves] = Regex.run(~r/@claves_url ~w\(([^)]*)\)a/, fuente)

    sueltas =
      for clave <- String.split(claves) -- ~w(sesion mapa),
          Seguir.partir("mapa", %{clave => "1"}) == %{},
          do: clave

    assert Enum.sort(sueltas) == ~w(c_orden ficha meta_orden ver)
  end

  test "trae lo que cambió, lo que se agregó y lo que se quitó", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    assert x.params == @base
    assert Enum.all?(estados(scope, x), fn {_, e} -> e == :igual end)

    nuevo =
      @base |> Map.drop(~w(riesgos cerca)) |> Map.merge(%{"c_minimo" => "9", "grado" => "rezago"})

    cambiar(scope, original, nuevo)

    assert estados(scope, x) == %{
             "zona" => :igual,
             "zonas" => :cambio,
             "oculto" => :igual,
             "riesgos" => :cambio,
             "grados" => :cambio
           }

    # Nada llega solo.
    assert Mapas.obtener(scope, x.id).params == @base
    assert {:ok, %{params: ^nuevo}} = Seguir.traer(scope, x.id)
    assert Enum.all?(estados(scope, x), fn {_, e} -> e == :igual end)
    assert Mapas.obtener(scope, original.id).params == nuevo
  end

  test "lo que se tocó se queda, y se puede volver a lo del original", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    cambiar(scope, x, Map.put(@base, "cerca", "1000"))
    cambiar(scope, original, Map.merge(@base, %{"cerca" => "200", "c_minimo" => "9"}))

    assert %{"riesgos" => :propia, "zonas" => :cambio} = estados(scope, x)
    {:ok, traido} = Seguir.traer(scope, x.id)
    assert %{"cerca" => "1000", "c_minimo" => "9"} = traido.params
    assert estados(scope, x)["riesgos"] == :propia

    {:ok, vuelto} = Seguir.volver(scope, x.id, "riesgos")
    assert vuelto.params["cerca"] == "200"
    assert estados(scope, x)["riesgos"] == :igual
    assert {:error, _} = Seguir.volver(scope, x.id, "riesgos")
  end

  test "lo que se agrega y lo que se quita en el ligado es suyo", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    suyo = @base |> Map.drop(~w(riesgos cerca)) |> Map.put("municipios", "1")
    cambiar(scope, x, suyo)
    cambiar(scope, original, Map.merge(@base, %{"c_minimo" => "9", "cerca" => "200"}))

    {:ok, traido} = Seguir.traer(scope, x.id)
    assert traido.params == Map.put(suyo, "c_minimo", "9")
  end

  test "ocultar en la versión limpia no suelta los criterios", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    cambiar(scope, x, Map.put(@base, "c_ocultas", "1412000010010,1412000010025"))
    cambiar(scope, original, Map.put(@base, "c_minimo", "9"))

    {:ok, traido} = Seguir.traer(scope, x.id)
    assert traido.params["c_minimo"] == "9"
    assert traido.params["c_ocultas"] == "1412000010010,1412000010025"
  end

  test "los mismos criterios en otra ciudad: ni la zona ni lo oculto", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original, ["zona"])
    otra = @base |> Map.delete("c_ocultas") |> Map.put("zona", "mun:19039")
    cambiar(scope, x, otra)

    cambiar(
      scope,
      original,
      Map.merge(@base, %{"zona" => "mun:14039", "c_minimo" => "9", "c_ocultas" => "1403900010010"})
    )

    assert %{"zona" => :propia, "oculto" => :propia, "zonas" => :cambio} =
             estados = estados(scope, x)

    refute Seguir.vuelve?(Map.to_list(estados), "oculto")
    {:ok, traido} = Seguir.traer(scope, x.id)
    assert traido.params == Map.put(otra, "c_minimo", "9")

    {:ok, vuelto} = Seguir.volver(scope, x.id, "zona")
    assert vuelto.params["zona"] == "mun:14039"
  end

  test "cómo va la tabla o qué cinta está abierta no cuenta", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    cambiar(scope, x, Map.merge(@base, %{"ver" => "riesgos", "c_orden" => "minutos"}))
    cambiar(scope, original, Map.delete(@base, "ver"))
    assert Enum.all?(estados(scope, x), fn {_, e} -> e == :igual end)
  end

  test "si el original quita un acetato, se va lo que tenía oculto", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    cambiar(scope, x, Map.put(@base, "c_ocultas", "1412000010025"))
    cambiar(scope, original, Map.drop(@base, ~w(candidatas c_minimo c_ocultas)))

    {:ok, traido} = Seguir.traer(scope, x.id)
    refute Map.has_key?(traido.params, "c_ocultas")
    refute Map.has_key?(traido.params, "candidatas")
  end

  test "en el buscador, el texto de la pregunta no se queda con otra zona", %{scope: scope} do
    florerias = %{
      "q" => "florerías en Zapopan",
      "zona" => "mun:14120",
      "que" => "donde_poner",
      "rubro" => "floreria"
    }

    panaderias = %{florerias | "q" => "panaderías en Zapopan", "rubro" => "panaderia"}
    original = guardar(scope, florerias, %{"vista" => "buscador"})
    igual = ligar(scope, original)
    otra = ligar(scope, original, ["zona"])
    cambiar(scope, otra, %{florerias | "zona" => "mun:19039"})
    cambiar(scope, original, panaderias)

    assert {:ok, %{params: ^panaderias}} = Seguir.traer(scope, igual.id)
    {:ok, traido} = Seguir.traer(scope, otra.id)
    assert traido.params == panaderias |> Map.delete("q") |> Map.put("zona", "mun:19039")
  end

  test "un plan de reparto: las paradas del otro, la flota propia", %{scope: scope} do
    plan = %{"paradas" => "20.7,-103.4,d1;20.6,-103.3,1", "flota" => "van,1,50,9,1"}
    original = guardar(scope, plan, %{"vista" => "logistica"})
    x = ligar(scope, original)
    cambiar(scope, x, Map.merge(plan, %{"flota" => "moto,2,5,30,1", "rutas" => "1"}))
    cambiar(scope, original, %{plan | "paradas" => "20.7,-103.4,d1;20.5,-103.2,1"})

    {:ok, traido} = Seguir.traer(scope, x.id)

    assert traido.params == %{
             "paradas" => "20.7,-103.4,d1;20.5,-103.2,1",
             "flota" => "moto,2,5,30,1",
             "rutas" => "1"
           }
  end

  test "hay que seguir algo, y los planes juntos no se siguen", %{scope: scope} do
    original = guardar(scope, @base)

    assert {:error, "Sigue al menos" <> _} =
             Seguir.crear(scope, original.id, "X", ~w(zona zonas riesgos))

    juntos = guardar(scope, %{"a" => "1"}, %{"vista" => "logistica/juntos"})
    assert {:error, _} = Seguir.crear(scope, juntos.id, "X", [])
    ajeno = guardar(user_scope_fixture(), @base)
    assert {:error, _} = Seguir.crear(scope, ajeno.id, "X", [])
  end

  test "borrado el original, se queda con lo último", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    {:ok, _} = Mapas.borrar(scope, original)

    x = Mapas.obtener(scope, x.id)
    assert x.params == @base
    assert x.sigue["nombre"] == "Original"
    assert Seguir.original(scope, x) == nil
    assert {:error, "Ya no se puede ver" <> _} = Seguir.traer(scope, x.id)

    {:ok, suelto} = Mapas.dejar_de_seguir(scope, x)
    assert suelto.sigue == nil
  end

  test "sin acceso no se trae nada, y al recuperarlo se vuelve a seguir", %{scope: scope} do
    duena = user_scope_fixture()
    team = team_fixture(duena)
    membresia = membership_fixture(%{team_id: team.id, user_id: scope.user.id})
    original = guardar(duena, @base, %{"team_id" => team.id})
    x = ligar(scope, original)
    assert x.team_id == nil

    Teams.delete_membership(membresia)
    cambiar(duena, original, Map.put(@base, "c_minimo", "9"))
    assert {:error, "Ya no se puede ver" <> _} = Seguir.traer(scope, x.id)
    assert Seguir.cambios(Map.to_list(estados(scope, x))) == []

    membership_fixture(%{team_id: team.id, user_id: scope.user.id})
    assert {:ok, %{params: %{"c_minimo" => "9"}}} = Seguir.traer(scope, x.id)
  end

  test "quien solo ve el ligado no puede traer ni desligar", %{scope: scope} do
    otra = user_scope_fixture()
    team = team_fixture(scope)
    membership_fixture(%{team_id: team.id, user_id: otra.user.id})
    original = guardar(scope, @base, %{"team_id" => team.id})
    x = ligar(scope, original)
    {:ok, x} = Mapas.actualizar(scope, x, %{"team_id" => team.id})
    cambiar(scope, original, Map.put(@base, "c_minimo", "9"))

    assert {:error, "Solo quien" <> _} = Seguir.traer(otra, x.id)
    assert {:error, "Solo quien" <> _} = Mapas.dejar_de_seguir(otra, x)
    assert Mapas.obtener(scope, x.id).params == @base
  end

  test "una copia de un ligado no sigue a nadie, y el formulario no puede ligar", %{scope: scope} do
    original = guardar(scope, @base)
    x = ligar(scope, original)
    {:ok, copia} = Mapas.duplicar(scope, x, "Copia")
    assert {copia.sigue, copia.sigue_id} == {nil, nil}

    {:ok, copia} =
      Mapas.actualizar(scope, copia, %{"sigue_id" => original.id, "sigue" => %{"base" => %{}}})

    assert {copia.sigue, copia.sigue_id} == {nil, nil}
  end
end
