defmodule MapoWeb.PerfilDocumentos.Grados do
  @moduledoc """
  Gente por grado en las AGEB urbanas de la zona, en la cédula de `/perfil`: el rezago
  social de CONEVAL y la marginación urbana de CONAPO, cada uno en su anexo y sin
  juntarlos (miden cosas parecidas con indicadores distintos). Ver docs/producto/perfil.md.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos, only: [tramos: 1, aprox: 1]

  @orden ["Muy bajo", "Bajo", "Medio", "Alto", "Muy alto"]

  attr :id, :string, required: true
  attr :titulo, :string, required: true
  attr :datos, :map, default: nil
  attr :d, :map, default: nil, doc: "la demografía: con gente estimada, las cifras van con ≈"
  attr :etiqueta, :string, required: true
  attr :nota, :string, required: true
  attr :sin, :string, required: true, doc: "qué decir si no hay AGEB urbanas de la zona"
  attr :fuente, :string, required: true

  def grados(assigns) do
    assigns = assign(assigns, orden: @orden)

    ~H"""
    <section :if={@datos} class="anexo" aria-labelledby={"t-#{@id}"}>
      <h3 id={"t-#{@id}"}>{@titulo}</h3>
      <%= if @datos["grados"] do %>
        <.tramos
          partes={
            for g <- @datos["grados"],
                do:
                  {g["grado"], g["personas"],
                   "#{if g["personas"], do: "#{personas(@d, g["personas"])} personas en "}#{cifra(g["agebs"])} AGEB"}
          }
          orden={@orden}
          etiqueta={@etiqueta}
        />
        <p class="falta">{@nota}</p>
      <% else %>
        <p class="falta">{@sin}</p>
      <% end %>
      <p class="fuente">{@fuente}</p>
    </section>
    """
  end

  defp personas(%{"estimada" => true}, n), do: aprox(n)
  defp personas(_d, n), do: cifra(round(n))
end
