defmodule MapoWeb.MapaLive.Escalas do
  @moduledoc """
  El formulario de escala de un acetato (docs/producto/escalas.md): paleta,
  método, clases e invertir, con su resumen en una línea. Lo usan el censo,
  vivienda, los datos del equipo y los servicios.
  """

  use MapoWeb, :html

  alias MapoWeb.Escala

  attr :id, :string, required: true
  attr :evento, :string, required: true
  attr :opciones, :map, required: true
  attr :tres?, :boolean, default: false, doc: "3x3: la paleta y las clases son fijas"
  attr :tinta, :string, required: true, doc: "enfoque del acetato, para la rampa de su tinta"

  def form_escala(assigns) do
    metodos = Escala.metodos()

    assigns =
      assign(assigns,
        form: to_form(Escala.params(assigns.opciones), as: "escala", id: assigns.id),
        metodos:
          if(assigns.tres?, do: Enum.reject(metodos, &(elem(&1, 1) == "manual")), else: metodos)
      )

    ~H"""
    <details
      id={"#{@id}_detalles"}
      class="escala-detalles"
      style={"--tinta-escala: var(--f-#{@tinta})"}
      phx-mounted={Phoenix.LiveView.JS.ignore_attributes(["open"])}
    >
      <summary>
        Escala:
        <span
          :if={not @tres?}
          class="rampa"
          style={rampa_estilo(@opciones.paleta, @opciones.invertir)}
          aria-hidden="true"
        ></span> {resumen_escala(@opciones, @tres?)}
      </summary>

      <.form for={@form} id={"#{@id}_form"} phx-change={@evento} class="cinta-campos cinta-escala">
        <%!-- Cada paleta se ve como su rampa; el nombre, al pasar el cursor y
             para lectores de pantalla. --%>
        <fieldset :if={not @tres?} class="paletas">
          <legend class="etiqueta">Paleta</legend>

          <label
            :for={{nombre, clave} <- Escala.paletas()}
            class="paleta"
            title={nombre}
            style={rampa_estilo(clave, @opciones.invertir)}
          >
            <input
              type="radio"
              name={@form[:paleta].name}
              value={clave}
              checked={@opciones.paleta == clave}
              class="sr-only"
            /> <span class="rampa" aria-hidden="true"></span> <span class="sr-only">{nombre}</span>
          </label>
        </fieldset>

        <.input
          field={@form[:metodo]}
          type="select"
          label="Clases por"
          options={@metodos}
          class="cinta-control"
        />
        <.input
          :if={not @tres? and @opciones.metodo != "manual"}
          field={@form[:clases]}
          type="select"
          label="Clases"
          options={Escala.clases_posibles()}
          class="cinta-control cinta-corto"
        />
        <.input
          :if={not @tres? and @opciones.metodo == "manual"}
          field={@form[:cortes]}
          type="text"
          label="Cortes"
          placeholder="10, 20, 30"
          phx-debounce="600"
          class="cinta-control"
        /> <.input :if={not @tres?} field={@form[:invertir]} type="checkbox" label="Invertir" />
      </.form>
    </details>
    """
  end

  defp rampa_estilo(clave, invertir) do
    r = Escala.rampa(clave, invertir)
    "--rampa: #{r.claro}; --rampa-osc: #{r.oscuro}"
  end

  defp resumen_escala(o, true), do: "3x3, #{metodo_corto(o.metodo)}"

  defp resumen_escala(o, false) do
    {paleta, _} = List.keyfind(Escala.paletas(), o.paleta, 1)
    clases = if o.metodo == "manual", do: "", else: ", #{o.clases} clases"

    "#{String.downcase(paleta)}, #{metodo_corto(o.metodo)}#{clases}#{if o.invertir, do: ", invertida"}"
  end

  defp metodo_corto(m),
    do: m |> then(&List.keyfind(Escala.metodos(), &1, 1)) |> elem(0) |> String.downcase()
end
