defmodule MapoWeb.LogisticaLive.Url do
  @moduledoc """
  El plan de /logistica como enlace (docs/producto/logistica.md), que es también
  lo que guarda un mapa. Lo que no pasa por un catálogo o un rango se ignora.

  | Parámetro | Qué es |
  |---|---|
  | `paradas` | Cada una `lat,lon` y `d1` si es depósito, o su demanda, su horario en minutos (`540-780`) y quién puede llegar (`moto+van`); separadas por `;` |
  | `flota` | Cada grupo `tipo,cuántos,capacidad,km por litro,depósito` |
  | `jornada`, `servicio`, `cuotas=no` | Las opciones |
  | `modo=zona`, `zona`, `deposito` | La zona de reparto y su depósito |
  | `entregas`, `fuente`, `rubro`, `tipo`, `cap`, `rend`, `max_veh`, `jornada_h`, `servicio`, `sin_cuotas` | Su formulario |
  | `rutas=1` | Estaba calculado: al abrir se vuelve a calcular |
  """

  import MapoWeb.LogisticaLive.Flota
  import MapoWeb.LogisticaLive.Formato, only: [decimal: 2, entero_o: 2]
  import MapoWeb.LogisticaLive.Paradas
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_patch: 2]

  alias MapoWeb.LogisticaLive.Calculo
  alias MapoWeb.LogisticaLive.Zona
  alias MapoWeb.ZonaSelector

  @max_paradas 50
  @max_depositos 5
  @campos_zona ~w(entregas fuente rubro tipo cap rend max_veh jornada_h servicio sin_cuotas)

  def max_paradas, do: @max_paradas
  def max_depositos, do: @max_depositos

  # --- Escribir ---

  def params(%{modo: "zona"} = a) do
    campos = for k <- @campos_zona, v = a.zform.params[k], v not in ["", "false"], do: {k, v}

    [
      modo: "zona",
      zona: a.zona && a.zona["clave"],
      deposito: a.zdep && punto(a.zdep)
    ]
    |> Kernel.++(for {k, v} <- campos, do: {String.to_existing_atom(k), v})
    |> Kernel.++(if a.zres, do: [rutas: "1"], else: [])
    |> listos()
  end

  def params(%{paradas: []}), do: []

  def params(a) do
    a
    |> plan()
    |> Kernel.++(if a.calculo && a.vigente, do: [rutas: "1"], else: [])
    |> listos()
  end

  @doc "Un plan de paradas, sin decir si está calculado."
  def plan(%{paradas: paradas, flota: flota, opciones: o}) do
    listos(
      paradas: Enum.map_join(paradas, ";", &parada/1),
      flota: Enum.map_join(flota, ";", &"#{&1.tipo},#{&1.n},#{&1.cap},#{&1.rend},#{&1.dep}"),
      jornada: o.jornada_h,
      servicio: o.servicio,
      cuotas: if(o.sin_cuotas, do: "no")
    )
  end

  defp listos(params), do: for({k, v} <- params, v not in [nil, ""], do: {k, to_string(v)})

  defp punto(p), do: "#{Float.round(p.lat / 1, 5)},#{Float.round(p.lon / 1, 5)}"

  defp parada(%{dep: dep} = p) when dep != nil, do: "#{punto(p)},d#{dep}"

  defp parada(p) do
    [
      punto(p),
      p.demanda,
      p.ventana && "#{p.ventana.ini}-#{p.ventana.fin}",
      p.tipos && Enum.join(p.tipos, "+")
    ]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(",")
  end

  def sincronizar(socket) do
    a = socket.assigns
    params = params(a)
    con_mapa = params ++ if(a.mapa_abierto, do: [mapa: to_string(a.mapa_abierto.id)], else: [])

    if con_mapa == a.url_escrita do
      socket
    else
      query = ZonaSelector.query(con_mapa)
      ruta = if query == "", do: "/logistica", else: "/logistica?" <> query

      socket
      |> assign(url_params: params, url_escrita: con_mapa)
      |> push_patch(to: ruta, replace: true)
    end
  end

  # --- Leer ---

  @doc "Deja en la vista el plan de un enlace."
  def abrir(socket, %{"modo" => "zona"} = p) do
    zona =
      with clave when is_binary(clave) <- p["zona"],
           {:ok, zona} <- ZonaSelector.resolver(clave),
           do: zona,
           else: (_ -> socket.assigns.zona)

    zdep = with [lat, lon | _] <- partes(p["deposito"]), do: lugar(lat, lon), else: (_ -> nil)

    form =
      Map.merge(
        Zona.zona_params_iniciales(),
        for({k, v} <- p, k in @campos_zona, is_binary(v), into: %{}, do: {k, v})
      )

    form = if tipo(form["tipo"]), do: form, else: %{form | "tipo" => "van"}
    assign(socket, modo: "zona", zona: zona, zdep: zdep, zform: Zona.zona_form(form))
  end

  def abrir(socket, params) do
    case leer(params) do
      nil ->
        socket

      plan ->
        assign(
          socket,
          Map.to_list(plan) ++
            [siguiente: length(plan.paradas) + 1, siguiente_grupo: length(plan.flota) + 1]
        )
    end
  end

  @doc "`%{paradas:, flota:, opciones:}` de unos parámetros, o `nil` si no traen paradas."
  def leer(%{"paradas" => texto} = params) when is_binary(texto) do
    paradas =
      texto
      |> String.split(";", trim: true)
      |> Enum.map(&leer_parada/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.take(@max_paradas)
      |> Enum.with_index(1)
      |> Enum.map(fn {p, i} -> Map.put(p, :id, i) end)
      |> con_deposito()

    if paradas != [] do
      %{
        paradas: paradas,
        flota: leer_flota(params["flota"], paradas),
        opciones: %{
          jornada_h: en(entero_o(params["jornada"], nil), 4..12, nil),
          servicio: en(entero_o(params["servicio"], 5), 0..120, 5),
          sin_cuotas: params["cuotas"] == "no"
        }
      }
    end
  end

  def leer(_params), do: nil

  defp leer_parada(texto) do
    with [lat, lon | resto] <- partes(texto), %{} = p <- lugar(lat, lon) do
      base = Map.merge(p, %{demanda: 1, dep: nil, ventana: nil, tipos: nil})

      Enum.reduce(resto, base, fn campo, p ->
        cond do
          m = Regex.run(~r/\Ad(\d{1,2})\z/, campo) ->
            %{p | dep: m |> List.last() |> String.to_integer()}

          m = Regex.run(~r/\A(\d{1,4})-(\d{1,4})\z/, campo) ->
            [ini, fin] = m |> tl() |> Enum.map(&String.to_integer/1)
            if ini < fin and fin < 1440, do: %{p | ventana: %{ini: ini, fin: fin}}, else: p

          campo =~ ~r/\A\d{1,5}\z/ ->
            %{p | demanda: String.to_integer(campo)}

          true ->
            tipos = campo |> String.split("+") |> Enum.filter(&tipo/1)
            if tipos == [], do: p, else: %{p | tipos: tipos}
        end
      end)
    else
      _ -> nil
    end
  end

  # Numerados de corrido, hasta cinco, y siempre al menos uno: lo mismo que deja hacer la hoja.
  defp con_deposito(paradas) do
    numeros =
      paradas |> depositos() |> Enum.map(& &1.dep) |> Enum.uniq() |> Enum.take(@max_depositos)

    nuevos = numeros |> Enum.with_index(1) |> Map.new()
    vistos = fn paradas -> Enum.map(paradas, &%{&1 | dep: &1.dep && nuevos[&1.dep]}) end

    case {numeros, vistos.(paradas)} do
      {[], [primera | resto]} -> [%{primera | dep: 1} | resto]
      {_, paradas} -> sin_repetidos(paradas)
    end
  end

  # Dos paradas con el mismo número de depósito: la segunda es una entrega.
  defp sin_repetidos(paradas) do
    {paradas, _} =
      Enum.map_reduce(paradas, MapSet.new(), fn p, ya ->
        if p.dep && p.dep in ya, do: {%{p | dep: nil}, ya}, else: {p, MapSet.put(ya, p.dep)}
      end)

    paradas
  end

  defp leer_flota(texto, paradas) do
    deps = paradas |> depositos() |> Enum.map(& &1.dep)

    grupos =
      for g <- String.split(texto || "", ";", trim: true),
          [clave, n, cap, rend, dep] <- [partes(g)],
          t = tipo(clave),
          n = en(entero_o(n, nil), 1..Calculo.max_vehiculos(), nil),
          do: %{
            id: 0,
            tipo: clave,
            n: n,
            cap: en(entero_o(cap, nil), 1..10_000, t.cap),
            rend: decimal(rend, t.rend),
            dep: en(entero_o(dep, nil), deps, hd(deps))
          }

    {grupos, _} =
      Enum.flat_map_reduce(grupos, Calculo.max_vehiculos(), fn g, libres ->
        if g.n <= libres, do: {[g], libres - g.n}, else: {[], libres}
      end)

    grupos = if grupos == [], do: [%{grupo(0, "van") | dep: hd(deps)}], else: grupos
    for {g, i} <- Enum.with_index(grupos, 1), do: %{g | id: i}
  end

  defp partes(nil), do: []
  defp partes(texto), do: String.split(texto, ",")

  # El mismo recuadro de México que los demás enlaces (docs/producto/citar.md).
  defp lugar(lat, lon) do
    with {lat, ""} when lat >= 14 and lat <= 33.5 <- Float.parse(lat),
         {lon, ""} when lon >= -119 and lon <= -85 <- Float.parse(lon) do
      %{lat: lat, lon: lon}
    else
      _ -> nil
    end
  end

  defp en(valor, validos, defecto), do: if(valor in validos, do: valor, else: defecto)

  # --- Juntar ---

  @doc """
  Un solo plan con las paradas, los depósitos y las flotas de los dos, o
  `{:error, motivo}` si no cabe en los topes. `opciones`, las que quedan.
  """
  def juntar(a, b, opciones) do
    corre = length(depositos(a.paradas))
    mover = fn x -> %{x | dep: x.dep && x.dep + corre} end
    paradas = a.paradas ++ Enum.map(b.paradas, mover)
    flota = a.flota ++ Enum.map(b.flota, mover)
    {n, deps, vehiculos} = {length(paradas), length(depositos(paradas)), total_vehiculos(flota)}

    cond do
      n > @max_paradas ->
        {:error, "Son #{n} paradas y caben #{@max_paradas}."}

      deps > @max_depositos ->
        {:error, "Son #{deps} depósitos y caben #{@max_depositos}."}

      vehiculos > Calculo.max_vehiculos() ->
        {:error, "Son #{vehiculos} vehículos y caben #{Calculo.max_vehiculos()}."}

      true ->
        {:ok, %{paradas: paradas, flota: flota, opciones: opciones}}
    end
  end

  @doc "Km en línea recta entre los depósitos más cercanos de dos planes."
  def separacion_km(a, b) do
    for(p <- depositos(a.paradas), q <- depositos(b.paradas), do: km(p, q)) |> Enum.min()
  end

  defp km(p, q) do
    rad = :math.pi() / 180
    x = (q.lon - p.lon) * rad * :math.cos((p.lat + q.lat) / 2 * rad)
    y = (q.lat - p.lat) * rad
    6371 * :math.sqrt(x * x + y * y)
  end
end
