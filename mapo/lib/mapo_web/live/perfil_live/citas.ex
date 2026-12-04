defmodule MapoWeb.PerfilLive.Citas do
  @moduledoc """
  Qué fuentes cita cada documento de `/perfil` (docs/producto/citar.md). Solo las
  que el documento de verdad muestra para esta zona: un anexo que no salió no se
  cita. El periodo de los datos sale del perfil que mandó mapo_core, no de una
  fecha fija.
  """

  alias MapoWeb.Cita
  alias MapoWeb.Cifras

  # La liga es la del archivo que se bajó (scripts/crudos-ambientales.tsv).
  @imu %{
    clave: "conapo_imu",
    autor: "CONAPO",
    autor_largo: "Consejo Nacional de Población",
    titulo: "Índice de marginación urbana 2020",
    url: "https://conapo.segob.gob.mx/work/models/CONAPO/Datos_Abiertos/Marginacion/IMU_2020.zip"
  }

  @trimestres %{
    "trim1" => "primer trimestre",
    "trim2" => "segundo trimestre",
    "trim3" => "tercer trimestre",
    "trim4" => "cuarto trimestre"
  }

  @doc "Las citas de un documento (`\"demografia\"`, `\"vivienda\"`...) del perfil."
  def de(perfil, documento, enlace) do
    titulo =
      Enum.find_value(MapoWeb.PerfilDocumentos.documentos(), fn {clave, t, _, _} ->
        clave == documento && t
      end)

    que = "#{titulo}, perfil de #{perfil["zona"]["nombre"]}"

    for {fuente, datos} <- fuentes(perfil, documento),
        cita = Cita.armar(fuente, que: que, datos: datos, enlace: enlace),
        do: cita
  end

  defp fuentes(p, "demografia") do
    [{"censo", "2020"}] ++ si(p["rezago_social"], {"rezago", "2020"}) ++ si(p["marginacion"], {@imu, "2020"})
  end

  defp fuentes(p, "vivienda") do
    v = p["vivienda"] || %{}

    [{"censo", "2020"}] ++
      si(v["precio"], {"iieg", nil}) ++
      si(v["tenencia"] not in [nil, []], {"eic2025", "2025"})
  end

  defp fuentes(p, "servicios"),
    do:
      [{"clues", nil}, {"denue", nil}, {"osm", nil}, {"censo", "2020"}] ++
        si(p["movilidad"] not in [nil, []], {"eic2025", "2025"})

  defp fuentes(p, "comercio") do
    e = p["economia"]
    [{"denue", nil}] ++ si(e, {"censos_economicos", e && texto(e["anio_datos"] || 2023)})
  end

  defp fuentes(_p, "consumo"), do: [{"enigh", "2024"}]

  defp fuentes(p, "seguridad") do
    s = p["seguridad"]
    [{"sesnsp", s && texto(s["anio"])}]
  end

  defp fuentes(p, "laboral") do
    e = p["empleo_formal"]
    l = p["laboral"]

    si(e, {"imss", e && Cifras.mes(e["periodo"])}) ++
      si(l, {"enoe", l && "#{@trimestres[l["trimestre"]] || l["trimestre"]} de #{l["anio"]}"})
  end

  defp fuentes(p, "hacienda") do
    h = p["hacienda"]
    pl = p["planeacion"]

    si(h, {"efipem", h && texto(h["anio"])}) ++
      si(pl || p["gobierno"], {"cngmd", "2024"})
  end

  defp fuentes(p, "ambiente"), do: MapoWeb.PerfilDocumentos.Bitacora.fuentes(p["ambiente"])

  defp fuentes(_p, _documento), do: []

  defp texto(nil), do: nil
  defp texto(x), do: to_string(x)

  defp si(nil, _), do: []
  defp si(false, _), do: []
  defp si(_, x), do: [x]
end
