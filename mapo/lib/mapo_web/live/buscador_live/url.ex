defmodule MapoWeb.BuscadorLive.Url do
  @moduledoc """
  El enlace de una respuesta de `/buscador` (docs/producto/buscador.md y
  docs/producto/citar.md): la pregunta (`q`), la zona y lo que se cambió a mano
  en la plantilla, para que el enlace dé la misma respuesta aunque la pregunta
  escrita diga otra cosa. Todo valor pasa por el catálogo de mapo_core o por un
  rango; lo de fuera se ignora sin error.

  | Parámetro | Qué es |
  |---|---|
  | `que` | La intención (`donde_poner`, `cuantos`...) |
  | `rubro`, `sector` | El rubro o el sector entero |
  | `minutos` | De 1 a 120 |
  | `edad` | Un grupo de edad del catálogo |
  | `publicos=1` | Solo servicios públicos |
  | `punto` | `lat,lon` del punto de partida, dentro de México |
  | `nivel`, `dato`, `orden` | De un listado: `municipio` o `colonia`, un dato del catálogo, `menos` |
  | `filtros` | Sus condiciones: `poblacion:min:50000,robo_mil:max:5` |
  | `colonia` | `cve_col`, en lugar de los municipios |
  | `meta` | Una meta guiada |

  Los criterios y lo oculto de las zonas candidatas los pone `Candidatas.a_url/1`.

  Los municipios van en `zona` (`mun:14039,14120`).
  """

  alias MapoWeb.BuscadorLive.Plantilla
  alias MapoWeb.Cita
  alias MapoWeb.ZonaSelector

  @doc """
  La ruta de lo que se resolvió. La zona va solo si no es un estado entero; la
  plantilla, siempre que tenga intención.
  """
  def ruta(texto, zona, plantilla, ajustes \\ []),
    do: "/buscador?" <> ZonaSelector.query(params(texto, zona, plantilla, ajustes))

  @doc "Los parámetros de `ruta/4`, en su orden."
  def params(texto, zona, plantilla, ajustes \\ []) do
    base = if String.trim(texto || "") != "", do: [q: texto], else: []

    zona =
      case zona do
        %{"tipo" => t, "clave" => clave} when t != "estado" -> [zona: clave]
        # Un listado del estado entero lo dice: sin zona, al abrir tomaría la guardada.
        %{"clave" => clave} -> if plantilla["intencion"] == "listado", do: [zona: clave], else: []
        _ -> []
      end

    base ++ zona ++ plantilla(plantilla) ++ ajustes
  end

  # El enlace de una pregunta: la zona va solo si no es un estado entero (con
  # el estado basta la pregunta, como en los enlaces de antes de la 29).
  def pregunta(texto, %{"tipo" => t, "clave" => clave}) when t != "estado",
    do: "/buscador?" <> URI.encode_query(q: texto) <> "&" <> ZonaSelector.query(zona: clave)

  def pregunta(texto, _zona), do: "/buscador?" <> URI.encode_query(q: texto)

  defp plantilla(%{"intencion" => nil}), do: []

  defp plantilla(p) do
    [
      que: p["intencion"],
      rubro: p["rubro"],
      sector: p["sector"],
      minutos: p["minutos"],
      edad: p["edad"],
      publicos: if(p["solo_publicos"], do: 1),
      punto: p["lat"] && p["lon"] && "#{p["lat"]},#{p["lon"]}",
      colonia: p["colonia"],
      meta: p["meta"]
    ]
    |> Kernel.++(listado(p))
    |> Enum.reject(fn {_, v} -> is_nil(v) end)
  end

  defp listado(%{"intencion" => "listado"} = p) do
    filtros =
      for %{"dato" => d, "op" => op, "valor" => v} <- p["filtros"] || [], is_number(v) do
        "#{d}:#{if op == "<=", do: "max", else: "min"}:#{Plantilla.numero(v)}"
      end

    [
      nivel: p["nivel"],
      dato: p["dato"],
      orden: if(p["orden"] == "menos", do: "menos"),
      filtros: if(filtros != [], do: Enum.join(filtros, ","))
    ]
  end

  defp listado(_), do: []

  @doc """
  Los campos de la plantilla que trae la URL, ya validados. `%{}` si el enlace
  no trae intención (los de antes de la sesión 32 solo traen `q`).
  """
  def leer(params, catalogo) when is_map(catalogo) do
    intenciones = Enum.map(catalogo["intenciones"], & &1["intencion"])

    if params["que"] in intenciones do
      %{"intencion" => params["que"], "solo_publicos" => params["publicos"] == "1"}
      |> Map.merge(que(params, catalogo))
      |> Map.merge(minutos(params["minutos"]))
      |> Map.merge(edad(params["edad"], catalogo))
      |> Map.merge(punto(params["punto"]))
      |> Map.merge(lugares(params, catalogo["datos"] || []))
    else
      %{}
    end
  end

  def leer(_params, _catalogo), do: %{}

  # Lo de la sesión 60. Un dato que no existe en ese nivel se ignora: queda su hueco.
  defp lugares(%{"que" => "listado"} = params, datos) do
    nivel = if params["nivel"] in ~w(municipio colonia), do: params["nivel"]
    validos = for d <- datos, nivel in d["niveles"], do: d["dato"]

    %{
      "nivel" => nivel,
      "dato" => if(params["dato"] in validos, do: params["dato"]),
      "orden" => if(params["orden"] == "menos", do: "menos", else: "mas"),
      "filtros" => filtros(params["filtros"], validos)
    }
  end

  defp lugares(%{"que" => "meta", "meta" => m}, _datos),
    do: if(MapoWeb.Metas.elegible?(m), do: %{"meta" => m}, else: %{})

  defp lugares(%{"que" => q, "colonia" => c}, _datos)
       when q in ~w(cuantos perfil) and is_binary(c),
       do: if(c =~ ~r/^\w{5,20}$/, do: %{"colonia" => c}, else: %{})

  defp lugares(_params, _datos), do: %{}

  defp filtros(texto, validos) when is_binary(texto) do
    for parte <- String.split(texto, ","),
        [dato, op, valor] <- [String.split(parte, ":")],
        dato in validos and dato != "giro" and op in ~w(min max),
        n = Plantilla.numero(valor),
        do: %{"dato" => dato, "op" => if(op == "max", do: "<=", else: ">="), "valor" => n}
  end

  defp filtros(_, _), do: []

  defp que(params, catalogo) do
    rubros = for s <- catalogo["sectores"], x <- s["rubros"], do: x["rubro"]
    sectores = Enum.map(catalogo["sectores"], & &1["sector"])

    cond do
      params["rubro"] in rubros -> %{"rubro" => params["rubro"], "sector" => nil}
      params["sector"] in sectores -> %{"rubro" => nil, "sector" => params["sector"]}
      true -> %{}
    end
  end

  defp minutos(texto) when is_binary(texto) do
    case Integer.parse(texto) do
      {n, ""} when n in 1..120 -> %{"minutos" => n}
      _ -> %{}
    end
  end

  defp minutos(_), do: %{}

  defp edad(e, catalogo) when is_binary(e) do
    if Enum.any?(catalogo["edades"], &(&1["edad"] == e)), do: %{"edad" => e}, else: %{}
  end

  defp edad(_, _), do: %{}

  # El mismo recuadro de México que el alcance de `/mapa` (docs/producto/citar.md).
  defp punto(texto) when is_binary(texto) do
    with [a, b] <- String.split(texto, ","),
         {lat, ""} <- Float.parse(a),
         {lon, ""} <- Float.parse(b),
         true <- lat >= 14 and lat <= 33.5 and lon >= -119 and lon <= -85 do
      %{"lat" => lat, "lon" => lon}
    else
      _ -> %{}
    end
  end

  defp punto(_), do: %{}

  @doc "Si dos rutas llevan a lo mismo, sin importar el orden de los parámetros."
  def misma?(nil, _uri), do: false

  def misma?(ruta, uri) do
    a = URI.parse(ruta)
    b = URI.parse(uri)
    a.path == b.path and URI.decode_query(a.query || "") == URI.decode_query(b.query || "")
  end

  # Las fuentes de cada intención: las mismas del pie de la respuesta.
  @fuentes %{
    "donde_poner" => [{"denue", nil}, {"censo", "2020"}, {"osm", nil}],
    "cuantos" => [{"denue", nil}],
    "cuantos_cerca" => [{"denue", nil}, {"osm", nil}],
    "donde_contratar" => [{"censo", "2020"}, {"enoe", nil}]
  }

  @doc "Las citas de una respuesta, con el empleo del IMSS y los Censos Económicos si salieron."
  def citas(%{"intencion" => i, "cifras" => %{"fuentes" => fuentes}}, enlace)
      when i in ~w(listado comparar) do
    for f <- fuentes,
        ref <- MapoWeb.Eventos.fuentes(f["evento"]) || [f["fuente"]],
        cita = Cita.armar(ref, que: f["que"], datos: f["datos"], enlace: enlace),
        uniq: true,
        do: cita
  end

  def citas(resultado, enlace) do
    cifras = resultado["cifras"] || %{}
    empleo = cifras["empleo_formal"]

    fuentes =
      Map.get(@fuentes, resultado["intencion"], []) ++
        if(empleo,
          do: [{"imss", empleo["periodo"] && MapoWeb.Cifras.mes(empleo["periodo"])}],
          else: []
        ) ++ if(cifras["economia"], do: [{"censos_economicos", "2023"}], else: [])

    for {fuente, datos} <- fuentes,
        cita = Cita.armar(fuente, que: cifras["que"], datos: datos, enlace: enlace),
        do: cita
  end
end
