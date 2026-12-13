defmodule MapoWeb.MapaLive.Centro3d do
  @moduledoc """
  A dónde acerca el botón "Edificios en 3D" (`assets/js/edificios_3d.js`): el centro de un
  municipio grande suele ser campo. docs/producto/caminabilidad.md, "API, acetato y documento".
  """

  alias Mapo.MapoCore.Calle

  # El navegador lo pide al prender el 3D desde lejos, con lo que se ve del plano.
  def evento("centro_3d", params, socket) do
    centro =
      with %{"clave" => clave} <- socket.assigns.zona,
           vista when is_list(vista) <- vista(params),
           {:ok, %{"centro" => centro}} <- Calle.centro_3d(clave, vista) do
        centro
      else
        _ -> nil
      end

    {:reply, %{centro: centro}, socket}
  end

  defp vista(params) do
    valores = for k <- ~w(lat lon oeste sur este norte)a, do: {k, params[to_string(k)]}
    if Enum.all?(valores, fn {_, v} -> is_number(v) end), do: valores
  end
end
