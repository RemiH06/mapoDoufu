defmodule MapoWeb.Metas.Negocios do
  @moduledoc "Metas guiadas (docs/producto/metas.md). Poner o hacer crecer un negocio."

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
      clave: "consultorio",
      titulo: "Abrir un consultorio",
      pregunta: "Dónde vive mucha gente sin servicio médico cerca.",
      punto: nil,
      giro: nil,
      nota:
        "Los consultorios son los de DENUE, públicos y privados: el de una farmacia suele contarse como farmacia y no sale. Sin afiliación no quiere decir que la gente pueda pagar una consulta: Mapo no tiene el ingreso por AGEB.",
      criterios: [
        %{
          id: "sin_afiliacion",
          tipo: "censo",
          proporcion: "psinder",
          op: ">=",
          valor: nil,
          etiqueta: "% de gente sin afiliación a servicios de salud, o más"
        },
        %{
          id: "densos",
          tipo: "densidad",
          op: ">=",
          valor: nil,
          etiqueta: "Personas por km², o más"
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
          id: "competencia",
          tipo: "competencia",
          giro: "consultorio médico",
          radio_m: 1000,
          op: "<=",
          valor: 5,
          etiqueta: "Consultorios médicos a 1 km, o menos"
        }
      ],
      apoyo: [{:voronoi, "consultorio médico"}, {:servicio, "salud"}]
    }
  ]

  def todas, do: @plantillas
end
