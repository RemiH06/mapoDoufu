defmodule MapoWeb.Catalogo do
  @moduledoc """
  El catálogo de Mapo visto como capas (docs/producto/datos.md, "Tabla por capa"):
  la tinta y el ícono de cada tema de fuentes, y cada capa que hoy se puede poner
  en `/mapa`, con las fuentes del catálogo de `/datos` que lee. Es la lista que
  mostrará "Añadir capa" en la charola.

  La tinta de un tema es la de un enfoque (`--f-*`, con sus variantes de
  daltonismo y alto contraste): hay 13 temas y 7 tintas, así que varios temas la
  comparten; el ícono y el nombre van siempre al lado y son los que distinguen.
  """

  use MapoWeb, :verified_routes

  alias MapoWeb.{Cotejo, Eventos}
  alias MapoWeb.InventarioLive.Usos

  # tema => {enfoque, ícono}
  @temas %{
    "Población y territorio" => {"demografia", "poblacion"},
    "Vivienda" => {"urbanismo", "vivienda"},
    "Gobierno y finanzas" => {"urbanismo", "gobierno"},
    "Economía y empleo" => {"comercio", "economia"},
    "Suelo, campo y naturaleza" => {"comercio", "agricultura"},
    "Calle a pie" => {"movilidad", "calle"},
    "Movilidad" => {"movilidad", "movilidad"},
    "Clima y aire" => {"consumo", "clima"},
    "Agua" => {"laboral", "agua_superficial"},
    "Riesgos" => {"laboral", "riesgos"},
    "Salud" => {"seguridad", "salud"},
    "Educación" => {"seguridad", "educacion"},
    "Seguridad" => {"seguridad", "seguridad"}
  }

  @doc "La tinta (enfoque) y el ícono de un tema; uno nuevo sale neutro."
  def tema(nombre) do
    {enfoque, icono} = Map.get(@temas, nombre, {"urbanismo", "municipios"})
    %{enfoque: enfoque, icono: icono}
  end

  # Los acetatos de /mapa: {id, nombre, ícono, enfoque, uso en Usos o fuentes}.
  # La isócrona, la meta y tus datos no leen una fuente del catálogo.
  @acetatos [
    {"coropleta", "Censo por AGEB", "poblacion", "demografia", :censo},
    {"grados", "Rezago y marginación", "grados", "demografia", :grados},
    {"calle", "Calle a pie", "calle", "movilidad", :calle},
    {"vivienda", "Vivienda", "vivienda", "urbanismo", :vivienda},
    {"voronoi", "Área por negocio", "economia", "comercio", :negocios},
    {"zonas", "Zonas candidatas", "alcance", "comercio", :zonas},
    {"transporte", "Transporte público", "movilidad", "movilidad", :transporte},
    {"riesgos", "Riesgos", "riesgos", "laboral", :riesgos_mapa},
    {"servicios", "Servicios", "servicios", "movilidad", :servicios},
    {"coloreado", "Municipios", "municipios", "urbanismo", :municipios},
    {"isocrona", "Alcance en auto", "alcance", "movilidad", []},
    {"meta", "Meta", "meta", "seguridad", []},
    {"propios", "Tus datos", "propios", "consumo", []}
  ]

  # Peligros y eventos del acetato Riesgos: la fuente del catálogo de cada uno.
  @fuente_peligro %{
    "agua_superficial" => ["renameca"],
    "agua_subterranea" => ["renameca"],
    "descargas" => ["repda"],
    "retc" => ["emisiones"],
    "fuego" => ["incendios"],
    "acuifero" => ["acuiferos"],
    "sequia" => ["sequia"],
    "anp" => ["anp"],
    "sismos" => ["geologicos"],
    "masa" => ["geologicos"],
    "subsidencia" => ["geologicos"],
    "volcanes" => ["geologicos"],
    "ciclones" => ["ciclones"],
    "declaratorias" => ["declaratorias"]
  }

  # Los destinos de cada servicio; los minutos salen siempre de "accesibilidad".
  @fuente_servicio %{
    "centro_salud" => ["clues"],
    "umf_imss" => ["clues"],
    "hospital_publico" => ["clues"],
    "preescolar_publico" => ["sep"],
    "primaria_publica" => ["sep"],
    "secundaria_publica" => ["sep"],
    "media_superior_publica" => ["sep"],
    "supermercado" => ["denue"],
    "transporte_masivo" => [],
    "parada_transporte" => ["gtfs"],
    "parada_frecuente" => ["gtfs"]
  }

  @grupos [
    {"acetatos", "Acetatos de /mapa"},
    {"peligros", "Peligros, dentro de Riesgos"},
    {"eventos", "Lo que ha pasado, dentro de Riesgos"},
    {"servicios", "Servicios, dentro de Servicios"}
  ]

  def grupos, do: @grupos

  @doc """
  Todas las capas, en el orden de los grupos: `%{id, nombre, icono, enfoque,
  grupo, fuentes, params, otras}`. `params` es lo que abre la capa en /mapa (sin
  zona); `otras`, las demás vistas que la dibujan: `[{texto, vista, params}]`.
  """
  def capas do
    acetatos =
      for {id, nombre, icono, enfoque, uso} <- @acetatos do
        %{
          id: id,
          nombre: nombre,
          icono: icono,
          enfoque: enfoque,
          grupo: "acetatos",
          fuentes: fuentes_acetato(uso),
          params: [ver: id],
          otras: otras_acetato(id)
        }
      end

    eventos = Eventos.claves()

    peligros =
      for {clave, titulo} <- Cotejo.dibujables() do
        %{
          id: "peligro-" <> clave,
          nombre: titulo,
          icono: clave,
          enfoque: "laboral",
          grupo: if(clave in eventos, do: "eventos", else: "peligros"),
          fuentes: Map.get(@fuente_peligro, clave, []),
          params: [ver: "riesgos", riesgos: clave],
          otras: [{"Riesgos, solo este peligro", :riesgos, [peligro: clave]}]
        }
      end

    servicios =
      for {clave, _corto, titulo} <- Cotejo.servicios("pie") do
        %{
          id: "servicio-" <> clave,
          nombre: titulo,
          icono: clave,
          enfoque: "movilidad",
          grupo: "servicios",
          fuentes: Map.get(@fuente_servicio, clave, []) ++ ["accesibilidad"],
          params: [ver: "servicios", servicio: clave, modo: "pie"],
          otras: [{"Accesibilidad, solo este servicio", :accesibilidad, [servicio: clave]}]
        }
      end

    acetatos ++ Enum.sort_by(peligros, &(&1.grupo == "eventos")) ++ servicios
  end

  defp otras_acetato("riesgos"), do: [{"Riesgos", :riesgos, []}]
  defp otras_acetato("servicios"), do: [{"Accesibilidad", :accesibilidad, []}]
  defp otras_acetato(_), do: []

  # Las fuentes de Riesgos son las de todos sus peligros y eventos.
  defp fuentes_acetato(:riesgos_mapa),
    do: @fuente_peligro |> Map.values() |> List.flatten() |> Enum.uniq() |> Enum.sort()

  defp fuentes_acetato(uso) when is_atom(uso), do: uso |> Usos.fuentes_de() |> Enum.sort()
  defp fuentes_acetato(fuentes), do: fuentes

  @doc "Las capas que leen la fuente `clave`."
  def capas_de(capas, clave), do: Enum.filter(capas, &(clave in &1.fuentes))

  @doc "El enlace que abre la capa en /mapa, ya en la zona del lugar (`ent:14`, `mun:14039`)."
  def ruta(capa, zona), do: ~p"/mapa?#{params([zona: zona] ++ capa.params)}"

  @doc """
  Los mapas que dibujan la capa, `[{texto, ruta}]`, ya en la zona: primero
  /mapa y luego las vistas que la tienen en su plano (/riesgos, /accesibilidad).
  """
  def mapas(capa, zona) do
    otras =
      for {texto, vista, extra} <- capa.otras do
        {texto, ruta_vista(vista, params([zona: zona] ++ extra))}
      end

    [{"Mapa", ruta(capa, zona)} | otras]
  end

  # En el país, sin zona ni nada más, la vista va sin "?".
  defp ruta_vista(:riesgos, []), do: ~p"/riesgos"
  defp ruta_vista(:accesibilidad, []), do: ~p"/accesibilidad"
  defp ruta_vista(:riesgos, params), do: ~p"/riesgos?#{params}"
  defp ruta_vista(:accesibilidad, params), do: ~p"/accesibilidad?#{params}"

  defp params(lista), do: Enum.reject(lista, &is_nil(elem(&1, 1)))
end
