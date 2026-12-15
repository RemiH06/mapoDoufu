defmodule MapoWeb.MapaLive.Meta do
  @moduledoc """
  El acetato "Meta" de /mapa (docs/producto/metas.md): la plantilla y sus
  valores, cada criterio por separado sobre los lugares de la zona, y los
  acetatos que la explican puestos con los mismos valores. La cinta es
  `MapoWeb.MapaLive.CintaMeta`; los eventos le llegan de
  `MapoWeb.MapaLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.MapaLive.Isocronas, only: [calcular_isocrona: 4, pintar_isocronas: 1]
  import MapoWeb.MapaLive.Mesa
  import MapoWeb.MapaLive.Riesgos, only: [poner_riesgos: 2]
  import MapoWeb.MapaLive.Servicios, only: [poner_servicios: 2]
  import MapoWeb.MapaLive.Transporte, only: [poner_transporte: 1]
  import MapoWeb.MapaLive.Url
  import MapoWeb.MapaLive.Voronoi, only: [poner_voronoi: 2]

  alias Mapo.Limite
  alias Mapo.MapoCore
  alias MapoWeb.MapaLive.Isocronas
  alias MapoWeb.MapaLive.TablaMeta
  alias MapoWeb.Metas

  @max_isocronas Isocronas.max_isocronas()

  # Metas guiadas. Cambiar de plantilla trae sus valores de omisión; los
  # demás cambios del formulario solo se guardan hasta "Calcular".
  def evento("meta_cambiar", %{"meta" => params}, socket) do
    clave = params["plantilla"]
    a = socket.assigns

    socket =
      cond do
        not Metas.elegible?(clave) ->
          assign(socket, meta_plantilla: nil, meta_valores: %{})

        clave != a.meta_plantilla ->
          p = Metas.plantilla(clave)
          assign(socket, meta_plantilla: clave, meta_valores: Metas.valores_iniciales(p))

        true ->
          assign(socket,
            meta_valores: Map.merge(a.meta_valores, params["valores"] || %{}),
            meta_giro: params["giro"] || a.meta_giro
          )
      end

    {:noreply, socket}
  end

  def evento("meta_calcular", %{"meta" => params}, socket) do
    {:noreply, socket} = evento("meta_cambiar", %{"meta" => params}, socket)
    a = socket.assigns

    case a.meta_plantilla &&
           Metas.normalizar(
             Metas.plantilla(a.meta_plantilla),
             a.meta_valores,
             a.meta_giro,
             a.meta_punto
           ) do
      {:ok, estado} ->
        {:noreply,
         socket
         |> assign(meta_fuera: [])
         |> TablaMeta.para(estado)
         |> poner_meta(estado, true)
         |> sincronizar_url()}

      {:error, motivo} ->
        {:noreply, put_flash(socket, :error, motivo)}

      nil ->
        {:noreply, put_flash(socket, :error, "Elige una meta.")}
    end
  end

  # El punto de la meta se elige con el mismo clic que el de un alcance.
  def evento("meta_punto", _params, socket) do
    poniendo = not socket.assigns.meta_poniendo?

    {:noreply,
     socket
     |> assign(meta_poniendo?: poniendo, isocrona_poniendo?: false)
     |> push_event("modo_isocrona", %{activo: poniendo})}
  end

  def evento("meta_criterio", %{"id" => id}, socket) do
    a = socket.assigns

    if a.meta_resultado && Enum.any?(a.meta_resultado["criterios"], &(&1["id"] == id)) do
      fuera = if id in a.meta_fuera, do: a.meta_fuera -- [id], else: a.meta_fuera ++ [id]

      {:noreply,
       socket
       |> assign(meta_fuera: fuera)
       |> TablaMeta.depurar()
       |> pintar_meta_estado()
       |> sincronizar_url()}
    else
      {:noreply, socket}
    end
  end

  def evento("meta_resaltar", %{"id" => id}, socket) do
    a = socket.assigns

    if a.meta_resultado && Enum.any?(a.meta_resultado["criterios"], &(&1["id"] == id)) do
      resalte = if a.meta_resalte == id, do: nil, else: id
      {:noreply, socket |> assign(meta_resalte: resalte) |> pintar_meta_estado()}
    else
      {:noreply, socket}
    end
  end

  def evento("quitar_meta", _params, socket) do
    {:noreply,
     socket
     |> assign(
       meta: nil,
       meta_resultado: nil,
       meta_lugares: [],
       meta_fuera: [],
       meta_resalte: nil
     )
     |> TablaMeta.inicial()
     |> push_event("capa_meta", %{activa: false})
     |> actualizar_mesa()
     |> sincronizar_url()}
  end

  # Evalúa la meta en mapo_core y la pinta. Con `apoyo?` también pone los
  # acetatos de la plantilla; al reconstruir de la URL no, porque ya vienen en ella.
  def poner_meta(socket, estado, apoyo?) do
    zona = socket.assigns.zona

    cond do
      is_nil(zona) ->
        put_flash(socket, :error, "Elige una zona primero.")

      # Una meta con alcance rutea en vivo: hasta unas 2,500 consultas a OSRM.
      not Limite.pesada?(Limite.quien(socket.assigns), :meta) ->
        put_flash(socket, :error, Limite.aviso_pesadas(Limite.quien(socket.assigns)))

      true ->
        case MapoCore.metas_evaluar(zona["clave"], Metas.criterios(estado)) do
          {:ok, %{"criterios" => criterios, "plano" => plano} = r} ->
            ids = Enum.map(criterios, & &1["id"])
            p = Metas.plantilla(estado.plantilla)
            fuera = Enum.filter(socket.assigns.meta_fuera, &(&1 in ids))

            socket
            |> assign(
              meta: estado,
              meta_plantilla: estado.plantilla,
              meta_valores: Map.merge(Metas.valores_iniciales(p), valores_texto(estado.valores)),
              meta_giro: estado.giro || "",
              meta_punto: estado.punto,
              meta_resultado: Map.delete(r, "plano"),
              meta_lugares: Enum.map(plano["features"], & &1["properties"]),
              meta_fuera: fuera,
              meta_resalte: nil
            )
            |> TablaMeta.recibir()
            |> mandar_meta(plano)
            |> contar_meta()
            |> then(&if(apoyo?, do: apoyo_meta(&1, p, estado), else: &1))
            |> actualizar_mesa()

          error ->
            error_de_zona(socket, "Meta", error)
        end
    end
  end

  defp mandar_meta(socket, plano) do
    a = socket.assigns

    push_event(
      socket,
      "capa_meta",
      Map.merge(TablaMeta.estado(a), %{
        activa: true,
        geojson: plano,
        criterios:
          for c <- a.meta_resultado["criterios"] do
            %{id: c["id"], texto: c["texto"], unidad: TablaMeta.unidad(c)}
          end,
        punto: punto_meta(a.meta.punto)
      })
    )
  end

  defp valores_texto(valores),
    do: Map.new(valores, fn {k, v} -> {k, if(is_nil(v), do: "", else: to_string(v))} end)

  defp punto_meta(nil), do: nil
  defp punto_meta({lat, lon}), do: %{lat: lat, lon: lon}

  defp contar_meta(socket) do
    a = socket.assigns
    activos = TablaMeta.activos(a.meta_resultado, a.meta_fuera)
    lugares = Enum.map(a.meta_lugares, &{&1["p"], &1["k"]})
    assign(socket, meta_conteo: Metas.interseccion(lugares, activos))
  end

  # Prender, apagar o resaltar un criterio no pide nada: el plano ya tiene el sí
  # y el no de cada lugar.
  defp pintar_meta_estado(socket) do
    socket = contar_meta(socket)
    push_event(socket, "meta_estado", TablaMeta.estado(socket.assigns))
  end

  # Los acetatos que explican la meta, con los mismos valores de sus criterios.
  defp apoyo_meta(socket, p, estado) do
    criterio = fn id -> Enum.find(p.criterios, &(&1.id == id)) end

    Enum.reduce(p.apoyo, socket, fn
      :transporte, s ->
        if s.assigns.transporte_activa?, do: s, else: poner_transporte(s)

      :voronoi, s ->
        poner_voronoi(s, estado.giro)

      {:voronoi, giro}, s ->
        poner_voronoi(s, giro)

      {:alcance, id}, s ->
        with {lat, lon} <- estado.punto,
             minutos when is_number(minutos) <- estado.valores[id],
             true <- length(s.assigns.isocronas) < @max_isocronas do
          s |> calcular_isocrona(lat, lon, minutos / 1) |> pintar_isocronas()
        else
          _ -> s
        end

      {:servicio, id}, s ->
        c = criterio.(id)

        poner_servicios(s, %{
          "servicio" => c.servicio,
          "modo" => c.modo,
          "umbral" => to_string(round(estado.valores[id]))
        })

      {:riesgos, id}, s ->
        c = criterio.(id)
        poner_riesgos(s, %{"peligros" => c.peligros, "cerca_m" => to_string(estado.valores[id])})
    end)
  end

  def meta_de_url(socket, params) do
    case Metas.de_url(params) do
      {:ok, estado, fuera} ->
        socket
        |> assign(meta_fuera: fuera)
        |> TablaMeta.de_url(params)
        |> poner_meta(estado, false)

      :error ->
        socket
    end
  end
end
