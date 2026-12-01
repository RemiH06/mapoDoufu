defmodule MapoWeb.PerfilDocumentos.Cedula do
  @moduledoc """
  La cédula censal: población por edad (con su pirámide), discapacidad, lengua y derechohabiencia. Uno de los papeles de `/perfil` (`MapoWeb.PerfilDocumentos`).
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.PerfilDocumentos

  attr :perfil, :map, required: true
  slot :inner_block

  def cedula(assigns) do
    assigns = assign(assigns, d: assigns.perfil["demografia"], r: assigns.perfil["rezago_social"])

    ~H"""
    <article
      id="doc-demografia"
      class="documento pegado d-demografia"
      data-piel="demografia"
      aria-labelledby="t-dem"
    >
      <header>
        <h2 id="t-dem">Población</h2>
        <span class="tipo">Cédula censal</span>
      </header>
      <.nivel perfil={@perfil} de="zona" />

      <%= if @d do %>
        <.piramide :if={@d["piramide"]} bandas={@d["piramide"]} datos={@d} />

        <dl class="casillas">
          <.casilla titulo="Menores de 15" valor={pct(@d["menores15_pct"])} />
          <.casilla titulo="De 60 o más" valor={pct(@d["mayores60_pct"])} />
          <.casilla titulo="Escolaridad promedio" valor={anios(@d["graproes"])} />
          <.casilla titulo="Nacieron en otro estado" valor={pct(@d["nacidos_fuera_pct"])} />
          <.casilla titulo="Económicamente activa" valor={pct(@d["pea_pct"])} nota="de 12 o más" />
          <.casilla titulo="Sin servicios de salud" valor={pct(@d["sin_salud_pct"])} />
          <.casilla titulo="Hogares" valor={gente(@d, "tothog")} />
          <.casilla titulo="Desocupada" valor={gente(@d, "pdesocup")} />
        </dl>
        <p :if={@d["reservados"] > 0} class="falta">
          INEGI reserva algún dato en {cuantos(@d["reservados"], "lugar", "lugares")} con pocas viviendas: no se cuentan como cero.
        </p>
      <% else %>
        <p class="falta">El censo no tiene datos de esta zona.</p>
      <% end %>

      <p class="fuente">INEGI · Censo de Población y Vivienda 2020</p>

      <section :if={@r} class="anexo" aria-labelledby="t-rezago">
        <h3 id="t-rezago">Rezago social por AGEB urbana</h3>

        <%= if @r["grados"] do %>
          <.tramos
            partes={
              for g <- @r["grados"],
                  do:
                    {g["grado"], g["personas"],
                     "#{if g["personas"], do: "#{personas(@d, g["personas"])} personas en "}#{cifra(g["agebs"])} AGEB"}
            }
            orden={["Muy bajo", "Bajo", "Medio", "Alto", "Muy alto"]}
            etiqueta="Personas por grado de rezago social"
          />
          <p class="falta">
            Grado de CONEVAL con 17 indicadores del censo 2020; no mide pobreza ni ingreso. Solo AGEB urbanas: la gente del campo no entra.
          </p>
        <% else %>
          <p class="falta">CONEVAL no publica AGEB urbanas de esta zona.</p>
        <% end %>

        <p class="fuente">CONEVAL · Grado de Rezago Social 2020</p>
      </section>
      {render_slot(@inner_block)}
    </article>
    """
  end

  attr :bandas, :list, required: true
  attr :datos, :map, required: true

  # Las bandas no miden lo mismo (6 años, 35): el alto son los años y el largo, la
  # gente por año, así que el área es la gente. La última va abierta; se dibuja de
  # 60 a 85.
  defp piramide(assigns) do
    maximo =
      assigns.bandas
      |> Enum.flat_map(&[&1["F"] / &1["anios"], &1["M"] / &1["anios"]])
      |> Enum.max()

    assigns =
      assign(assigns,
        filas:
          for b <- Enum.reverse(assigns.bandas) do
            %{
              etiqueta: b["etiqueta"],
              alto: b["anios"] * 3,
              f: b["F"],
              m: b["M"],
              ancho_f: ancho(b["F"] / b["anios"], maximo),
              ancho_m: ancho(b["M"] / b["anios"], maximo)
            }
          end
      )

    ~H"""
    <figure class="piramide">
      <figcaption>
        <span>Mujeres <b class="num">{gente(@datos, "pobfem")}</b></span>
        <span class="piramide-edad">edad</span>
        <span>Hombres <b class="num">{gente(@datos, "pobmas")}</b></span>
      </figcaption>
      <div
        :for={f <- @filas}
        class="piramide-fila"
        style={"height: #{f.alto}px"}
        title={"#{f.etiqueta} años: #{cifra(f.f)} mujeres y #{cifra(f.m)} hombres"}
      >
        <span class="piramide-lado"><i style={"width: #{f.ancho_f}%"}></i></span>
        <span class="piramide-edad">{f.etiqueta}</span>
        <span class="piramide-lado"><i style={"width: #{f.ancho_m}%"}></i></span>
      </div>
      <p class="sr-only">
        {Enum.map_join(
          @bandas,
          "; ",
          &"#{&1["etiqueta"]} años: #{&1["F"]} mujeres, #{&1["M"]} hombres"
        )}
      </p>
    </figure>
    """
  end

  defp ancho(_v, maximo) when maximo <= 0, do: 0
  defp ancho(v, maximo), do: Float.round(v / maximo * 100, 1)

  defp personas(%{"estimada" => true}, n), do: aprox(n)
  defp personas(_d, n), do: cifra(round(n))

  defp anios(nil), do: "sin dato"
  defp anios(v), do: "#{cifra(v / 1, 1)} años"
end
