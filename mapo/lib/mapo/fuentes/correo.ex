defmodule Mapo.Fuentes.Correo do
  @moduledoc """
  El correo de la revisión diaria de fuentes (Mapo.Fuentes.Diario): solo si algo
  se recargó, falló o trae un aviso. Va a `MAPO_AVISOS_CORREO` (o, sin ella, a
  `MAPO_CONTACTO`); sin ninguna, se queda en el log.
  """

  import Swoosh.Email
  require Logger

  alias Mapo.Mailer

  def hace_falta?(resultados),
    do: Enum.any?(resultados, &(&1["resultado"] != "igual" or &1["avisos"] not in [nil, []]))

  def enviar(resultados, hoy) do
    texto = texto(resultados)
    destino = Application.get_env(:mapo, Mapo.Fuentes.Diario, []) |> Keyword.get(:correo)

    if destino in [nil, ""] do
      Logger.warning("fuentes: sin correo de avisos, el resumen se queda aquí:\n" <> texto)
    else
      new()
      |> to(destino)
      |> from({"Mapo", "no-reply@mail.mapo.remlam.dev"})
      |> subject(asunto(resultados, hoy))
      |> text_body(texto)
      |> Mailer.deliver()
      |> case do
        {:ok, _} ->
          :ok

        error ->
          Logger.error("fuentes: no se pudo mandar el correo: #{inspect(error)}\n" <> texto)
      end
    end
  end

  def asunto(resultados, hoy) do
    cuenta = Enum.frequencies_by(resultados, & &1["resultado"])

    partes =
      [{"fallo", "fallaron"}, {"recargada", "recargadas"}]
      |> Enum.flat_map(fn {clave, palabra} ->
        case cuenta[clave] do
          nil -> []
          n -> ["#{n} #{palabra}"]
        end
      end)

    partes = if partes == [], do: ["avisos"], else: partes
    "Fuentes de Mapo, #{hoy}: #{Enum.join(partes, ", ")}"
  end

  def texto(resultados) do
    grupos = [
      {"fallo", "Fallaron (se quedó la versión anterior)"},
      {"recargada", "Recargadas"},
      {"igual", "Sin cambios, con avisos"}
    ]

    secciones =
      for {clave, encabezado} <- grupos,
          filas = Enum.filter(resultados, &incluir?(&1, clave)),
          filas != [] do
        "#{encabezado}:\n\n" <> Enum.map_join(filas, "\n", &linea/1)
      end

    iguales = Enum.count(resultados, &(&1["resultado"] == "igual"))

    Enum.join(secciones, "\n\n") <>
      "\n\n#{length(resultados)} fuentes revisadas, #{iguales} sin cambios.\n" <>
      "Detalle en la tabla fuentes_revisiones (docs/producto/actualizacion.md).\n"
  end

  defp incluir?(r, "igual"), do: r["resultado"] == "igual" and r["avisos"] not in [nil, []]
  defp incluir?(r, clave), do: r["resultado"] == clave

  defp linea(r) do
    detalle = r["detalle"] || %{}

    principal =
      case r["resultado"] do
        "fallo" -> "- #{r["titulo"]}: #{detalle["error"]}"
        "recargada" -> "- #{r["titulo"]}: #{cifras(detalle)}"
        _ -> "- #{r["titulo"]}"
      end

    avisos = Enum.map(r["avisos"] || [], &"    aviso: #{&1}")
    Enum.join([principal | avisos], "\n")
  end

  # Las cifras que dicen de un vistazo si la recarga tiene sentido.
  defp cifras(detalle) do
    detalle
    |> Map.take(
      ~w(filas rutas paradas negocios borrados estados ultimo_trimestre con_punto fecha)
    )
    |> Enum.map_join(", ", fn {k, v} -> "#{k} #{inspect(v)}" end)
  end
end
