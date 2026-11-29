defmodule MapoWeb.DescargaController do
  @moduledoc """
  Descarga de datos de /mapa (docs/producto/descargas.md): el navegador manda
  lo que está puesto en el plano, una tabla por acetato, y `mapo_core` lo
  escribe en el formato pedido. Va por HTTP y no por el WebSocket porque pesa
  megas. Gratis por zona: lo que llega ya respeta los topes de cada vista.
  """
  use MapoWeb, :controller

  alias Mapo.MapoCore

  @formatos ~w(csv tsv xlsx geojson gpkg shp parquet sql)
  # Un estado con miles de AGEB en GeoJSON cabe holgado; más es otra cosa.
  @max_bytes 50_000_000

  def create(conn, %{"formato" => formato} = params) when formato in @formatos do
    with {:ok, cuerpo, conn} <- leer(conn, ""),
         {:ok, datos, ext} <- MapoCore.exportar(cuerpo, formato) do
      send_download(conn, {:binary, datos},
        filename: "#{nombre(params["nombre"])}-#{formato}.#{ext}",
        content_type: tipo(ext)
      )
    else
      {:demasiado, conn} ->
        send_resp(conn, 413, "Pasa de 50 MB: elige una zona más chica.")

      {:error, {:status, 422, %{"detail" => detalle}}} ->
        send_resp(conn, 422, detalle)

      {:error, {:status, 422, cuerpo}} when is_binary(cuerpo) ->
        send_resp(conn, 422, mensaje(cuerpo))

      {:error, _} ->
        send_resp(conn, 502, "mapo_core no respondió. Inténtalo de nuevo.")
    end
  end

  def create(conn, _params), do: send_resp(conn, 422, "Formato desconocido.")

  # El cuerpo crudo, sin creerle a Content-Length.
  defp leer(conn, acumulado) do
    case Plug.Conn.read_body(conn, length: 1_000_000) do
      {estado, pedazo, conn} when byte_size(acumulado) + byte_size(pedazo) > @max_bytes and
                                     estado in [:ok, :more] ->
        {:demasiado, conn}

      {:ok, pedazo, conn} ->
        {:ok, acumulado <> pedazo, conn}

      {:more, pedazo, conn} ->
        leer(conn, acumulado <> pedazo)

      {:error, _} = error ->
        error
    end
  end

  defp mensaje(cuerpo) do
    case Jason.decode(cuerpo) do
      {:ok, %{"detail" => d}} when is_binary(d) -> d
      _ -> "No se pudo armar la descarga."
    end
  end

  defp tipo("zip"), do: "application/zip"
  defp tipo("gpkg"), do: "application/geopackage+sqlite3"
  defp tipo("xlsx"), do: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

  defp nombre(texto) when is_binary(texto) do
    texto
    |> String.normalize(:nfd)
    |> String.replace(~r/[^A-Za-z0-9]+/u, "-")
    |> String.downcase()
    |> String.trim("-")
    |> String.slice(0, 60)
    |> case do
      "" -> "mapo"
      n -> n
    end
  end

  defp nombre(_texto), do: "mapo"
end
