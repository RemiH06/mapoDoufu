defmodule MapoWeb.MapasLive.Seguir do
  @moduledoc """
  Hacer un mapa que siga a otro (docs/producto/mapas-guardados.md, "Mapas
  ligados"): qué partes se siguen y cómo se llama. El original no cambia ni se
  entera.
  """

  use MapoWeb, :live_view

  alias Mapo.Mapas
  alias MapoWeb.GuardarMapa
  alias MapoWeb.Mapas.Seguir

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="guardados">
      <section class="doc pegado" aria-labelledby="t-seguir">
        <header class="doc-cab">
          <h1 id="t-seguir">Seguir un mapa</h1>
          <.link navigate={~p"/mapas"} class="doc-tipo">Mapas guardados</.link>
        </header>

        <form id="seguir" phx-change="cambiar" phx-submit="crear" class="combinar">
          <div class="doc-seccion">
            <p>
              Un mapa tuyo que empieza igual que <b>{@original.nombre}</b>. Cuando el original
              cambie, te avisa al abrirlo y tú decides si traes los cambios. Lo que hagas en el
              tuyo no toca el original.
            </p>
          </div>

          <div class="doc-seccion">
            <fieldset>
              <legend class="etiqueta">Qué sigue</legend>
              <%!-- Sin esto, quitar todas no mandaría `partes`. --%>
              <input type="hidden" name="partes[]" value="" />
              <label :for={p <- @partes} class="combinar-opcion">
                <input
                  type="checkbox"
                  name="partes[]"
                  value={p}
                  checked={p in @sigue and not suelta?(p, @sigue)}
                  disabled={suelta?(p, @sigue)}
                />
                <span>{Seguir.nombre(p)}</span>
              </label>
            </fieldset>
            <p class="secundario">
              Lo que no sigas empieza igual y es tuyo.
              <span :if={"zona" in @partes}>
                Para usar los mismos criterios en otra ciudad, quita la zona y cámbiala al abrirlo.
                Lo oculto va con ella.
              </span>
            </p>
            <p :if={@original.vista == "mapa"} class="secundario">
              Un acetato que se le ponga después al original también te llega.
            </p>
          </div>

          <div class="doc-seccion">
            <label class="combinar-nombre">
              <span class="etiqueta">Nombre del mapa nuevo</span>
              <input
                type="text"
                name="nombre"
                value={@nombre}
                maxlength="120"
                required
                autocomplete="off"
                class="campo"
              />
            </label>
            <p :if={@error} class="aviso" role="alert">{@error}</p>
            <div class="doc-botones">
              <button class="boton primario" phx-disable-with="Guardando...">
                Crear y abrir el mapa
              </button>
            </div>
          </div>
        </form>
      </section>
    </Layouts.app>
    """
  end

  # Lo oculto son lugares de la zona: sin seguirla, no se sigue.
  defp suelta?("oculto", sigue), do: "zona" not in sigue
  defp suelta?(_parte, _sigue), do: false

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    original = Mapas.obtener(socket.assigns.current_scope, id)

    if original && Seguir.se_sigue?(original) do
      partes = Seguir.puestas(original)

      {:ok,
       assign(socket,
         page_title: "Seguir un mapa",
         original: original,
         partes: partes,
         sigue: partes,
         nombre: String.slice(original.nombre, 0, 111) <> " (ligado)",
         error: nil
       )}
    else
      {:ok,
       socket
       |> put_flash(:error, "Ese mapa ya no existe, no es de tus equipos o no se puede seguir.")
       |> push_navigate(to: ~p"/mapas")}
    end
  end

  @impl true
  def handle_event("cambiar", params, socket), do: {:noreply, leer(socket, params)}

  def handle_event("crear", params, socket) do
    a = (socket = leer(socket, params)).assigns

    case Seguir.crear(a.current_scope, a.original.id, a.nombre, a.partes -- a.sigue) do
      {:ok, mapa} -> {:noreply, push_navigate(socket, to: GuardarMapa.ruta(mapa))}
      {:error, mensaje} -> {:noreply, assign(socket, error: mensaje)}
    end
  end

  defp leer(socket, params) do
    marcadas = List.wrap(params["partes"])
    a = socket.assigns

    # Una casilla apagada no se manda: lo oculto regresa marcado cuando regresa la zona.
    sigue =
      Enum.filter(a.partes, &(&1 in marcadas or (suelta?(&1, a.sigue) and &1 in a.sigue)))

    nombre = if is_binary(params["nombre"]), do: params["nombre"], else: a.nombre
    assign(socket, sigue: sigue, nombre: nombre, error: nil)
  end
end
