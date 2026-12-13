defmodule MapoWeb.MapasLive.Planes do
  @moduledoc """
  Combinar dos planes de /logistica (docs/producto/logistica.md), dentro de
  `MapasLive.Combinar`:

  - **Ver juntos:** un mapa con los planes de los dos, cada uno calculado solo.
  - **Recalcular juntos:** un solo plan con las paradas y las flotas de los dos,
    solo si cabe en los topes de la hoja de ruta, y diciendo antes cuánto es.
  """

  use MapoWeb, :html

  import MapoWeb.LogisticaLive.Paradas

  alias Mapo.Mapas.Mapa
  alias MapoWeb.Cifras
  alias MapoWeb.LogisticaLive.{Juntos, Url}

  # Más lejos que esto, una ruta de un depósito al otro ya es un viaje entre ciudades.
  @lejos_km 80

  def de_logistica?(%Mapa{vista: vista}), do: vista in ~w(logistica logistica/juntos)

  @doc """
  Lo que se puede hacer con dos mapas, uno o los dos de logística:
  `{:ok, %{planes:, unido:, opciones:, km:}}` o `{:error, motivo}`. `lado` es de
  cuál se toman las opciones al recalcular.
  """
  def preparar(a, b, lado) do
    with :ok <- los_dos(a, b),
         {:ok, pa} <- planes(a),
         {:ok, pb} <- planes(b),
         :ok <- caben(pa ++ pb) do
      leidos = for {_, p} <- pa ++ pb, do: Url.leer(p)
      {de_a, de_b} = {Url.leer(elem(hd(pa), 1)).opciones, Url.leer(elem(hd(pb), 1)).opciones}

      opciones =
        if de_a == de_b,
          do: [],
          else: [{"a", opciones(de_a)}, {"b", opciones(de_b)}]

      quedan = if lado == "b", do: de_b, else: de_a

      {:ok,
       %{
         planes: pa ++ pb,
         unido: unir(leidos, quedan),
         opciones: opciones,
         km: hd(leidos) |> separacion(tl(leidos))
       }}
    end
  end

  defp los_dos(a, b) do
    if de_logistica?(a) and de_logistica?(b),
      do: :ok,
      else: {:error, "Un plan de logística solo se combina con otro plan de logística."}
  end

  defp planes(%Mapa{vista: "logistica/juntos", params: p}), do: {:ok, Juntos.de_params(p)}

  defp planes(%Mapa{params: p} = m) do
    if Url.leer(p),
      do: {:ok, [{m.nombre, Map.delete(p, "rutas")}]},
      else: {:error, "«#{m.nombre}» es una zona de reparto: solo se combinan hojas de ruta."}
  end

  defp caben(planes) do
    if length(planes) <= Juntos.max(),
      do: :ok,
      else: {:error, "Son #{length(planes)} planes y se ven hasta #{Juntos.max()} juntos."}
  end

  defp unir([primero | resto], opciones) do
    Enum.reduce_while(resto, {:ok, primero}, fn plan, {:ok, junto} ->
      case Url.juntar(junto, plan, opciones) do
        {:ok, junto} -> {:cont, {:ok, junto}}
        error -> {:halt, error}
      end
    end)
  end

  defp separacion(primero, resto),
    do: resto |> Enum.map(&Url.separacion_km(primero, &1)) |> Enum.max()

  defp opciones(o) do
    [
      if(o.jornada_h, do: "jornada de #{o.jornada_h} h", else: "sin límite de jornada"),
      "#{o.servicio} min en cada parada",
      o.sin_cuotas && "sin autopistas de cuota"
    ]
    |> Enum.filter(& &1)
    |> Enum.join(", ")
  end

  @doc "La vista y los parámetros del mapa nuevo."
  def combinado(%{unido: unido, opciones: opciones}, "recalcular", lado) do
    cond do
      opciones != [] and lado not in ~w(a b) ->
        {:error, "Falta decidir: las opciones del cálculo."}

      match?({:ok, _}, unido) ->
        {:ok, plan} = unido
        params = for {k, v} <- Url.plan(plan) ++ [rutas: "1"], into: %{}, do: {to_string(k), v}
        {:ok, "logistica", params}

      true ->
        unido
    end
  end

  def combinado(%{planes: planes}, _juntos, _lado),
    do: {:ok, "logistica/juntos", Juntos.a_params(planes)}

  attr :planes, :map, required: true
  attr :modo, :string, required: true

  @doc "Qué va a pasar, antes de crearlo."
  def detalle(assigns) do
    ~H"""
    <div :if={@modo != "recalcular"} id="planes-juntos">
      <p>
        Queda un mapa con {length(@planes.planes)} planes, cada uno con su color: {Enum.map_join(
          @planes.planes,
          ", ",
          &elem(&1, 0)
        )}. Al abrirlo se calcula uno tras otro,
        unos 6 segundos por plan.
      </p>
    </div>
    <div :if={@modo == "recalcular"} id="planes-recalcular">
      <p :if={match?({:error, _}, @planes.unido)} class="aviso">
        {elem(@planes.unido, 1)} Así no se pueden recalcular en uno solo; se pueden ver juntos.
      </p>
      <% plan = match?({:ok, _}, @planes.unido) && elem(@planes.unido, 1) %>
      <p :if={plan}>
        Queda un solo plan con {num_paradas(plan.paradas)} paradas, {length(depositos(plan.paradas))} depósitos
        y {total_vehiculos(plan.flota)} vehículos, que se puede editar. Al abrirlo se calcula: de 6 a 15
        segundos, y se puede cancelar.
      </p>
      <p :if={plan && @planes.km > lejos_km()} class="aviso">
        Los depósitos quedan a {Cifras.cifra(round(@planes.km))} km en línea recta. Cada vehículo sale y
        vuelve a su depósito, así que entre ciudades lejanas casi nunca se gana algo: conviene verlos
        juntos.
      </p>
    </div>
    """
  end

  defp lejos_km, do: @lejos_km
end
