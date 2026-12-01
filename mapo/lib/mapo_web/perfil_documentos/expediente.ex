defmodule MapoWeb.PerfilDocumentos.Expediente do
  @moduledoc """
  El expediente: incidencia delictiva del SESNSP. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def expediente(assigns) do
    s = assigns.perfil["seguridad"]
    tipos = (s && s["por_tipo"]) || []
    serie = (s && s["serie"]) || []

    assigns =
      assign(assigns,
        s: s,
        tipos: tipos,
        maximo: maximo(tipos),
        serie: serie,
        tope: serie |> Enum.map(& &1["total"]) |> Enum.max(fn -> 0 end)
      )

    ~H"""
    <article
      id="doc-seguridad"
      class="documento pegado d-seguridad"
      data-piel="seguridad"
      aria-labelledby="t-seg"
    >
      <span class="pestana-carpeta">SESNSP{@s && " · #{@s["anio"]}"}</span>
      <header>
        <h2 id="t-seg">Incidencia delictiva</h2>
        <span class="tipo">Expediente</span>
      </header>
      <.nivel perfil={@perfil} de="municipios" />

      <%= if @s do %>
        <p>
          <span class="num total">{dato(@s["total_delitos"])}</span>
          delitos registrados en {@s["anio"]}{if @s["por_mil"],
            do: ", #{cifra(@s["por_mil"], 1)} por cada mil habitantes de 2020"}{if @s["meses"] < 12,
            do: " (#{cuantos(@s["meses"], "mes", "meses")})"}
        </p>

        <figure :if={length(@serie) > 1} class="columnas">
          <figcaption>
            Delitos por año{if Enum.any?(@serie, &(&1["meses"] < 12)),
              do: "; rayado, año incompleto"}
          </figcaption>
          <ol>
            <li :for={a <- @serie} title={"#{a["anio"]}: #{cifra(a["total"])} delitos"}>
              <i
                class={a["meses"] < 12 && "incompleto"}
                style={"height: #{if @tope > 0, do: a["total"] / @tope * 100, else: 0}%"}
              ></i>
              <span>{a["anio"] |> to_string() |> String.slice(2, 2)}</span>
            </li>
          </ol>
          <p class="sr-only">{Enum.map_join(@serie, "; ", &"#{&1["anio"]}: #{&1["total"]}")}</p>
        </figure>

        <.barras tipos={Enum.take(@tipos, 8)} maximo={@maximo} />
        <details
          :if={length(@tipos) > 8}
          id="mas-delitos"
          phx-mounted={JS.ignore_attributes("open")}
        >
          <summary>Ver los {length(@tipos)} tipos, incluidos los de cero</summary>
          <.barras tipos={Enum.drop(@tipos, 8)} maximo={@maximo} />
        </details>
      <% else %>
        <p class="falta">
          No hay incidencia del SESNSP cargada para {suyos(@perfil)}. La fuente se carga a mano.
        </p>
      <% end %>

      <p class="fuente">
        SESNSP · incidencia del fuero común: lo denunciado o investigado, no todo lo que pasa
      </p>
      {render_slot(@inner_block)}
    </article>
    """
  end
end
