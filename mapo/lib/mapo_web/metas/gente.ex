defmodule MapoWeb.Metas.Gente do
  @moduledoc "Metas guiadas (docs/producto/metas.md). Para ayuntamientos y organizaciones: quién vive lejos de algo que necesita."

  @cercas [250, 500, 1000, 2000, 5000]

  @plantillas [
    %{
      clave: "brechas",
      titulo: "Brechas de servicios",
      pregunta: "Dónde vive gente lejos de lo básico.",
      punto: nil,
      giro: nil,
      nota:
        "Son minutos caminando por la calle, sin contar horarios, cupo ni si atienden a cualquiera. Las primarias son las públicas del catálogo de la SEP.",
      criterios: [
        %{
          id: "salud",
          tipo: "servicio",
          servicio: "centro_salud",
          modo: "pie",
          op: ">",
          valor: 30,
          etiqueta: "Minutos a pie a un centro de salud, más de"
        },
        %{
          id: "primaria",
          tipo: "servicio",
          servicio: "primaria_publica",
          modo: "pie",
          op: ">",
          valor: 20,
          etiqueta: "Minutos a pie a una primaria pública, más de"
        },
        %{
          id: "super",
          tipo: "servicio",
          servicio: "supermercado",
          modo: "pie",
          op: ">",
          valor: 30,
          etiqueta: "Minutos a pie a un supermercado, más de"
        },
        %{
          id: "sin_afiliacion",
          tipo: "censo",
          proporcion: "psinder",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente sin afiliación a servicios de salud, o más"
        }
      ],
      apoyo: [{:servicio, "salud"}]
    },
    %{
      clave: "transporte",
      titulo: "Transporte frecuente contra densidad",
      pregunta: "Dónde vive mucha gente sin un camión que pase seguido cerca.",
      punto: nil,
      giro: nil,
      nota:
        "Solo en los municipios con GTFS. Una parada con paso frecuente es donde alguna ruta pasa cada 15 minutos o menos de 7 a 9 de un día hábil.",
      criterios: [
        %{
          id: "densos",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
        },
        %{
          id: "frecuente",
          tipo: "servicio",
          servicio: "parada_frecuente",
          modo: "pie",
          op: ">",
          valor: 10,
          etiqueta: "Minutos a pie a una parada con paso frecuente, más de"
        },
        %{
          id: "sin_auto",
          tipo: "censo",
          proporcion: "sin_auto",
          op: ">=",
          valor: nil,
          etiqueta: "% de viviendas sin automóvil, o más"
        }
      ],
      apoyo: [:transporte, {:servicio, "frecuente"}]
    },
    %{
      clave: "mayores",
      titulo: "Cuidar a personas mayores",
      pregunta:
        "Dónde viven más personas mayores o con discapacidad y hay menos quien las atienda.",
      punto: nil,
      giro: nil,
      nota:
        "El censo no dice quién vive sin compañía por AGEB ni quién necesita ayuda. Los asilos y centros de día son los de DENUE, sin cupo ni costo; el cuidado en casa no sale en ningún registro.",
      criterios: [
        %{
          id: "mayores",
          tipo: "censo",
          proporcion: "p_60ymas",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 60 años o más, o más"
        },
        %{
          id: "discapacidad",
          tipo: "censo",
          proporcion: "pcon_disc",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente con alguna discapacidad, o más"
        },
        %{
          id: "salud",
          tipo: "servicio",
          servicio: "centro_salud",
          modo: "pie",
          op: ">",
          valor: 15,
          etiqueta: "Minutos a pie a un centro de salud, más de"
        },
        %{
          id: "asilos",
          tipo: "competencia",
          giro: "asilo",
          radio_m: 1000,
          op: "<=",
          valor: 0,
          etiqueta: "Asilos y centros de día a 1 km, o menos"
        }
      ],
      apoyo: [{:servicio, "salud"}]
    },
    %{
      clave: "biblioteca",
      titulo: "Biblioteca o centro comunitario",
      pregunta: "Dónde hay jóvenes, casas sin internet y ninguna biblioteca.",
      punto: nil,
      giro: nil,
      nota:
        "Las bibliotecas son las de DENUE, públicas y privadas. Mapo no tiene un registro de centros comunitarios: revisa si ya hay uno antes de decidir.",
      criterios: [
        %{
          id: "jovenes",
          tipo: "censo",
          proporcion: "p_12a17",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 12 a 17 años, o más"
        },
        %{
          id: "sin_internet",
          tipo: "censo",
          proporcion: "sin_internet",
          op: ">=",
          valor: nil,
          etiqueta: "% de viviendas sin internet, o más"
        },
        %{
          id: "bibliotecas",
          tipo: "competencia",
          giro: "biblioteca",
          radio_m: 1000,
          op: "<=",
          valor: 0,
          etiqueta: "Bibliotecas a 1 km, o menos"
        },
        %{
          id: "frecuente",
          tipo: "servicio",
          servicio: "parada_frecuente",
          modo: "pie",
          op: "<=",
          valor: 10,
          etiqueta: "Minutos a pie a una parada con paso frecuente, o menos"
        }
      ],
      apoyo: [:transporte, {:voronoi, "biblioteca"}]
    },
    %{
      clave: "agua",
      titulo: "Falta de agua",
      pregunta: "Dónde hay casas sin agua entubada o drenaje cerca de agua sucia.",
      punto: nil,
      giro: nil,
      nota:
        "El censo dice si hay tubería, no si sale agua: ni los cortes, ni el tandeo, ni su calidad. INEGI reserva el dato donde son muy pocas viviendas, y ahí queda sin dato. Cerca no quiere decir que esa agua se use.",
      criterios: [
        %{
          id: "sin_agua",
          tipo: "censo",
          proporcion: "sin_agua",
          op: ">=",
          valor: nil,
          etiqueta: "% de viviendas sin agua entubada, o más"
        },
        %{
          id: "sin_drenaje",
          tipo: "censo",
          proporcion: "sin_drenaje",
          op: ">=",
          valor: nil,
          etiqueta: "% de viviendas sin drenaje, o más"
        },
        %{
          id: "sucia",
          tipo: "riesgo",
          peligros: ~w(agua_superficial agua_subterranea descargas),
          op: ">=",
          valor: 1000,
          etiqueta: "Metros a un sitio o pozo en rojo o a una descarga, o menos",
          opciones: @cercas
        }
      ],
      apoyo: [{:riesgos, "sucia"}]
    },
    %{
      clave: "proteccion_civil",
      titulo: "Gente cerca de un peligro",
      pregunta: "Para protección civil: quién vive cerca de un peligro y lejos de un hospital.",
      punto: nil,
      giro: nil,
      nota:
        "El padrón de refugios temporales no está en Mapo. Muchos se instalan en escuelas: la primaria pública más cercana es solo una aproximación.",
      criterios: [
        %{
          id: "peligro",
          tipo: "riesgo",
          peligros: ~w(agua_superficial descargas retc fuego),
          op: ">=",
          valor: 1000,
          etiqueta: "Metros alrededor de cada peligro",
          opciones: @cercas
        },
        %{
          id: "hospital",
          tipo: "servicio",
          servicio: "hospital_publico",
          modo: "auto",
          op: ">",
          valor: 20,
          etiqueta: "Minutos en auto a un hospital público, más de"
        },
        %{
          id: "mayores",
          tipo: "censo",
          proporcion: "p_60ymas",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 60 años o más, o más"
        },
        %{
          id: "discapacidad",
          tipo: "censo",
          proporcion: "pcon_disc",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente con alguna discapacidad, o más"
        },
        %{
          id: "escuela",
          tipo: "servicio",
          servicio: "primaria_publica",
          modo: "pie",
          op: ">",
          valor: 15,
          etiqueta: "Minutos a pie a una primaria pública, más de"
        }
      ],
      apoyo: [{:riesgos, "peligro"}, {:servicio, "hospital"}]
    }
  ]

  def todas, do: @plantillas
end
