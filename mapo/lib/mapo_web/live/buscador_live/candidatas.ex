defmodule MapoWeb.BuscadorLive.Candidatas do
  @moduledoc """
  Las zonas candidatas (docs/producto/buscador.md): pedirlas a mapo_core, mover
  sus criterios, ver la isócrona de una, y la tabla ligada al plano
  (`MapoWeb.TablaLigada`). Se engancha a la vista con `montar/2`; el dibujo está
  en `BuscadorLive.TablaZonas` y `assets/js/zonas_plano.js`.

  Las usan `/buscador` y el acetato "Zonas candidatas" de `/mapa`
  (`MapaLive.Zonas`). Lo que cambia entre las dos va en `@zonas_vista`:

  - `consulta`: de los assigns, `{cve_ent, plantilla}` o nil si no hay nada que pedir;
  - `escribir`: deja el enlace al día con lo que cambió;
  - `completar`: lo que la vista agrega a la respuesta antes de dibujarla;
  - `prefijo`: el de sus parámetros en el enlace.

  Los criterios que movió la persona y lo oculto van en el enlace:

  | Parámetro | Qué es |
  |---|---|
  | `indicador` | El del censo, del catálogo |
  | `minimo` | Su mínimo; sin él, la mediana |
  | `lejos`, `cerca` | El sentido y sus minutos en auto; `lejos=` vacío es la mediana |
  | `orden=minutos` | Ordenar por los minutos |
  | `ocultas` | Claves de AGEB separadas por coma, hasta 30; `mapa`, las del mapa abierto |
  """

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView

  alias Mapo.{Limite, MapoCore}
  alias MapoWeb.BuscadorLive.{Capas, Url}
  alias MapoWeb.TablaLigada

  # Sin mínimo ni minutos, mapo_core arranca en la mediana de cada uno. Por
  # omisión, lejos de la competencia; el patrón del rubro dice si se agrupa.
  @criterios %{
    "indicador" => "pobtot",
    "minimo" => nil,
    "minutos" => nil,
    "orden" => "indicador",
    "sentido" => "lejos"
  }

  # 13 caracteres por clave: con más, hay navegadores y correos que cortan el enlace.
  @max_en_enlace 30
  @max_listadas 20

  def max_en_enlace, do: @max_en_enlace
  def max_listadas, do: @max_listadas

  def montar(socket, vista \\ %{}) do
    del_buscador = %{
      consulta: &consulta_del_buscador/1,
      escribir: &escribir_ruta/1,
      completar: fn zonas, _clave -> {:ok, zonas} end,
      prefijo: ""
    }

    socket
    |> limpiar()
    |> assign(ajustes_enlace: %{}, zonas_vista: Map.merge(del_buscador, vista))
    |> attach_hook(:candidatas, :handle_event, &evento/3)
    |> attach_hook(:candidatas_async, :handle_async, &async/3)
  end

  defp consulta_del_buscador(%{resultado: %{"intencion" => "donde_poner"}} = a),
    do: {a.cve_ent, a.resuelta}

  defp consulta_del_buscador(_assigns), do: nil

  defp consulta(socket), do: socket.assigns.zonas_vista.consulta.(socket.assigns)
  defp escribir(socket), do: socket.assigns.zonas_vista.escribir.(socket)

  def limpiar(socket) do
    assign(socket,
      zonas: nil,
      zonas_error: nil,
      criterios: @criterios,
      # Lo que se pidió, no lo que regresó: la mediana se recalcula al abrir el enlace.
      criterios_pedidos: @criterios,
      zona_vista: nil,
      tabla: TablaLigada.nueva()
    )
  end

  @doc "Con la respuesta recién resuelta: lo que traía el enlace (o nada) y a calcular."
  def empezar(socket) do
    ajustes = socket.assigns.ajustes_enlace
    socket |> assign(ajustes_enlace: %{}) |> poner_ajustes(ajustes) |> escribir_ruta() |> pedir()
  end

  @doc "Arranca de cero con los criterios y lo oculto de `leer/3`."
  def poner_ajustes(socket, ajustes) do
    criterios = Map.merge(@criterios, ajustes[:criterios] || %{})

    socket
    |> limpiar()
    |> assign(
      criterios: criterios,
      criterios_pedidos: criterios,
      tabla: TablaLigada.nueva(ajustes[:ocultas] || [])
    )
  end

  @doc "Volver a resolver lo mismo no pierde los criterios ni lo oculto."
  def conservar(%{assigns: %{resultado: r, resuelta: p, plantilla: p} = a} = socket)
      when is_map(r),
      do:
        assign(socket,
          ajustes_enlace: %{criterios: a.criterios_pedidos, ocultas: a.tabla.ocultas}
        )

  def conservar(socket), do: socket

  # --- El enlace ---

  def a_url(%{resultado: %{"intencion" => "donde_poner"}} = a),
    do: criterios_url(a) ++ if(a.mapa_abierto, do: [mapa: a.mapa_abierto.id], else: [])

  def a_url(%{mapa_abierto: %{id: id}}), do: [mapa: id]
  def a_url(_), do: []

  @doc "Los criterios y lo oculto como parámetros, sin el prefijo de la vista."
  def criterios_url(a) do
    c = a.criterios_pedidos
    ocultas = ocultas_en_enlace(a)

    minutos =
      case c do
        %{"sentido" => "cerca", "minutos" => m} -> [cerca: m || ""]
        %{"minutos" => m} -> [lejos: m]
      end

    [
      indicador: if(c["indicador"] != @criterios["indicador"], do: c["indicador"]),
      minimo: c["minimo"]
    ]
    |> Kernel.++(minutos)
    |> Kernel.++(
      orden: if(c["orden"] == "minutos", do: "minutos"),
      ocultas: ocultas
    )
    |> Enum.reject(fn {_, v} -> is_nil(v) end)
  end

  # Las que no caben van como `mapa` si el mapa abierto trae justo esas.
  defp ocultas_en_enlace(%{tabla: %{ocultas: ocultas}} = a) do
    cond do
      Enum.empty?(ocultas) ->
        nil

      en_enlace?(ocultas) ->
        juntas(ocultas)

      a.mapa_abierto &&
          a.mapa_abierto.params[a.zonas_vista.prefijo <> "ocultas"] == juntas(ocultas) ->
        "mapa"

      true ->
        nil
    end
  end

  @doc "Todo lo oculto, quepa o no en el enlace: así va en un mapa guardado."
  def juntas(ocultas), do: ocultas |> Enum.sort() |> Enum.join(",")

  @doc "Todo lo que guarda un mapa: lo del enlace, con la zona siempre y lo oculto completo."
  def para_guardar(%{resultado: nil}), do: []

  def para_guardar(a) do
    ajustes = a |> a_url() |> Keyword.drop([:mapa, :ocultas])
    ocultas = if Enum.empty?(a.tabla.ocultas), do: [], else: [ocultas: juntas(a.tabla.ocultas)]

    a.texto
    |> Url.params(a.zona, a.resuelta, ajustes ++ ocultas)
    |> Keyword.put_new(:zona, a.zona && a.zona["clave"])
    |> Enum.reject(fn {_, v} -> is_nil(v) end)
  end

  def en_enlace?(ocultas), do: Enum.count(ocultas) <= @max_en_enlace

  @doc "Los criterios y lo oculto que trae un enlace, validados; lo raro se ignora."
  def leer(params, catalogo, mapa \\ nil)

  def leer(params, catalogo, mapa) when is_map(catalogo) do
    indicadores = Enum.map(catalogo["indicadores_zonas"] || [], & &1["indicador"])
    sentido = if is_binary(params["cerca"]), do: "cerca", else: "lejos"

    criterios =
      %{
        "sentido" => sentido,
        "minutos" => numero(params[sentido]),
        "minimo" => numero(params["minimo"])
      }
      |> poner("indicador", params["indicador"], indicadores)
      |> poner("orden", params["orden"], ["minutos"])

    ocultas =
      if params["ocultas"] == "mapa",
        do: claves(mapa && mapa.params["ocultas"]),
        else: Enum.take(claves(params["ocultas"]), @max_en_enlace)

    %{criterios: criterios, ocultas: ocultas}
  end

  def leer(_params, _catalogo, _mapa), do: %{}

  defp poner(mapa, clave, valor, validos),
    do: if(valor in validos, do: Map.put(mapa, clave, valor), else: mapa)

  defp claves(texto) when is_binary(texto) do
    texto
    |> String.split(",", trim: true)
    |> Enum.filter(&(&1 =~ ~r/\A\d{12}[0-9A-Z]\z/))
    |> Enum.uniq()
  end

  defp claves(_), do: []

  # La ruta que se escribe aquí no se vuelve a interpretar (`Url.misma?/2`).
  def escribir_ruta(%{assigns: %{resultado: nil}} = socket), do: socket

  def escribir_ruta(%{assigns: a} = socket) do
    ruta = Url.ruta(a.texto, a.zona, a.resuelta, a_url(a))

    if ruta == a.ruta_escrita,
      do: socket,
      else:
        socket
        |> assign(ruta_escrita: ruta, citando: false)
        |> push_patch(to: ruta, replace: true)
  end

  # --- Eventos ---

  defp evento("criterios", %{"criterios" => params}, socket) do
    actual = socket.assigns.criterios
    indicador = params["indicador"] || actual["indicador"]

    criterios = %{
      "indicador" => indicador,
      # El mínimo de otro indicador no significa nada: regresa a su mediana.
      "minimo" => if(indicador == actual["indicador"], do: numero(params["minimo"])),
      "minutos" => numero(params["minutos"]),
      "orden" => params["orden"] || actual["orden"],
      "sentido" => if(params["sentido"] == "cerca", do: "cerca", else: "lejos")
    }

    {:halt,
     socket
     |> assign(criterios: criterios, criterios_pedidos: criterios)
     |> quitar_vista()
     |> escribir()
     |> pedir()}
  end

  defp evento("ver_zona", %{"cvegeo" => cvegeo}, socket) do
    zonas = socket.assigns.zonas

    case {fila(socket, cvegeo), consulta(socket)} do
      {nil, _} ->
        {:halt, socket}

      {_, nil} ->
        {:halt, socket}

      {fila, {cve_ent, plantilla}} ->
        minutos = max(ceil(zonas["criterios"]["minutos"] || 5), 1)

        cerca =
          Map.merge(plantilla, %{
            "intencion" => "cuantos_cerca",
            "minutos" => minutos,
            "lat" => fila["lat"],
            "lon" => fila["lon"]
          })

        {:halt,
         start_async(socket, :ver_zona, fn ->
           {fila, minutos, MapoCore.buscador_resolver(cve_ent, cerca)}
         end)}
    end
  end

  # Del plano o de la tabla: el plano lleva el renglón a la vista, y la tabla
  # lleva la zona a la vista en el plano.
  defp evento("tabla_elegir", %{"clave" => clave} = params, socket) do
    if fila(socket, clave) do
      antes = socket.assigns.tabla
      listada? = Enum.any?(partir(socket.assigns).listadas, &(&1["cvegeo"] == clave))
      tabla = TablaLigada.alternar(antes, clave, listada?)
      nueva? = clave in tabla.elegidas
      socket = assign(socket, tabla: tabla)

      cond do
        nueva? and params["plano"] == true ->
          {:halt, socket |> estado() |> push_event("a_la_vista", %{id: "zona-#{clave}"})}

        nueva? ->
          {:halt, estado(socket, clave)}

        true ->
          {:halt, estado(socket)}
      end
    else
      {:halt, socket}
    end
  end

  defp evento("tabla_todas", _params, socket) do
    claves = Enum.map(partir(socket.assigns).listadas, & &1["cvegeo"])
    {:halt, socket |> cambiar(&TablaLigada.alternar_todas(&1, claves)) |> estado()}
  end

  defp evento("tabla_soltar", _params, socket),
    do: {:halt, socket |> cambiar(&TablaLigada.soltar/1) |> estado()}

  defp evento("tabla_ocultar", _params, socket) do
    vista = socket.assigns.zona_vista
    socket = cambiar(socket, &TablaLigada.ocultar/1)

    socket =
      if vista && vista["cvegeo"] in socket.assigns.tabla.ocultas,
        do: quitar_vista(socket),
        else: socket

    {:halt, socket |> estado() |> escribir()}
  end

  defp evento("tabla_mostrar", params, socket) do
    cual = params["clave"] || :todas
    {:halt, socket |> cambiar(&TablaLigada.mostrar(&1, cual)) |> estado() |> escribir()}
  end

  defp evento("tabla_desplegar", _params, socket),
    do: {:halt, socket |> cambiar(&TablaLigada.desplegar/1) |> estado()}

  defp evento(_evento, _params, socket), do: {:cont, socket}

  defp cambiar(socket, f), do: assign(socket, tabla: f.(socket.assigns.tabla))

  defp fila(%{assigns: %{zonas: %{"filas" => filas}}}, clave),
    do: Enum.find(filas, &(&1["cvegeo"] == clave))

  defp fila(_socket, _clave), do: nil

  @doc "Las filas de la tabla, ya sin lo oculto (`TablaLigada.partir/4`)."
  def partir(%{zonas: zonas, tabla: tabla}),
    do: TablaLigada.partir(tabla, zonas["filas"], @max_listadas)

  # --- El plano ---

  defp estado(socket, enfocar \\ nil),
    do: push_event(socket, "zonas_estado", Map.put(de_tabla(socket), :enfocar, enfocar))

  defp de_tabla(%{assigns: %{tabla: t}}) do
    %{
      elegidas: Enum.sort(t.elegidas),
      ocultas: Enum.sort(t.ocultas),
      tenues: t.abierta?
    }
  end

  # --- Respuestas ---

  # Una respuesta que llega después de cambiar de pregunta ya no aplica.
  defp async(que, respuesta, socket) when que in [:zonas, :ver_zona],
    do: {:halt, if(consulta(socket), do: recibir(que, respuesta, socket), else: socket)}

  defp async(_que, _respuesta, socket), do: {:cont, socket}

  defp recibir(:zonas, {:ok, {:ok, zonas}}, socket) do
    {geojson, zonas} = Map.pop(zonas, "geojson")
    claves = Enum.map(zonas["filas"], & &1["cvegeo"])

    socket =
      socket
      |> assign(
        zonas: zonas,
        zonas_error: nil,
        criterios: Map.merge(socket.assigns.criterios, zonas["criterios"])
      )
      |> cambiar(&TablaLigada.depurar(&1, claves))

    capa = Map.merge(de_tabla(socket), %{activa: true, cvegeos: claves})

    # Sin geojson, el plano las busca en la coropleta que ya tiene (/buscador).
    capa =
      if geojson,
        do: Map.merge(capa, %{geojson: geojson, etiqueta: zonas["etiqueta"]}),
        else: capa

    push_event(socket, "capa_zonas", capa)
  end

  # Un 422 de mapo_core o el tope de consultas (Limite.pesada): su mensaje, tal cual.
  defp recibir(
         :zonas,
         {:ok, {:error, {:status, 422, %{"detail" => %{"mensaje" => m}}}}},
         socket
       ),
       do: assign(socket, zonas_error: m)

  defp recibir(:zonas, _fallo, socket),
    do: assign(socket, zonas_error: "No se pudieron calcular las zonas candidatas.")

  defp recibir(:ver_zona, {:ok, {fila, minutos, {:ok, resultado}}}, socket) do
    capas = resultado["capas"]

    socket
    |> assign(
      zona_vista: %{
        "cvegeo" => fila["cvegeo"],
        "ageb" => fila["ageb"],
        "minutos" => minutos,
        "total" => resultado["cifras"]["total_negocios"],
        "metodo" => resultado["cifras"]["metodo"]
      }
    )
    |> push_event("capa_puntos", Capas.datos("puntos", capas["puntos"]))
    |> push_event("capa_isocrona", Capas.datos("isocrona", capas["isocrona"], nil, fila))
  end

  defp recibir(:ver_zona, _fallo, socket),
    do: put_flash(socket, :error, "No se pudo calcular la isócrona de esa zona.")

  def pedir(socket) do
    case consulta(socket) do
      nil ->
        socket

      {cve_ent, plantilla} ->
        %{criterios_pedidos: criterios, current_scope: s, zona: zona} = socket.assigns
        completar = socket.assigns.zonas_vista.completar
        zonas = fn -> MapoCore.buscador_zonas(cve_ent, plantilla, criterios) end

        start_async(socket, :zonas, fn ->
          with {:ok, zonas} <- Limite.pesada(s, :buscador_zonas, zonas, 300),
               do: completar.(zonas, zona["clave"])
        end)
    end
  end

  # La zona vista puede dejar de ser candidata: su isócrona no se queda sola.
  defp quitar_vista(%{assigns: %{zona_vista: nil}} = socket), do: socket

  defp quitar_vista(socket) do
    socket
    |> assign(zona_vista: nil)
    |> push_event("capa_isocrona", %{activa: false})
    |> push_event("capa_puntos", %{activa: false})
  end

  # Vacío o inválido es nil: mapo_core regresa a la mediana.
  defp numero(texto) when is_binary(texto) do
    case Float.parse(texto) do
      {n, ""} when n >= 0 -> if trunc(n) == n, do: trunc(n), else: n
      _ -> nil
    end
  end

  defp numero(_), do: nil
end
