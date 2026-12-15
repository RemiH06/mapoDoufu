defmodule MapoWeb.Metas.Vivir do
  @moduledoc "Metas guiadas (docs/producto/metas.md). Buscar dónde vivir: qué hay cerca, nunca cuál zona es mejor."

  @cercas [250, 500, 1000, 2000, 5000]

  @plantillas [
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
      clave: "rentar",
      titulo: "Revisar antes de rentar o comprar",
      pregunta: "Dónde no hay un peligro cerca y lo básico queda a pie.",
      punto: nil,
      giro: nil,
      nota:
        "Sirve para descartar, no para decir cuál zona es mejor. No revisa inundaciones, fallas ni el estado de la casa, y los delitos solo se publican por municipio. El calor del suelo solo está en algunas metrópolis (el acetato \"Calle a pie\" dice cuáles): fuera de ellas, apaga ese criterio.",
      criterios: [
        %{
          id: "peligro",
          tipo: "riesgo",
          peligros: ~w(agua_superficial descargas retc fuego),
          op: "<",
          valor: 500,
          etiqueta: "Metros a un peligro, más de",
          opciones: @cercas
        },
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
          id: "frecuente",
          tipo: "servicio",
          servicio: "parada_frecuente",
          modo: "pie",
          op: "<=",
          valor: 10,
          etiqueta: "Minutos a pie a una parada con paso frecuente, o menos"
        },
        %{
          id: "calor",
          tipo: "calle",
          indicador: "temperatura",
          op: "<=",
          valor: nil,
          etiqueta: "°C en el suelo, de día, o menos"
        }
      ],
      apoyo: [{:riesgos, "peligro"}, {:servicio, "super"}]
    }
  ]

  def todas, do: @plantillas
end
