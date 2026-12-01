defmodule MapoWeb.PerfilDocumentos.Ticket do
  @moduledoc """
  El ticket de caja: gasto de los hogares de la ENIGH. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def ticket(assigns) do
    c = assigns.perfil["consumo"]
    estado? = assigns.perfil["zona"]["tipo"] == "estado"

    assigns =
      assign(assigns,
        zona: if(estado?, do: nil, else: c && c["zona"]),
        estado: c && c["estado"],
        estado?: estado?
      )

    ~H"""
    <article
      id="doc-consumo"
      class="documento pegado d-consumo"
      data-piel="consumo"
      aria-labelledby="t-con"
    >
      <header>
        <span class="tipo">Ticket de caja</span>
        <h2 id="t-con">Gasto de los hogares</h2>
      </header>

      <%= if @estado do %>
        <.nivel perfil={@perfil} de="estado" />
        <p>Gasto diario promedio por hogar</p>
        <p class="grande num">${dato(@estado["promedio_ponderado"], 2)}</p>
        <.renglon_ticket titulo="Mediana" valor={"$#{dato(@estado["mediana"], 2)}"} />
        <.renglon_ticket titulo="Hogares en la muestra" valor={dato(@estado["n_hogares_muestra"])} />
      <% end %>

      <%= cond do %>
        <% @zona -> %>
          <hr />
          <.nivel perfil={@perfil} de="municipios" />
          <.renglon_ticket titulo="Promedio" valor={"$#{dato(@zona["promedio_ponderado"], 2)}"} />
          <.renglon_ticket titulo="Mediana" valor={"$#{dato(@zona["mediana"], 2)}"} />
          <.renglon_ticket titulo="Hogares en la muestra" valor={dato(@zona["n_hogares_muestra"])} />
          <p class="falta">
            La ENIGH no es representativa por municipio, solo por estado. Úsalo como referencia.
          </p>
        <% @estado? -> %>
        <% true -> %>
          <p class="falta">La muestra de la ENIGH no llegó a {suyos(@perfil)}.</p>
      <% end %>

      <p class="fuente">INEGI · ENIGH</p>
      {render_slot(@inner_block)}
      <div class="dientes" aria-hidden="true"></div>
    </article>
    """
  end

  attr :titulo, :string, required: true
  attr :valor, :string, required: true

  defp renglon_ticket(assigns) do
    ~H"""
    <div class="renglon">
      <span>{@titulo}</span><span></span><b class="num">{@valor}</b>
    </div>
    """
  end
end
