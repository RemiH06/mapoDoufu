defmodule MapoWeb.PerfilLive.Pie do
  @moduledoc """
  El pie de cada documento de `/perfil`: cómo citarlo (`MapoWeb.PerfilLive.Citas`)
  y las notas del equipo (`Mapo.Notas`). Los eventos (`citar`, `crear_nota`,
  `borrar_nota`) los atiende `MapoWeb.PerfilLive.Index`.
  """
  use MapoWeb, :html

  alias MapoWeb.Cita

  attr :documento, :string, required: true
  attr :notas, :map, required: true
  attr :equipo?, :boolean, required: true
  attr :ronda, :integer, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :enlace, :string, default: nil

  def pie(assigns) do
    ~H"""
    <.citar_de documento={@documento} citando={@citando} citas={@citas} enlace={@enlace} />
    <.notas_de documento={@documento} notas={@notas} equipo?={@equipo?} ronda={@ronda} />
    """
  end

  attr :documento, :string, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :enlace, :string, default: nil

  # Como en `/accesibilidad`: la cita se arma al tocarla, con la fecha y el
  # enlace de ese momento.
  defp citar_de(assigns) do
    ~H"""
    <div class="cinta-citar">
      <button
        type="button"
        id={"citar-#{@documento}"}
        class="enlace"
        phx-click="citar"
        phx-value-documento={@documento}
        aria-expanded={to_string(@citando == @documento)}
      >
        {if @citando == @documento, do: "Cerrar la cita", else: "Cómo citar"}
      </button>
      <Cita.como_citar
        :if={@citando == @documento and @citas != []}
        id={"cita-#{@documento}"}
        citas={@citas}
        enlace={@enlace}
      />
    </div>
    """
  end

  attr :documento, :string, required: true
  attr :notas, :map, required: true
  attr :equipo?, :boolean, required: true
  attr :ronda, :integer, required: true

  # La forma lleva la ronda en el id: al guardar una nota se vuelve a crear
  # vacía y cerrada.
  defp notas_de(assigns) do
    assigns =
      assign(assigns,
        notas: assigns.notas[assigns.documento] || [],
        forma: "nota-forma-#{assigns.documento}-#{assigns.ronda}"
      )

    ~H"""
    <div class="notas">
      <ul :if={@notas != []}>
        <li :for={nota <- @notas} id={"nota-#{nota.id}"}>
          <span class="nota-texto">{nota.texto}</span>
          <span class="nota-autor">{nota.user.email}</span>
          <button
            type="button"
            class="nota-borrar"
            phx-click="borrar_nota"
            phx-value-id={nota.id}
            data-confirm="¿Borrar esta nota para todo el equipo?"
            aria-label="Borrar nota"
          >
            ×
          </button>
        </li>
      </ul>

      <%= if @equipo? do %>
        <button
          type="button"
          class="nota-mas"
          phx-click={JS.toggle(to: "##{@forma}", display: "flex") |> JS.focus(to: "##{@forma} input")}
          aria-controls={@forma}
        >
          + nota del equipo
        </button>

        <form id={@forma} phx-submit="crear_nota" class="nota-forma" style="display: none">
          <input type="hidden" name="documento" value={@documento} />
          <input
            type="text"
            name="texto"
            maxlength="500"
            required
            aria-label="Nota del equipo"
            class="campo"
          /> <button class="chico primario">Guardar</button>
        </form>
      <% else %>
        <.link navigate={~p"/teams/new"} class="nota-mas">Crea un equipo para anotar</.link>
      <% end %>
    </div>
    """
  end
end
