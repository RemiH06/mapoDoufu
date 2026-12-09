defmodule MapoWeb.PlantillaController do
  @moduledoc """
  Las vistas que pasaron a ser plantillas de /mapa (docs/producto/vista-riesgos.md y
  docs/producto/accesibilidad.md):
  sus enlaces, citados o guardados, llegan a /mapa con los parámetros traducidos.
  El enlace nuevo guarda los parámetros, no el nombre de la plantilla.
  """

  use MapoWeb, :controller

  alias MapoWeb.Cotejo
  alias MapoWeb.MapaLive.TablaRiesgos
  alias MapoWeb.MapaLive.TablaServicios
  alias MapoWeb.RiesgosLive.Campos

  # Los de puntos: los que /riesgos mandaba a /mapa sin un peligro elegido.
  @peligros ~w(agua_superficial agua_subterranea descargas retc fuego)

  @doc """
  /accesibilidad: el acetato Servicios con su tabla abierta. La zona (también la
  de los enlaces de antes de la 29b, con `ent` y `mun`), el modo, los minutos, el
  servicio (si no, el acetato pone el primero), la vista (`stabla`) y las fijas.
  """
  def accesibilidad(conn, params) do
    modo = if params["modo"] in ~w(pie auto), do: params["modo"], else: "pie"
    servicios = for {c, _, _} <- Cotejo.servicios(modo), do: c

    query =
      [
        zona:
          case Campos.clave_de_url(Map.delete(params, "modo")) do
            {:zona, clave} -> clave
            _ -> nil
          end,
        servicio: if(params["servicio"] in servicios, do: params["servicio"]),
        modo: modo,
        umbral: umbral(params["umbral"]),
        stabla: if(params["vista"] in TablaServicios.vistas(), do: params["vista"], else: "1"),
        fijas: if(is_binary(params["fijas"]), do: params["fijas"]),
        ver: "servicios"
      ]
      |> Enum.reject(fn {_k, v} -> is_nil(v) end)

    redirect(conn, to: ~p"/mapa" <> "?" <> MapoWeb.ZonaSelector.query(query))
  end

  defp umbral(valor) do
    case Integer.parse(valor || "") do
      {u, ""} when u in 1..120 -> "#{u}"
      _ -> nil
    end
  end

  @doc """
  /riesgos: el acetato Riesgos con su tabla abierta. La zona (también la de los
  enlaces de antes de la 29b), la cercanía, el alrededor, la vista (`tabla`), el
  peligro elegido (que queda solo en el plano) y las zonas fijas.
  """
  def riesgos(conn, params) do
    peligro = if is_binary(params["peligro"]), do: params["peligro"]

    query =
      [
        zona: zona(params),
        riesgos: if(Cotejo.dibujable?(peligro), do: peligro, else: Enum.join(@peligros, ",")),
        cerca: if(params["cerca"] in Campos.cercas_validas(), do: params["cerca"]),
        alrededor: MapoWeb.Eventos.en_url(params["alrededor"]),
        tabla: if(params["vista"] in TablaRiesgos.vistas(), do: params["vista"], else: "1"),
        peligro: peligro,
        fijas: if(is_binary(params["fijas"]), do: params["fijas"]),
        ver: "riesgos"
      ]
      |> Enum.reject(fn {_k, v} -> is_nil(v) end)

    redirect(conn, to: ~p"/mapa" <> "?" <> MapoWeb.ZonaSelector.query(query))
  end

  # El círculo de un enlace viejo (`modo=circulo`, radio en km) va como su clave.
  defp zona(params) do
    case Campos.clave_de_url(params) do
      {:zona, clave} ->
        clave

      {:circulo, lon, lat, km} ->
        case Float.parse(km) do
          {km, ""} when km >= 0.1 and km <= 25 -> "cir:#{lon},#{lat},#{round(km * 1000)}"
          _ -> nil
        end

      nil ->
        nil
    end
  end
end
