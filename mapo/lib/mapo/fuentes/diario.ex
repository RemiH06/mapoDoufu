defmodule Mapo.Fuentes.Diario do
  @moduledoc """
  Revisión diaria de fuentes (sesión 31, docs/producto/actualizacion.md).

  A las 5:00 de Guadalajara (11:00 UTC: México no cambia de horario desde 2022)
  pide a mapo_core la lista de fuentes y revisa, una por una, las que tocan ese
  día. mapo_core baja cada una, compara su huella con la de la última recarga y
  la recarga solo si cambió y pasa sus chequeos; si no, se queda la anterior.
  Al terminar, si algo se recargó, falló o trae un aviso, manda un correo.

  El respaldo de la base corre a las 4:00 (scripts/respaldo.sh). Si Mapo arranca
  después de las 5:00 sin la revisión de hoy (Pixilate estaba apagada), revisa a
  los 30 minutos, para que el respaldo, que se pone al corriente al prender, vaya
  primero.

  Solo corre en producción (`activa: true` en runtime.exs): en dev y en pruebas
  se llama a mano con `correr/0`.
  """

  use GenServer
  require Logger

  alias Mapo.Fuentes.Correo

  @hora_utc 11
  @espera_al_arrancar :timer.minutes(30)
  @primera_mirada :timer.minutes(1)

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil) do
    if config(:activa, false), do: Process.send_after(self(), :arrancar, @primera_mirada)
    {:ok, nil}
  end

  @impl true
  def handle_info(:arrancar, estado) do
    ahora = DateTime.utc_now()

    espera =
      if atrasada?(ahora, ultima_revision()),
        do: @espera_al_arrancar,
        else: hasta_la_siguiente(ahora)

    Process.send_after(self(), :revisar, espera)
    {:noreply, estado}
  end

  def handle_info(:revisar, estado) do
    correr()
    Process.send_after(self(), :revisar, hasta_la_siguiente(DateTime.utc_now()))
    {:noreply, estado}
  end

  @doc """
  Una vuelta: revisa las fuentes que tocan hoy y avisa si hace falta. Regresa los
  resultados, uno por fuente.
  """
  def correr(hoy \\ hoy_en_mexico()) do
    case Mapo.MapoCore.fuentes_revisables() do
      {:ok, %{"fuentes" => fuentes}} ->
        resultados =
          for f <- fuentes, toca?(f, hoy) do
            revisar(f)
          end

        Logger.info("fuentes: #{resumen(resultados)}")
        if Correo.hace_falta?(resultados), do: Correo.enviar(resultados, hoy)
        resultados

      otro ->
        Logger.error("fuentes: no se pudo pedir la lista a mapo_core: #{inspect(otro)}")
        resultados = [falla("lista de fuentes", "mapo_core no respondió: #{inspect(otro)}")]
        Correo.enviar(resultados, hoy)
        resultados
    end
  end

  defp revisar(%{"clave" => clave, "titulo" => titulo}) do
    case Mapo.MapoCore.fuente_revisar(clave) do
      {:ok, resultado} -> resultado
      otro -> falla(titulo, inspect(otro), clave)
    end
  end

  defp falla(titulo, error, clave \\ nil) do
    %{
      "fuente" => clave || titulo,
      "titulo" => titulo,
      "resultado" => "fallo",
      "detalle" => %{"error" => error},
      "avisos" => []
    }
  end

  @doc "¿Toca revisar esta fuente hoy? `dias` vacío es diario; 1 es lunes."
  def toca?(%{"dias" => []}, _hoy), do: true
  def toca?(%{"dias" => dias}, hoy), do: Date.day_of_week(hoy) in dias

  @doc """
  ¿Ya pasó la hora de hoy sin revisión? `ultima` es la revisión más reciente de
  cualquier fuente, o nil si nunca hubo una.
  """
  def atrasada?(ahora, ultima) do
    hora_de_hoy = DateTime.new!(DateTime.to_date(ahora), Time.new!(@hora_utc, 0, 0))

    DateTime.compare(ahora, hora_de_hoy) == :gt and
      (ultima == nil or DateTime.compare(ultima, hora_de_hoy) == :lt)
  end

  @doc "Milisegundos hasta la próxima hora de revisión."
  def hasta_la_siguiente(ahora) do
    hoy = DateTime.new!(DateTime.to_date(ahora), Time.new!(@hora_utc, 0, 0))
    siguiente = if DateTime.compare(ahora, hoy) == :lt, do: hoy, else: DateTime.add(hoy, 1, :day)
    DateTime.diff(siguiente, ahora, :millisecond)
  end

  defp ultima_revision do
    with {:ok, %{"fuentes" => fuentes}} <- Mapo.MapoCore.fuentes_revisables() do
      fuentes
      |> Enum.flat_map(fn
        %{"ultima" => %{"revisado_en" => r}} -> [r]
        _ -> []
      end)
      |> Enum.flat_map(fn r ->
        case DateTime.from_iso8601(r) do
          {:ok, dt, _} -> [dt]
          _ -> []
        end
      end)
      |> Enum.max(DateTime, fn -> nil end)
    else
      # Sin respuesta, como si no hubiera revisión: se intenta a los 30 minutos.
      _ -> nil
    end
  end

  defp hoy_en_mexico, do: DateTime.utc_now() |> DateTime.add(-6, :hour) |> DateTime.to_date()

  defp resumen(resultados) do
    resultados |> Enum.frequencies_by(& &1["resultado"]) |> inspect()
  end

  defp config(llave, default),
    do: Application.get_env(:mapo, __MODULE__, []) |> Keyword.get(llave, default)
end
