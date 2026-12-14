defmodule MapoWeb.BuscadorLive.Listado do
  @moduledoc """
  La respuesta de ordenar o comparar lugares en /buscador (sesión 60,
  docs/producto/buscador.md): la lista por un solo dato con sus condiciones, la tabla
  de varios municipios y la cuenta dentro de una colonia. Nunca un ganador ni una
  calificación que junte datos.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  # Las que se ven sin pedir más; mapo_core manda hasta 200.
  @a_la_vista 15

  attr :intencion, :string, required: true
  attr :cifras, :map, required: true

  def resultado(%{intencion: "comparar"} = assigns) do
    ~H"""
    <p class="leyenda">
      Cada renglón es un dato por su lado: Mapo no dice cuál municipio es mejor.
    </p>
    <div class="comparacion-caja" tabindex="0" role="region" aria-label={@cifras["que"]}>
      <table class="cifras comparacion">
        <thead>
          <tr>
            <th scope="col">Dato</th>
            <th :for={m <- @cifras["municipios"]} scope="col" class="num">
              <.link navigate={"/perfil?zona=mun:#{m["clave"]}"}>{m["nombre"]}</.link>
            </th>
          </tr>
        </thead>
        <tbody :for={t <- @cifras["temas"]}>
          <tr class="tema">
            <th scope="rowgroup" colspan={length(@cifras["municipios"]) + 1}>{t["tema"]}</th>
          </tr>
          <tr :for={f <- t["filas"]}>
            <th scope="row" title={f["nota"]}>{f["etiqueta"]} <small>{f["unidad"]}</small></th>
            <td :for={v <- f["valores"]} class="num">{valor(v, f["decimales"])}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <.notas filas={Enum.flat_map(@cifras["temas"], & &1["filas"])} />
    """
  end

  def resultado(assigns) do
    assigns = assign(assigns, a_la_vista: @a_la_vista)

    ~H"""
    <p>{resumen(@cifras)}</p>
    <ul :if={@cifras["fuera"] != []} class="condiciones">
      <li :for={c <- @cifras["fuera"]}>{condicion(c, @cifras["nivel"])}</li>
    </ul>

    <p :if={@cifras["filas"] == []} class="aviso">Ninguno cumple con todo.</p>

    <table :if={@cifras["filas"] != []} id="tabla-listado" class="cifras listado">
      <thead>
        <tr>
          <th scope="col">{if @cifras["nivel"] == "colonia", do: "Colonia", else: "Municipio"}</th>
          <th scope="col" class="num">
            {corta(@cifras["dato"])} <small>{@cifras["dato"]["unidad"]}</small>
          </th>
          <th :if={@cifras["casos"]} scope="col" class="num">Casos al año</th>
          <th :for={c <- @cifras["columnas"]} scope="col" class="num">
            {c["etiqueta"]} <small>{c["unidad"]}</small>
          </th>
          <th :if={@cifras["dato"]["clave"] != "poblacion"} scope="col" class="num">Habitantes</th>
          <th scope="col"><span class="sr-only">En el plano</span></th>
        </tr>
      </thead>
      <tbody>
        <tr :for={f <- @cifras["filas"]}>
          <td>
            <.link navigate={"/perfil?zona=#{f["clave"]}"}>{f["nombre"]}</.link>
            <small :if={f["detalle"]}>{f["detalle"]}</small>
          </td>
          <td class="num">{valor(f["valor"], @cifras["dato"]["decimales"])}</td>
          <td :if={@cifras["casos"]} class="num">{valor(f["casos"], 0)}</td>
          <td :for={c <- @cifras["columnas"]} class="num">
            {valor(f["extras"][c["clave"]], c["decimales"])}
          </td>
          <td :if={@cifras["dato"]["clave"] != "poblacion"} class="num">
            {valor(f["poblacion"], 0)}
          </td>
          <td>
            <button
              :if={f["lat"]}
              type="button"
              class="enlace"
              phx-click="ver_foco"
              phx-value-lat={f["lat"] / 1}
              phx-value-lon={f["lon"] / 1}
              phx-value-nivel={@cifras["nivel"]}
              aria-label={"Ver #{f["nombre"]} en el plano"}
            >
              Ver
            </button>
          </td>
        </tr>
      </tbody>
    </table>
    <button
      :if={length(@cifras["filas"]) > @a_la_vista}
      type="button"
      id="ver-todas"
      class="enlace"
      aria-controls="tabla-listado"
      aria-expanded="false"
      phx-click={
        JS.toggle_class("todas", to: "#tabla-listado")
        |> JS.toggle_attribute({"aria-expanded", "true", "false"})
      }
    >
      <span class="ver-mas">Ver {cuantas(@cifras)}</span><span class="ver-menos">Ver menos</span>
    </button>
    <p :if={@cifras["nota"]} class="leyenda">{@cifras["nota"]}</p>
    """
  end

  attr :filas, :list, required: true

  # En la comparación cada dato trae su nota: juntas y sin repetir, por si se piden.
  defp notas(assigns) do
    assigns =
      assign(assigns,
        por_nota:
          assigns.filas
          |> Enum.filter(& &1["nota"])
          |> Enum.group_by(& &1["nota"], & &1["etiqueta"])
      )

    ~H"""
    <details class="como-se-lee" phx-mounted={JS.ignore_attributes(["open"])}>
      <summary>Qué no dice cada dato</summary>
      <p :for={{nota, datos} <- @por_nota} class="leyenda">
        <b>{Enum.join(datos, ", ")}.</b> {nota}
      </p>
    </details>
    """
  end

  attr :cifras, :map, required: true
  attr :unidad, :string, required: true

  def en_colonia(assigns) do
    ~H"""
    <p class="grande num">{cifra(@cifras["total_negocios"])}</p>
    <p>
      {@unidad} en <.link
        navigate={"/perfil?zona=#{@cifras["colonia"]["clave"]}"}
        class="enlace"
        phx-no-format
      >{@cifras["colonia"]["nombre"]}</.link>, {@cifras["colonia"]["municipio"]}<span :if={
        @cifras["colonia"]["poblacion"]
      }>, donde viven {cifra(
        @cifras["colonia"]["poblacion"]
      )} personas</span>.
    </p>
    """
  end

  @doc "Quién publica la fuente de un dato, para el pie."
  def quien(%{"evento" => evento, "fuente" => fuente}) do
    case MapoWeb.Eventos.fuentes(evento) do
      [%{autor: autor} | _] -> autor
      _ -> MapoWeb.Cita.autor(fuente) || fuente
    end
  end

  defp resumen(c) do
    orden = if c["orden"] == "menos", do: "de menos a más", else: "de más a menos"
    cuantos = "#{cifra(c["cumplen"])} de #{cifra(c["total"])} #{nivel(c["nivel"], c["total"])}"
    "#{cuantos}, #{orden}."
  end

  defp nivel("colonia", 1), do: "colonia"
  defp nivel("colonia", _), do: "colonias"
  defp nivel(_, 1), do: "municipio"
  defp nivel(_, _), do: "municipios"

  defp condicion(c, nivel) do
    op = if c["op"] == "<=", do: "o menos", else: "o más"

    "#{c["etiqueta"]}: #{valor(c["valor"], 0)} #{op} (#{c["unidad"]}). Deja fuera #{cifra(c["fuera"])} #{nivel(nivel, c["fuera"])}" <>
      if(c["sin_dato"] > 0, do: " y #{cifra(c["sin_dato"])} sin ese dato.", else: ".")
  end

  # "Negocios de un giro: Farmacia" ya está en el título.
  defp corta(%{"clave" => "giro"}), do: "Cuántos"
  defp corta(dato), do: dato["etiqueta"]

  defp cuantas(%{"filas" => filas, "cumplen" => n}) do
    case length(filas) do
      ^n -> "los #{cifra(n)}"
      hay -> "los primeros #{cifra(hay)}"
    end
  end

  defp valor(nil, _decimales), do: "sin dato"
  defp valor(v, 0) when is_float(v) and v == trunc(v), do: cifra(trunc(v))
  defp valor(v, 0) when is_float(v), do: cifra(v, 1)
  defp valor(v, 0), do: cifra(v)
  defp valor(v, decimales), do: cifra(v, decimales)
end
