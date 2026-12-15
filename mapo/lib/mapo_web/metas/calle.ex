defmodule MapoWeb.Metas.Calle do
  @moduledoc "Metas guiadas (docs/producto/metas.md). Qué calles arreglar primero."

  @plantillas [
    %{
      clave: "arboles",
      titulo: "Dónde plantar árboles",
      pregunta: "Dónde hace más calor, hay menos sombra de árbol y vive más gente.",
      punto: nil,
      giro: nil,
      nota:
        "Solo en las metrópolis con copa y calor por manzana (el acetato \"Calle a pie\" dice cuáles). No dice si en la banqueta cabe un árbol, si hay agua para regarlo ni qué especie conviene.",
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
    },
    %{
      clave: "escuela",
      titulo: "Camino a la escuela",
      pregunta: "Dónde mucha niñez puede ir a pie a la primaria, pero la calle no ayuda.",
      punto: nil,
      giro: nil,
      nota:
        "Mide la calle del AGEB donde vive la niñez, no la ruta de cada quien. Banqueta y alumbrado son los que vio el Censo 2020. No incluye cruces peligrosos ni accidentes de tránsito: Mapo no tiene ese dato.",
      criterios: [
        %{
          id: "ninez",
          tipo: "censo",
          proporcion: "p_6a11",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente de 6 a 11 años, o más"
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
          id: "banqueta",
          tipo: "calle",
          indicador: "banqueta_metros",
          op: "<=",
          valor: nil,
          etiqueta: "% del frente con banqueta, o menos"
        },
        %{
          id: "luz",
          tipo: "calle",
          indicador: "alumbrado_calle",
          op: "<=",
          valor: nil,
          etiqueta: "% de la calle con alumbrado, o menos"
        }
      ],
      apoyo: [{:servicio, "primaria"}]
    }
  ]

  def todas, do: @plantillas
end
