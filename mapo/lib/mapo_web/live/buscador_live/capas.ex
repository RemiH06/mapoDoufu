defmodule MapoWeb.BuscadorLive.Capas do
  @moduledoc """
  Las capas de la respuesta de /buscador con la forma que dibuja el hook
  `MapaTecnico` (assets/js/mapa_tecnico.js), la misma que manda /mapa.
  """

  alias MapoWeb.Escala

  @doc "Lo que va en `capa_<id>`. `origen` (con `lat` y `lon`) solo lo usa la isócrona."
  def datos(id, capa, escala \\ nil, origen \\ nil)

  def datos(_id, nil, _escala, _origen), do: %{activa: false}

  def datos("coropleta", capa, escala, _origen) do
    %{
      activa: true,
      geojson: capa["geojson"],
      etiqueta: capa["etiqueta"],
      escala: Escala.para_plano(escala)
    }
  end

  def datos("voronoi", capa, _escala, _origen), do: %{activa: true, geojson: capa["celdas"]}

  # El plano dibuja una lista de alcances (los apilados de /mapa); aquí va uno.
  def datos("isocrona", capa, _escala, origen) do
    %{
      activa: true,
      isocronas: [
        %{
          poligono: capa["poligono"],
          metodo: capa["metodo"],
          origen: origen["lat"] && %{lat: origen["lat"], lon: origen["lon"]},
          tinta: "movilidad"
        }
      ],
      interseccion: nil
    }
  end

  def datos("puntos", puntos, _escala, _origen), do: %{activa: true, puntos: puntos}
  def datos(id, _capa, _escala, _origen) when id in ~w(zonas focos), do: %{activa: false}

  @doc """
  Las capas con la coropleta como se pinta. La de `listado` y `comparar` ya viene de
  mapo_core por km² si es un conteo, o tal cual si es una tasa.
  """
  def por_km2(nil, _intencion), do: nil
  def por_km2(capas, intencion) when intencion in ~w(listado comparar), do: capas
  def por_km2(capas, _intencion), do: Map.update(capas, "coropleta", nil, &densidad/1)

  @doc """
  La población por AGEB es un conteo: como coropleta, una AGEB grande se ve más
  poblada por ser grande. Se pinta como personas por km²
  (docs/producto/escalas.md); sin área, sin dato.
  """
  def densidad(nil), do: nil

  def densidad(capa) do
    features =
      Enum.map(capa["geojson"]["features"], fn f ->
        update_in(f["properties"], fn p ->
          area = p["area_km2"]
          v = p["valor_choropleth"]
          d = if is_number(v) and is_number(area) and area > 0, do: Float.round(v / area, 1)
          Map.put(p, "valor_choropleth", d)
        end)
      end)

    capa
    |> put_in(["geojson", "features"], features)
    |> Map.put("etiqueta", "#{capa["etiqueta"]} por km²")
  end
end
