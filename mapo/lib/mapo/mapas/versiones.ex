defmodule Mapo.Mapas.Versiones do
  @moduledoc """
  Cuándo se cargaron las fuentes de un mapa guardado, para avisar al abrirlo si
  alguna se recargó desde entonces. Solo las tablas con fecha de carga
  (`/fuentes/carga` de mapo_core): las de riesgos, servicios y transporte no
  la tienen todavía, y de esas no se dice nada.
  """

  alias Mapo.MapoCore

  @nombres %{
    "censo" => "Censo 2020",
    "denue" => "DENUE",
    "municipios" => "Marco Geoestadístico",
    "eic2025" => "Encuesta Intercensal 2025",
    "sniiv" => "SNIIV",
    "shf" => "SHF",
    "precio" => "Precio de oferta",
    "rezago" => "Rezago social",
    "marginacion" => "Marginación",
    "caminabilidad" => "Calle a pie",
    "entorno" => "Entorno urbano"
  }

  @doc "`%{tabla => \"AAAA-MM-DD\"}` de las fuentes de `params`; una que no responde no va."
  def de(vista, params) do
    ent = estado(params["zona"])
    for t <- tablas(vista, params), fecha = MapoCore.carga(t, ent), into: %{}, do: {t, fecha}
  end

  @doc "Las fuentes con otra fecha de carga: `[{nombre, antes, ahora}]`."
  def cambios(antes, ahora) do
    for {tabla, fecha} <- Enum.sort(ahora),
        previa = antes[tabla],
        previa != fecha,
        do: {@nombres[tabla] || tabla, previa, fecha}
  end

  @doc false
  def tablas("buscador", %{"que" => "donde_contratar"}), do: ["censo"]
  def tablas("buscador", %{"que" => "donde_poner"}), do: ["censo", "denue"]

  def tablas("buscador", %{"que" => q, "dato" => d})
      when q == "listado" and d not in ~w(giro negocios_mil a_pie_supermercado) do
    case d do
      "marginacion" -> ["marginacion"]
      "rezago" -> ["rezago"]
      _ -> []
    end
  end

  def tablas("buscador", %{"que" => "comparar"}), do: ["censo", "denue"]
  def tablas("buscador", _params), do: ["denue"]

  # Los precios y las calles de un plan no tienen fecha de carga en Mapo.
  def tablas("logistica" <> _, _params), do: []

  def tablas(_mapa, p) do
    [
      (p["censo"] || p["candidatas"]) && "censo",
      (p["negocios"] || p["candidatas"]) && "denue",
      p["municipios"] && "municipios",
      p["viv"] && vivienda(p["viv"]),
      p["grado"] in ~w(rezago marginacion) && p["grado"],
      p["calle"] && "entorno"
    ]
    |> Enum.filter(& &1)
  end

  defp vivienda("eic_" <> _), do: "eic2025"
  defp vivienda("sniiv_" <> _), do: "sniiv"
  defp vivienda("shf_" <> _), do: "shf"
  defp vivienda(_), do: "precio"

  # El primer estado de la zona, si su clave lo dice; un dibujo o una metrópoli no.
  defp estado(<<tipo::binary-size(3), ":", ent::binary-size(2), _::binary>>)
       when tipo in ~w(ent mun),
       do: if(ent =~ ~r/\A\d\d\z/, do: ent)

  defp estado(_), do: nil
end
