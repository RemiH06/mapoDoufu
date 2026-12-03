defmodule MapoWeb.Eventos do
  @moduledoc """
  Lo que ha pasado cerca de una zona, el grupo de `/riesgos` que va después de los
  peligros (sesión 32; `mapo_core/riesgos_eventos.py`): sismos, movimientos en
  masa, grietas y hundimientos, volcanes, ciclones y declaratorias. Cada uno por
  separado, sin índice.

  Sismos, volcanes y ciclones se buscan "alrededor" (25 a 200 km) y no entran a la
  matriz: a esa distancia todos los municipios de una metrópoli darían lo mismo.
  Movimientos en masa y grietas cuentan la gente cerca con las clases de siempre;
  las declaratorias son un conteo, sin clase. Ver docs/producto/vista-riesgos.md.
  """

  import MapoWeb.Cifras

  @claves ~w(sismos masa subsidencia volcanes ciclones declaratorias)
  @alrededor ~w(sismos volcanes ciclones)
  @alrededores [{"25 km", "25"}, {"50 km", "50"}, {"100 km", "100"}, {"200 km", "200"}]

  # Las columnas de la matriz: `{clave, nombre corto, unidad}`, como `Cotejo.peligros/0`.
  @matriz [
    {"masa", "Masa", "registros"},
    {"subsidencia", "Grietas", "registros"},
    {"declaratorias", "Declarat.", "emerg. y desastres"}
  ]

  @titulos %{
    "sismos" => "Sismos",
    "masa" => "Movimientos en masa",
    "subsidencia" => "Grietas y hundimientos",
    "volcanes" => "Volcanes",
    "ciclones" => "Ciclones tropicales",
    "declaratorias" => "Declaratorias de emergencia y desastre"
  }

  # Tintas del plano (assets/css/eventos.css); medidas a 4.5:1 o más en los dos temas.
  @tintas %{
    "sismos" => "--e-sismo",
    "masa" => "--e-masa",
    "subsidencia" => "--e-subsidencia",
    "volcanes" => "--e-volcan",
    "ciclones" => "--e-ciclon-1",
    "declaratorias" => "--e-declaratoria"
  }
  @colores %{
    "ciclones" => [
      ["--e-ciclon-0", "depresión o tormenta", false],
      ["--e-ciclon-1", "huracán 1 y 2", false],
      ["--e-ciclon-3", "huracán 3", false],
      ["--e-ciclon-4", "huracán 4 y 5", false]
    ]
  }

  # Referencias para "Cómo citar" (MapoWeb.Cita.armar/2 con una referencia propia).
  @inegi %{
    clave: "inegi_fenomenos_geologicos",
    autor: "INEGI",
    autor_largo: "Instituto Nacional de Estadística y Geografía",
    anio: "2023",
    titulo: "Inventario Nacional de Fenómenos Geológicos, tercera edición",
    url: nil
  }
  @fuentes %{
    "sismos" => [
      @inegi,
      %{
        clave: "usgs_comcat",
        autor: "USGS",
        autor_largo: "U.S. Geological Survey",
        anio: nil,
        titulo: "Earthquake Catalog (ComCat), servicio FDSN",
        url: "https://earthquake.usgs.gov/fdsnws/event/1/"
      }
    ],
    "masa" => [@inegi],
    "subsidencia" => [@inegi],
    "volcanes" => [@inegi],
    "ciclones" => [
      %{
        clave: "noaa_hurdat2",
        autor: "NOAA, NHC",
        autor_largo: "National Hurricane Center, National Oceanic and Atmospheric Administration",
        anio: "2025",
        titulo: "HURDAT2, bases de huracanes del Atlántico y del Pacífico nororiental",
        url: "https://www.nhc.noaa.gov/data/hurdat/"
      }
    ],
    "declaratorias" => [
      %{
        clave: "sspc_declaratorias",
        autor: "CNPC, SSPC",
        autor_largo:
          "Coordinación Nacional de Protección Civil, Secretaría de Seguridad y Protección Ciudadana",
        anio: "2025",
        titulo: "Declaratorias de emergencia y de desastre",
        url: "https://www.datos.gob.mx/dataset/gestion_riesgos"
      }
    ]
  }

  def claves, do: @claves
  def alrededor, do: @alrededor
  def alrededor?(clave), do: clave in @alrededor
  def alrededores, do: @alrededores
  def alrededores_validos, do: Enum.map(@alrededores, &elem(&1, 1))
  def matriz, do: @matriz
  def titulo(clave), do: @titulos[clave]
  def titulos, do: @titulos
  def tintas, do: @tintas
  def colores, do: @colores

  @doc "El alrededor como va en una URL: el de omisión (50 km) no se escribe."
  def en_url(v) when v in [50, "50", nil, false], do: nil
  def en_url(v), do: v

  @doc "Las referencias de un evento, o `nil` si no es uno."
  def fuentes(clave), do: @fuentes[clave]

  @doc "La celda de las declaratorias: cuántas, sin clase (es un conteo, no una parte de la gente)."
  def celda(%{"cuenta" => 0}),
    do: %{
      clase: nil,
      cifra: "0",
      detalle: nil,
      corto: nil,
      color: nil,
      titulo: "Ninguna declaratoria",
      estado: "conteo"
    }

  def celda(m) do
    %{
      clase: nil,
      cifra: cifra(m["cuenta"]),
      detalle: m["detalle"],
      corto: "#{m["emergencias"]} y #{m["desastres"]}",
      color: nil,
      titulo: "#{cifra(m["cuenta"])} declaratorias de 2018 a 2025: #{m["detalle"]}",
      estado: "conteo"
    }
  end
end
