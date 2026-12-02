defmodule MapoWeb.MapaLive.CintaMarcas do
  @moduledoc """
  La cinta de "Tus marcas" en /mapa (docs/producto/marcas.md): elegir una
  sesión del equipo, la herramienta, los lápices y quién está en la sesión.
  No es un acetato: va siempre encima y no se reordena.
  """

  use MapoWeb, :html

  alias MapoWeb.Marcas
  alias MapoWeb.Presentes

  attr :elegida, :string, default: nil
  attr :sesiones, :list, required: true
  attr :sesion, :any, default: nil
  attr :herramienta, :string, required: true
  attr :marcas, :map, required: true
  attr :presentes, :list, required: true
  attr :yo, :any, required: true, doc: "el correo de quien ve; false sin cuenta"
  attr :vista, :map, default: nil, doc: "vista compartida por otra persona de la sesión"

  def cinta_marcas(assigns) do
    ~H"""
    <section
      id="cinta-marcas"
      class="cinta pegado"
      hidden={@elegida != "marcas"}
      aria-label="Tus marcas"
    >
      <button type="button" class="asa" data-asa aria-label="Cambiar el alto de la cinta"></button>
      <div class="cinta-titulo">
        <h2>Tus marcas</h2>

        <p class="fuente">a mano, del equipo</p>
      </div>

      <p :if={!@yo} class="cinta-texto">
        Las marcas se guardan en una sesión de equipo.
        <.link
          navigate={~p"/users/log-in"}
          class="enlace"
        >Entra</.link>
        o <.link navigate={~p"/users/register"} class="enlace">crea una cuenta</.link>.
      </p>

      <p :if={@yo && @sesiones == []} class="cinta-texto">
        Las marcas se guardan en una sesión de tu equipo. <.link
          navigate={~p"/teams"}
          class="enlace"
        >Abre o crea una</.link>.
      </p>

      <.form
        :if={@sesiones != []}
        for={%{}}
        as={:marcas}
        id="sesion_marcas_form"
        phx-change="elegir_sesion"
        class="cinta-campos"
      >
        <label>
          <span class="etiqueta">Sesión</span>
          <select name="sesion" class="cinta-control">
            <option value="">Ninguna</option>
            {Phoenix.HTML.Form.options_for_select(
              opciones_sesiones(@sesiones),
              @sesion && @sesion.id
            )}
          </select>
        </label>
      </.form>
      <Marcas.selector :if={@sesion} herramienta={@herramienta} />
      <p :if={@sesiones != []} class="cinta-texto pista-forma">
        <%= if @sesion do %>
          <Marcas.pista herramienta={@herramienta} /> {marcas(map_size(@marcas))}.
        <% else %>
          Elige una sesión para ver sus marcas y poner nuevas.
        <% end %>

        <.link :if={@sesion} navigate={~p"/sesiones/#{@sesion}"} class="enlace">
          Abrir la sesión
        </.link>
      </p>
      <p :if={@sesion} class="cinta-texto">
        <button type="button" id="compartir-vista" phx-click="compartir_vista" class="enlace">
          Compartir mi vista
        </button>
        con quien tenga abierta la sesión: las mismas capas, zona y escalas.
      </p>
      <Marcas.lapices :if={@sesion} marcas={@marcas} yo={@yo} />
      <Presentes.presentes :if={@sesion} presentes={@presentes} />
    </section>
    <Marcas.vista_ofrecida vista={@vista} sesion={@sesion} />
    """
  end

  defp opciones_sesiones(sesiones) do
    sesiones
    |> Enum.group_by(& &1.team.name)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {equipo, lista} -> {equipo, Enum.map(lista, &{&1.nombre, &1.id})} end)
  end

  defp marcas(1), do: "1 marca en la sesión"
  defp marcas(n), do: "#{n} marcas en la sesión"
end
