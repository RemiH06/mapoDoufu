defmodule Mapo.TamanoTest do
  # Aviso de tamaño (30a): ningún archivo pasa del umbral salvo los de
  # `tamano_excepciones.txt`, y esos no pueden crecer. La lista solo se achica:
  # al partir un archivo se baja su número o se borra su renglón. Criterio en
  # docs/desarrollo.md, "Avisos de tamaño y complejidad".
  use ExUnit.Case, async: true

  @umbral 500
  @umbral_plantilla 150
  @carpetas ~w(lib test assets/js assets/css)
  @extensiones ~w(.ex .exs .heex .js .css)
  @excepciones Path.expand("tamano_excepciones.txt", __DIR__)
  @external_resource @excepciones

  test "ningún archivo pasa del umbral ni crece si ya pasaba" do
    lista = excepciones("archivo")

    errores =
      for ruta <- archivos(), n = lineas(ruta), tope = Map.get(lista, ruta, @umbral), n > tope do
        "#{ruta}: #{n} líneas (tope #{tope})"
      end

    sobran =
      for {ruta, _} <- lista, not File.exists?(ruta) or lineas(ruta) <= @umbral do
        "#{ruta} ya no pasa del umbral: bórralo de tamano_excepciones.txt"
      end

    assert errores ++ sobran == []
  end

  test "ninguna plantilla ~H pasa del umbral ni crece si ya pasaba" do
    lista = excepciones("plantilla")

    medidas =
      for ruta <- archivos(), String.ends_with?(ruta, ".ex"), do: {ruta, plantilla_mayor(ruta)}

    errores =
      for {ruta, n} <- medidas, tope = Map.get(lista, ruta, @umbral_plantilla), n > tope do
        "#{ruta}: plantilla de #{n} líneas (tope #{tope})"
      end

    sobran =
      for {ruta, _} <- lista, plantilla_mayor(ruta) <= @umbral_plantilla do
        "#{ruta} ya no tiene plantillas largas: bórralo de tamano_excepciones.txt"
      end

    assert errores ++ sobran == []
  end

  defp archivos do
    for carpeta <- @carpetas,
        ruta <- Path.wildcard("#{carpeta}/**/*"),
        Path.extname(ruta) in @extensiones,
        do: ruta
  end

  defp lineas(ruta), do: ruta |> File.read!() |> String.split("\n") |> length() |> Kernel.-(1)

  # La plantilla más larga del archivo: de cada `~H"""` a su `"""`.
  defp plantilla_mayor(ruta) do
    if File.exists?(ruta) do
      ruta
      |> File.read!()
      |> String.split("\n")
      |> Enum.reduce({nil, 0, 0}, fn linea, {inicio, i, mayor} ->
        cond do
          inicio == nil and String.contains?(linea, ~s(~H""")) -> {i, i + 1, mayor}
          inicio != nil and String.trim(linea) == ~s(""") -> {nil, i + 1, max(mayor, i - inicio)}
          true -> {inicio, i + 1, mayor}
        end
      end)
      |> elem(2)
    else
      0
    end
  end

  # Renglones `<tipo> <líneas> <ruta>`; `#` es comentario.
  defp excepciones(tipo) do
    for linea <- File.read!(@excepciones) |> String.split("\n"),
        [^tipo, n, ruta] <- [String.split(linea)],
        into: %{},
        do: {ruta, String.to_integer(n)}
  end
end
