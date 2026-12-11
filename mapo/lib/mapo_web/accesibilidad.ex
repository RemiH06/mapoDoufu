defmodule MapoWeb.Accesibilidad do
  @moduledoc """
  Lo común del acetato de Servicios y su tabla (docs/producto/accesibilidad.md): cómo se
  llega (a pie, en auto o en transporte público) y cómo citar cada servicio.
  """

  alias MapoWeb.Cita

  # De dónde salen los destinos de cada servicio.
  @fuente_destinos %{
    "centro_salud" => "clues",
    "umf_imss" => "clues",
    "hospital_publico" => "clues",
    "transporte_masivo" => "osm"
  }

  @frase_modo %{"pie" => "a pie", "auto" => "en auto", "tp" => "en transporte público"}

  @doc "Cómo se llega, en una frase: `a pie`, `en auto`, `en transporte público`."
  def frase_modo(modo), do: Map.get(@frase_modo, modo, "a pie")

  @doc "Los modos del acetato de Servicios, para un select."
  def modos, do: [{"A pie", "pie"}, {"En auto", "auto"}, {"En transporte público", "tp"}]

  @doc "El modo de un parámetro; uno raro cae a pie."
  def modo(valor), do: if(Map.has_key?(@frase_modo, valor), do: valor, else: "pie")

  @doc "Las referencias de un servicio: sus destinos, la gente y la red."
  def citas_servicio(resultado, clave, umbral, enlace) do
    s = Enum.find(resultado["servicios"], &(&1["clave"] == clave))
    modo = frase_modo(resultado["modo"])
    lugar = resultado["zona"]["nombre"]
    version = "calculado el #{s["fecha"]}"

    que = "#{s["titulo"]}: #{s["grupo_etiqueta"]} a más de #{umbral} minutos #{modo}, #{lugar}"

    # Las paradas salen de los GTFS; en transporte público, los GTFS son la red y los
    # destinos siguen siendo los de su fuente.
    paradas? = clave in ~w(parada_transporte parada_frecuente)
    feeds = s["feeds"] || []

    destinos =
      if paradas? and feeds != [] do
        for f <- feeds,
            do:
              Cita.gtfs(f,
                que: que,
                datos: "frecuencias del #{f["fecha_ref"]}",
                version: version,
                enlace: enlace
              )
      else
        [
          Cita.armar(@fuente_destinos[clave] || "denue",
            que: que,
            version: version,
            enlace: enlace
          )
        ]
      end

    rutas =
      if paradas?,
        do: [],
        else:
          for(
            f <- feeds,
            do:
              Cita.gtfs(f,
                que: "rutas y horarios para los minutos en transporte público, #{lugar}",
                datos: "viajes del #{f["fecha_ref"]}",
                version: version,
                enlace: enlace
              )
          )

    destinos ++
      rutas ++
      [
        Cita.armar("censo",
          que: "#{s["grupo_etiqueta"]} por AGEB urbano y localidad, #{lugar}",
          datos: "2020",
          enlace: enlace
        ),
        Cita.armar("osm",
          que: "minutos #{modo} por calle; #{s["red"]}",
          version: version,
          enlace: enlace
        )
      ]
  end
end
