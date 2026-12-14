defmodule MapoWeb.Metas.Plantillas do
  @moduledoc """
  Las metas guiadas que se pueden elegir (docs/producto/metas.md): qué pregunta
  contesta cada una, sus criterios con su valor de omisión, la nota con lo que no
  dice y los acetatos de apoyo. Qué se hace con ellas está en `MapoWeb.Metas`.
  """

  @cercas [250, 500, 1000, 2000, 5000]

  @plantillas [
    %{
      clave: "restaurante",
      titulo: "Contratar para un restaurante",
      pregunta: "Dónde vive gente que podría trabajar ahí y cómo llegaría.",
      punto: {:requerido, "el restaurante"},
      giro: nil,
      nota:
        "El camión se mide como los minutos a pie de casa a una parada con paso frecuente, no como el viaje completo: Mapo todavía no calcula viajes en transporte público.",
      criterios: [
        %{
          id: "cerca",
          tipo: "alcance",
          modo: "auto",
          op: "<=",
          valor: 30,
          etiqueta: "Minutos en auto hasta el restaurante, o menos",
          requiere_punto: true
        },
        %{
          id: "parada",
          tipo: "servicio",
          servicio: "parada_frecuente",
          modo: "pie",
          op: "<=",
          valor: 10,
          etiqueta: "Minutos a pie de casa a una parada con paso frecuente, o menos"
        },
        %{
          id: "jovenes",
          tipo: "censo",
          proporcion: "p_18a24",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 18 a 24 años, o más"
        },
        %{
          id: "desocupados",
          tipo: "censo",
          proporcion: "pdesocup",
          op: ">=",
          valor: nil,
          etiqueta: "% de la población activa desocupada, o más"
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
      apoyo: [:transporte, {:alcance, "cerca"}]
    },
    %{
      clave: "sucursal",
      titulo: "Abrir una sucursal",
      pregunta: "Dónde hay gente y poca competencia del mismo giro.",
      punto: {:opcional, "tu sucursal actual"},
      giro: "Giro",
      nota:
        "La competencia es la que registra DENUE: los negocios informales y los que abrieron después de su corte no salen.",
      criterios: [
        %{
          id: "gente",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
        },
        %{
          id: "competencia",
          tipo: "competencia",
          radio_m: 1000,
          op: "<=",
          valor: 5,
          etiqueta: "Negocios del mismo giro a 1 km, o menos"
        },
        %{
          id: "ocupada",
          tipo: "censo",
          proporcion: "pocupada",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 12 años o más que trabaja, o más"
        },
        %{
          id: "lejos",
          tipo: "alcance",
          modo: "auto",
          op: ">",
          valor: 15,
          etiqueta: "Minutos en auto desde tu sucursal actual, más de",
          requiere_punto: true
        }
      ],
      apoyo: [:voronoi, {:alcance, "lejos"}]
    },
    %{
      clave: "brechas",
      titulo: "Brechas de servicios",
      pregunta: "Dónde vive gente lejos de lo básico.",
      punto: nil,
      giro: nil,
      nota:
        "Las escuelas salen de DENUE, que casi no registra las del campo: la primaria solo se calcula en los AGEB urbanos.",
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
      clave: "sin_auto",
      titulo: "Vivir sin auto",
      pregunta: "Dónde queda a pie lo de todos los días.",
      punto: nil,
      giro: nil,
      nota:
        "Son minutos caminando por la calle, sin contar cómo está la banqueta ni si hay sombra. La parada frecuente solo se sabe en los municipios con GTFS.",
      criterios: [
        %{
          id: "super",
          tipo: "servicio",
          servicio: "supermercado",
          modo: "pie",
          op: "<=",
          valor: 15,
          etiqueta: "Minutos a pie a un supermercado, o menos"
        },
        %{
          id: "primaria",
          tipo: "servicio",
          servicio: "primaria_publica",
          modo: "pie",
          op: "<=",
          valor: 15,
          etiqueta: "Minutos a pie a una primaria pública, o menos"
        },
        %{
          id: "salud",
          tipo: "servicio",
          servicio: "centro_salud",
          modo: "pie",
          op: "<=",
          valor: 20,
          etiqueta: "Minutos a pie a un centro de salud, o menos"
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
      apoyo: [:transporte, {:servicio, "super"}]
    },
    %{
      clave: "arboles",
      titulo: "Dónde plantar árboles",
      pregunta: "Dónde hace más calor, hay menos sombra de árbol y vive más gente.",
      punto: nil,
      giro: nil,
      nota:
        "Solo en las 23 metrópolis con copa y calor por manzana. No dice si en la banqueta cabe un árbol, si hay agua para regarlo ni qué especie conviene.",
      criterios: [
        %{
          id: "copa",
          tipo: "calle",
          indicador: "dosel",
          op: "<=",
          valor: nil,
          etiqueta: "% de la calle bajo copa de árbol, o menos"
        },
        %{
          id: "calor",
          tipo: "calle",
          indicador: "temperatura",
          op: ">=",
          valor: nil,
          etiqueta: "°C en el suelo, de día, o más"
        },
        %{
          id: "densos",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
        },
        %{
          id: "mayores",
          tipo: "censo",
          proporcion: "p_60ymas",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 60 años o más, o más"
        }
      ],
      apoyo: []
    },
    %{
      clave: "guarderia",
      titulo: "Abrir una guardería",
      pregunta: "Dónde hay niñez chica, gente que trabaja y pocas guarderías.",
      punto: nil,
      giro: nil,
      nota:
        "Las guarderías son las de DENUE, públicas y privadas: no dice cuántos lugares tienen ni si están llenas. El censo cuenta a la niñez donde vive, y mucha gente la deja cerca de su trabajo.",
      criterios: [
        %{
          id: "ninez",
          tipo: "censo",
          proporcion: "p_0a5",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 0 a 5 años, o más"
        },
        %{
          id: "ocupada",
          tipo: "censo",
          proporcion: "pocupada",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 12 años o más que trabaja, o más"
        },
        %{
          id: "densos",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
        },
        %{
          id: "competencia",
          tipo: "competencia",
          giro: "guardería",
          radio_m: 1000,
          op: "<=",
          valor: 2,
          etiqueta: "Guarderías a 1 km, o menos"
        }
      ],
      apoyo: [{:voronoi, "guardería"}]
    },
    %{
      clave: "noche",
      titulo: "Calle de noche",
      pregunta: "Dónde falta luz o banqueta cerca de donde pasa el camión.",
      punto: nil,
      giro: nil,
      nota:
        "El alumbrado es el que vio el Censo 2020: no dice si la luminaria prende ni cuánto alumbra. No mide seguridad: los delitos solo se publican por municipio.",
      criterios: [
        %{
          id: "luz",
          tipo: "calle",
          indicador: "alumbrado_calle",
          op: "<=",
          valor: nil,
          etiqueta: "% de la calle con alumbrado, o menos"
        },
        %{
          id: "banqueta",
          tipo: "calle",
          indicador: "banqueta_metros",
          op: "<=",
          valor: nil,
          etiqueta: "% del frente con banqueta, o menos"
        },
        %{
          id: "parada",
          tipo: "servicio",
          servicio: "parada_frecuente",
          modo: "pie",
          op: "<=",
          valor: 10,
          etiqueta: "Minutos a pie a una parada con paso frecuente, o menos"
        },
        %{
          id: "densos",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
        }
      ],
      apoyo: [:transporte]
    }
  ]

  def todas, do: @plantillas
end
