defmodule MapoWeb.MapaLive.Citas do
  @moduledoc """
  "Cómo citar" de /mapa (docs/producto/citar.md): las fuentes de cada
  acetato público puesto, con la original primero, su versión y el enlace,
  y la lista de fuentes que lleva el mapa completo. Lee lo que tiene puesto
  cada acetato; ninguno lo llama a él.
  """

  import MapoWeb.Cifras, only: [cifra: 2]
  import MapoWeb.MapaLive.Mesa, only: [activas: 1]
  import MapoWeb.MapaLive.Servicios, only: [servicio_puesto: 1]

  import MapoWeb.MapaLive.Url,
    only: [minutos_texto: 1, params_url: 1, ruta_mapa: 1, vacio_para_nil: 1]

  import MapoWeb.MapaLive.Vivienda, only: [fuente_vivienda: 1]

  alias Mapo.MapoCore
  alias MapoWeb.Accesibilidad
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.GuardarMapa
  alias MapoWeb.LecturaCenso
  alias MapoWeb.MapaLive.Calle
  alias MapoWeb.MapaLive.Mesa
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.MapaLive.TablaRiesgos
  alias MapoWeb.Metas

  @capas Mesa.capas()

  def citas(a, "coropleta", enlace) do
    [
      Cita.armar("censo",
        que: "#{que_coropleta(a.coropleta_lectura)} por AGEB, #{lugar(a)}",
        datos: "2020",
        version: carga("censo", a),
        enlace: enlace
      )
    ]
  end

  def citas(a, "grados", enlace) do
    {fuente, que} = MapoWeb.MapaLive.Grados.cita(a.grados_fuente)

    [
      Cita.armar(fuente,
        que: "#{que} por AGEB urbana, #{lugar(a)}",
        datos: "2020",
        version: carga(a.grados_fuente, a),
        enlace: enlace
      )
    ]
  end

  def citas(a, "calle", enlace),
    do: citas_calle(a.calle_indicador, a, enlace) ++ citas_3d(a, enlace)

  def citas(a, "vivienda", enlace) do
    meta = a.vivienda_meta
    ind = meta["indicador"]
    {fuente, tabla, datos} = fuente_vivienda(meta)

    version =
      case meta["version"] do
        nil ->
          carga(tabla, a)

        v ->
          Enum.join(
            Enum.reject(["tabla #{v} del estudio de precio", carga(tabla, a)], &is_nil/1),
            "; "
          )
      end

    principal =
      Cita.armar(fuente,
        que: "#{ind["etiqueta"]} (#{ind["unidad"]}) por #{meta["nivel"]}, #{lugar(a)}",
        datos: datos,
        version: version,
        enlace: enlace
      )

    # La ficha de un municipio junta cuatro fuentes: cada una con su cita.
    ficha =
      for {f, t, d} <- [
            {"shf", "shf", nil},
            {"sniiv", "sniiv", nil},
            {"eic2025", "eic2025", "2025"},
            {"envi", "envi", "2020, por estado"}
          ],
          a.vivienda_ficha,
          f != fuente do
        Cita.armar(f,
          que: "ficha de vivienda de #{a.vivienda_ficha["nombre"]}",
          datos: d,
          version: carga(t, a),
          enlace: enlace
        )
      end

    [principal | ficha]
  end

  def citas(a, "voronoi", enlace) do
    giro = vacio_para_nil(a.voronoi_form[:clase_actividad].value)

    [
      Cita.armar("denue",
        que: "área por negocio (Voronoi)#{if giro, do: " de \"#{giro}\""}, #{lugar(a)}",
        version: edicion_denue(fecha_carga("denue", a)),
        enlace: enlace
      )
    ]
  end

  def citas(a, "zonas", enlace) do
    giro = Rubros.nombre(a.rubros_catalogo, a.candidatas.que)
    que = "zonas candidatas (AGEB) para \"#{giro}\", #{lugar(a)}"

    [
      Cita.armar("denue",
        que: que,
        version: edicion_denue(fecha_carga("denue", a)),
        enlace: enlace
      ),
      Cita.armar("censo", que: que, datos: "2020", version: carga("censo", a), enlace: enlace),
      Cita.armar("osm", que: "#{que}: minutos en auto", enlace: enlace)
    ]
  end

  def citas(a, "transporte", enlace) do
    que = "rutas de transporte público que pasan por #{lugar(a)}"

    for f <- (a.transporte_meta || %{})["feeds"] || [] do
      if f["feed"] == "osm" do
        Cita.armar("osm",
          que: que,
          datos: f["nota"],
          version: "cargado el #{f["cargado"]}",
          enlace: enlace
        )
      else
        Cita.gtfs(f,
          que: "#{que}, con su frecuencia de 7 a 9 de un día hábil",
          datos: f["fecha_ref"] && "frecuencias del #{f["fecha_ref"]}",
          version: "cargado el #{f["cargado"]}",
          enlace: enlace
        )
      end
    end
  end

  def citas(a, "riesgos", enlace) do
    for c <- a.riesgos_meta || [] do
      Cita.armar(Cotejo.fuente_peligro(c["clave"]),
        que: "#{c["titulo"]}, #{lugar(a)}, por #{c["nivel"]}",
        datos: c["fecha_dato"] not in [nil, ""] && c["fecha_dato"],
        enlace: enlace
      )
    end
  end

  def citas(a, "servicios", enlace) do
    Accesibilidad.citas_servicio(
      a.servicios_meta,
      a.servicios_meta["servicio"],
      a.servicios_meta["umbral"],
      enlace
    )
  end

  # La meta cita la fuente original de cada criterio prendido y el censo, que
  # pone la gente de todos; cada fuente una vez.
  def citas(a, "meta", enlace) do
    p = Metas.plantilla(a.meta.plantilla)
    prendidos = Enum.reject(a.meta_resultado["criterios"], &(&1["id"] in a.meta_fuera))

    gente =
      Cita.armar("censo",
        que: "personas por AGEB urbano y localidad, meta «#{p.titulo}», #{lugar(a)}",
        datos: "2020",
        version: carga("censo", a),
        enlace: enlace
      )

    por_criterio =
      for c <- prendidos,
          cita <- citas_criterio(c, "meta «#{p.titulo}»: #{c["texto"]}", enlace) do
        cita
      end

    Enum.uniq_by([gente | Enum.reject(por_criterio, &is_nil/1)], & &1.corta)
  end

  def citas(a, "coloreado", enlace) do
    [
      Cita.armar("marco",
        que: "municipios de #{lugar(a)} coloreados sin dos vecinos del mismo tono",
        version: carga("municipios", a),
        enlace: enlace
      )
    ]
  end

  def citas(a, "isocrona", enlace) do
    que =
      Enum.map_join(a.isocronas, "; ", fn iso ->
        "#{minutos_texto(iso.minutos)} min desde #{cifra(iso.lat, 5)}, #{cifra(iso.lon, 5)}"
      end)

    metodos = a.isocronas |> Enum.map(& &1.metodo) |> Enum.uniq() |> Enum.join(", ")

    alcance =
      Cita.armar("osm",
        que: "alcance en auto: #{que}",
        version: "método #{metodos}",
        enlace: enlace
      )

    gente =
      if a.isocrona_poblacion do
        [
          Cita.armar("censo",
            que: "población dentro de cada alcance en auto, por AGEB y localidad",
            datos: "2020",
            version: carga("censo", a),
            enlace: enlace
          )
        ]
      else
        []
      end

    [alcance | gente]
  end

  defp citas_criterio(%{"cita" => %{"fuente" => "censo"}}, _que, _enlace), do: []

  defp citas_criterio(%{"cita" => %{"fuente" => "riesgos", "peligros" => ps}}, que, enlace),
    do: for(pe <- ps, do: Cita.armar(Cotejo.fuente_peligro(pe), que: que, enlace: enlace))

  defp citas_criterio(%{"cita" => %{"fuente" => "calle", "indicador" => i}}, que, enlace),
    do: for(ref <- Calle.citas(i), do: Cita.armar(ref, que: que, enlace: enlace))

  defp citas_criterio(%{"cita" => %{"fuente" => "gtfs", "feeds" => feeds} = c}, que, enlace) do
    version = c["calculado"] && "calculado el #{c["calculado"]}"

    for(f <- feeds, do: Cita.gtfs(f, que: que, version: version, enlace: enlace)) ++
      red_criterio(c, que, enlace)
  end

  defp citas_criterio(%{"cita" => %{"fuente" => f} = c}, que, enlace) do
    version = c["calculado"] && "calculado el #{c["calculado"]}"

    destinos =
      if f == "osm", do: [], else: [Cita.armar(f, que: que, version: version, enlace: enlace)]

    destinos ++ red_criterio(c, que, enlace)
  end

  # Lo que se mide por calle cita a OSM, que es la red.
  defp red_criterio(%{"red" => red} = c, que, enlace) when is_binary(red) do
    version = c["calculado"] && "calculado el #{c["calculado"]}"
    [Cita.armar("osm", que: "#{que}; #{red}", version: version, enlace: enlace)]
  end

  defp red_criterio(_c, _que, _enlace), do: []

  # La fecha de carga es la versión de las tablas que no traen una propia.
  defp fecha_carga(tabla, a), do: MapoCore.carga(tabla, vacio_para_nil(a.form[:cve_ent].value))

  defp carga(tabla, a) do
    case fecha_carga(tabla, a) do
      nil -> nil
      fecha -> "tabla cargada en Mapo el #{fecha}"
    end
  end

  # DENUE cambia cada semestre con el mismo nombre: la fecha dice cuál edición.
  defp edicion_denue(nil), do: nil
  defp edicion_denue(fecha), do: "edición vigente en INEGI al cargarla en Mapo el #{fecha}"

  @doc "El enlace permanente de la vista, sin lo que solo lee quien tiene el mapa guardado."
  def enlace(a), do: a |> ruta_vista() |> Cita.enlace()

  def ruta_vista(a), do: a |> params_url() |> ruta_mapa() |> GuardarMapa.ruta_publica()

  @doc """
  Lo que el mapa completo (assets/js/lamina.js) no puede leer del plano ni de las
  cintas: el lugar, cada fuente puesta con su versión, el enlace permanente y el
  equipo de la sesión de marcas (docs/producto/mapa-completo.md).
  """
  def lamina(a, citables) do
    enlace = enlace(a)

    por_capa =
      for id <- activas(a), id in citables, into: %{} do
        {id, a |> citas(id, enlace) |> Enum.reject(&is_nil/1) |> Enum.map(& &1.corta)}
      end
      |> TablaRiesgos.con_fuentes(a.riesgos_tabla)

    publicas = a |> activas() |> Enum.flat_map(&Map.get(por_capa, &1, []))

    propias =
      for ab <- a.abiertas, do: "Datos del equipo: #{ab.capa.nombre} (#{ab.capa.archivo})."

    %{
      lugar: lugar(a),
      fecha: Cita.fecha_larga(Cita.hoy()),
      enlace: enlace,
      equipo: a.sesion && a.sesion.team.name,
      sesion: a.sesion && a.sesion.nombre,
      fuentes: Enum.uniq(publicas ++ propias),
      # La descarga de datos lleva las de cada acetato con su tabla.
      fuentes_por_capa: por_capa
    }
  end

  def fuentes(assigns) do
    assigns
    |> activas()
    |> Enum.map(&fuente_puesta(assigns, &1))
    # La meta junta varias fuentes en una: cada una cuenta una vez.
    |> Enum.flat_map(&String.split(&1, ", "))
    |> Enum.uniq()
    |> case do
      [] -> "ninguna todavía"
      lista -> Enum.join(lista, ", ")
    end
  end

  # Vivienda junta cuatro fuentes; el rótulo dice la del indicador puesto.
  defp fuente_puesta(%{vivienda_meta: %{"indicador" => %{"fuente" => f}}}, "vivienda"),
    do: f |> String.split(" · ") |> hd()

  # Los que están puestos, cada uno con quien lo publica.
  defp fuente_puesta(%{riesgos_meta: [_ | _] = capas}, "riesgos"),
    do: capas |> Enum.map(&publica/1) |> Enum.uniq() |> Enum.join(", ")

  defp fuente_puesta(%{servicios_meta: %{} = meta}, "servicios"),
    do: meta |> servicio_puesto() |> Map.get("fuente") |> String.split(" ") |> hd()

  defp fuente_puesta(%{grados_fuente: f}, "grados") when is_binary(f),
    do: f |> MapoWeb.MapaLive.Grados.cita() |> elem(0) |> Cita.autor()

  defp fuente_puesta(_assigns, "zonas"), do: "INEGI, OSM"

  defp fuente_puesta(%{calle_indicador: nil, calle_3d: true} = a, "calle"),
    do: "Overture Maps, Google Research" <> if(a[:calle_noche], do: ", INEGI", else: "")

  defp fuente_puesta(%{calle_indicador: i}, "calle") when is_binary(i) do
    i
    |> MapoWeb.MapaLive.Calle.citas()
    |> Enum.map_join(", ", fn
      %{autor: autor} -> autor
      fuente -> Cita.autor(fuente)
    end)
  end

  defp fuente_puesta(%{meta_resultado: %{"criterios" => criterios}}, "meta") do
    criterios
    |> Enum.flat_map(&fuentes_meta/1)
    |> Enum.uniq()
    |> Enum.join(", ")
  end

  defp fuente_puesta(_assigns, id), do: @capas[id].fuente |> String.split(" · ") |> hd()

  @publica_meta %{
    "censo" => "INEGI",
    "denue" => "INEGI",
    "clues" => "DGIS",
    "osm" => "OSM",
    "gtfs" => "GTFS"
  }

  # Quién publica lo de cada criterio: la gente siempre es del censo.
  defp fuentes_meta(%{"cita" => %{"fuente" => "riesgos", "peligros" => ps}}),
    do: ["INEGI" | Enum.map(ps, &publica_peligro/1)]

  defp fuentes_meta(%{"cita" => %{"fuente" => "calle", "indicador" => i}}),
    do: Enum.uniq(["INEGI" | Enum.map(Calle.citas(i), & &1.autor)])

  defp fuentes_meta(%{"cita" => %{"fuente" => f}}),
    do: Enum.uniq(["INEGI", @publica_meta[f] || f])

  defp publica_peligro(clave), do: Cita.autor(Cotejo.fuente_peligro(clave)) || clave

  defp publica(%{"fuente" => fuente}), do: fuente |> String.split([",", " ("]) |> hd()

  def lugar(%{zona: %{"tipo" => "municipios", "municipios" => [m]}}),
    do: Enum.join(Enum.reject([m["nombre"], m["estado"]], &is_nil/1), ", ")

  def lugar(%{zona: %{"nombre" => nombre}}), do: nombre
  def lugar(_assigns), do: "México"

  # Qué se cita del censo: cada lectura con su unidad (y su fórmula, si es combinada).
  defp que_coropleta(l) do
    [{l["indicador"], l["como"], l["b"]}, {l["indicador2"], l["como2"], nil}]
    |> Enum.reject(&is_nil(elem(&1, 0)))
    |> Enum.map_join(" y ", fn {a, como, b} ->
      d = LecturaCenso.describir(a, como, b)

      if d.formula == d.nombre,
        do: "#{d.nombre} (#{d.unidad})",
        else: "#{d.formula} (#{d.unidad})"
    end)
  end

  defp citas_calle(nil, _a, _enlace), do: []

  defp citas_calle(i, a, enlace) do
    {nombre, _, tipo} = MapoWeb.MapaLive.Calle.indicador(i)

    for fuente <- MapoWeb.MapaLive.Calle.citas(i) do
      Cita.armar(fuente,
        que: "#{nombre} por #{if tipo == :ageb, do: "AGEB", else: "manzana"}, #{lugar(a)}",
        version: carga(MapoWeb.MapaLive.Calle.tabla(i), a),
        enlace: enlace
      )
    end
  end

  # Los edificios en 3D: las huellas de Overture y la altura de Google; con el clima, ERA5; de
  # noche, el alumbrado del censo con las líneas del Marco.
  defp citas_3d(%{calle_3d: true} = a, enlace) do
    for(
      {r, que} <- [{"overture", "Huellas de edificios"}, {"edificios", "Altura de edificios"}],
      do:
        Cita.armar(MapoWeb.PerfilDocumentos.Calle.ref(r),
          que: "#{que} en 3D, 23 metrópolis",
          enlace: enlace
        )
    ) ++
      if(a.calle_3d and a.calle_clima != nil,
        do: [
          Cita.armar(MapoWeb.PerfilDocumentos.Bitacora.ref("era5_hora"),
            que: "Temperatura y viento por mes y hora, en 3D",
            enlace: enlace
          )
        ],
        else: []
      ) ++
      if(a[:calle_noche],
        do:
          for(
            r <- ~w(entorno marco),
            do:
              Cita.armar(MapoWeb.PerfilDocumentos.Calle.ref(r),
                que: "Alumbrado de la calle por frente, de noche en 3D",
                enlace: enlace
              )
          ),
        else: []
      )
  end

  defp citas_3d(_a, _enlace), do: []
end
