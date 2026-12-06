defmodule Mapo.Limite do
  @moduledoc """
  Límite de intentos por clave en ventanas fijas de tiempo, en memoria (ETS).

  Es la barrera real del login: la regla de Cloudflare del plan gratis solo
  cuenta por IP en ventanas de 10 s, no ve el enlace mágico (va por el
  WebSocket) y no cubre la entrada por la tailnet (docs/despliegue.md).

  Mapo corre en un solo nodo, así que basta con memoria. Al reiniciar, los
  contadores vuelven a cero, y eso no importa: un atacante no puede reiniciar
  el servidor.
  """

  use GenServer

  @tabla :mapo_limite
  @limpieza :timer.hours(1)
  # /mapa sin cuenta, por IP y por hora.
  @pesadas_ip 10
  @consultas_ip 200

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc """
  Cuenta un intento y dice si cabe: `true` mientras haya `max` o menos en la
  ventana de `segundos` en curso. Cuenta también los que ya no caben.
  """
  def permitir?(clave, max, segundos) do
    ventana = div(System.system_time(:second), segundos)
    llave = {clave, segundos, ventana}
    :ets.update_counter(@tabla, llave, 1, {llave, 0}) <= max
  end

  @doc """
  Consultas que ocupan a mapo_core segundos (rutas de OSRM, sorteos, VRP): `max` por
  hora por cuenta y tipo. Sin esto, una cuenta cualquiera podía tenerlo ocupado sin
  parar (sesión 30b).
  """
  def pesada?(quien, que, max \\ 60)
  def pesada?(%{user: %{id: id}}, que, max), do: permitir?({que, id}, max, 3600)

  # Sin cuenta (/mapa abierto): por IP y con un tope más chico.
  def pesada?({:ip, ip}, que, _max), do: permitir?({que, {:ip, ip}}, @pesadas_ip, 3600)

  def aviso_pesadas(max \\ 60)
  def aviso_pesadas({:ip, _}), do: aviso_anonimo()
  def aviso_pesadas(%{user: _}), do: aviso_pesadas(60)

  def aviso_pesadas(max),
    do: "Llevas #{max} consultas de este tipo en una hora. Espera un poco."

  @doc "A quién se le cuenta una consulta de una LiveView: la cuenta o, sin ella, la IP."
  def quien(%{current_scope: %{user: _} = scope}), do: scope
  def quien(assigns), do: {:ip, assigns[:ip]}

  @doc """
  Tope general de /mapa sin cuenta: `#{@consultas_ip}` eventos que consultan a
  mapo_core por hora por IP. Las pesadas tienen además el suyo (`#{@pesadas_ip}`).
  """
  def consulta_anonima?(ip), do: permitir?({:mapa_anonimo, ip}, @consultas_ip, 3600)

  def aviso_anonimo,
    do: "Sin cuenta, las consultas tienen un tope por hora. Espera un poco o entra con tu cuenta."

  @doc """
  Corre `consulta` si cabe en `pesada?/3`; si no, responde como un 422 de mapo_core
  con el aviso en `detail.mensaje`, para que la pantalla lo muestre por el mismo camino.
  """
  def pesada(scope, que, consulta, max \\ 60) do
    if pesada?(scope, que, max),
      do: consulta.(),
      else: {:error, {:status, 422, %{"detail" => %{"mensaje" => aviso_pesadas(max)}}}}
  end

  @impl true
  def init(nil) do
    :ets.new(@tabla, [:named_table, :public, :set, write_concurrency: true])
    programar_limpieza()
    {:ok, nil}
  end

  @impl true
  def handle_info(:limpiar, estado) do
    limpiar(System.system_time(:second))
    programar_limpieza()
    {:noreply, estado}
  end

  @doc false
  # Borra las ventanas ya terminadas: (ventana + 1) * segundos < ahora. La prueba usa su
  # propia tabla: limpiar la común borraba los contadores de las que corren a la vez.
  def limpiar(ahora, tabla \\ @tabla) do
    fin = {:*, {:+, :"$2", 1}, :"$1"}
    :ets.select_delete(tabla, [{{{:_, :"$1", :"$2"}, :_}, [{:<, fin, ahora}], [true]}])
  end

  defp programar_limpieza, do: Process.send_after(self(), :limpiar, @limpieza)
end
