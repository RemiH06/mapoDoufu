defmodule MapoWeb.PerfilDocumentos do
  @moduledoc """
  Los diez papeles de `/perfil` (docs/producto/perfil.md): cada uno con su piel,
  su fuente, su nivel (la zona, sus municipios o el estado) y lo que no sabe.
  Nada se resume en un puntaje. Reciben el perfil entero de
  `mapo_core/perfil.py` y, en el slot, las notas del equipo.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  @doc "Los papeles en su orden: `{clave, título, tipo, piel}`."
  def documentos do
    [
      {"demografia", "Población", "Cédula censal", "demografia"},
      {"vivienda", "Vivienda", "Ficha de obra", "urbanismo"},
      {"servicios", "Servicios a pie", "Hoja de ruta", "movilidad"},
      {"comercio", "Negocios", "Libro mayor", "comercio"},
      {"consumo", "Gasto de los hogares", "Ticket de caja", "consumo"},
      {"seguridad", "Incidencia delictiva", "Expediente", "seguridad"},
      {"laboral", "Empleo", "Tarjeta de checador", "laboral"},
      {"hacienda", "Hacienda municipal", "Cuenta pública", "urbanismo"},
      {"calle", "Calle a pie", "Libreta de levantamiento", "movilidad"},
      {"ambiente", "Clima y ambiente", "Bitácora de campo", "comercio"}
    ]
  end

  ## Cabecera de la zona

  attr :perfil, :map, required: true

  @doc "Lo primero que se lee: cuánta gente, qué tan junta, en cuántas viviendas y con cuántos negocios."
  def portada(assigns) do
    assigns =
      assign(assigns,
        d: assigns.perfil["demografia"],
        v: assigns.perfil["vivienda"],
        c: assigns.perfil["comercio"]
      )

    ~H"""
    <dl class="perfil-cifras">
      <div>
        <dt>Personas</dt>
        <dd class="num">{gente(@d, "pobtot")}</dd>
      </div>
      <div>
        <dt>Por km²</dt>
        <dd class="num">{gente(@d, "densidad")}</dd>
      </div>
      <div>
        <dt>Superficie</dt>
        <dd class="num">{superficie(@perfil["zona"]["km2"])}</dd>
      </div>
      <div>
        <dt>Viviendas habitadas</dt>
        <dd class="num">{vivienda(@perfil, @v && @v["habitadas"])}</dd>
      </div>
      <div>
        <dt>Escolaridad</dt>
        <dd class="num">
          {if @d && @d["graproes"], do: "#{dato(@d["graproes"], 1)} años", else: "sin dato"}
        </dd>
      </div>
      <div>
        <dt>Negocios</dt>
        <dd class="num">{if @c, do: cifra(@c["total_negocios"]), else: "sin dato"}</dd>
      </div>
    </dl>

    <div :if={@d && @d["estimada"]} class="perfil-estimada" id="perfil-estimada">
      <p>{estimacion(@d)}</p>
      <details id="perfil-metodo" phx-mounted={JS.ignore_attributes("open")}>
        <summary>Cómo se estima</summary>
        {@d["metodo"]} Aquí: {cuantos(@perfil["agebs"], "AGEB", "AGEB")} y {cuantos(
          @perfil["localidades"],
          "localidad",
          "localidades"
        )}.
      </details>
    </div>
    """
  end

  defp estimacion(%{"error_pct" => nil}),
    do:
      "Menos de 100 personas por estimación: a este tamaño ninguna cifra del censo es de fiar. Elige una zona más grande."

  defp estimacion(%{"error_pct" => e}),
    do: "Gente y viviendas son estimadas (≈): en zonas de este tamaño fallan por ±#{round(e)} %."

  ## Nivel

  attr :perfil, :map, required: true
  attr :de, :string, required: true, doc: "zona | municipios | estado"

  @doc "De quién es el dato: la zona, los municipios que toca o el estado."
  def nivel(assigns) do
    assigns = assign(assigns, texto: texto_nivel(assigns.perfil["zona"], assigns.de))

    ~H"""
    <p class={["nivel", @texto.ajeno? && "ajeno"]}>{@texto.frase}</p>
    """
  end

  defp texto_nivel(_zona, "zona"), do: %{frase: "De la zona", ajeno?: false}
  defp texto_nivel(_zona, "estado"), do: %{frase: "De todo el estado", ajeno?: true}

  # Una tabla con un renglón por municipio no es una suma.
  defp texto_nivel(%{"entera" => true, "municipios" => [_, _ | _]}, "por_municipio"),
    do: %{frase: "Cada municipio por separado", ajeno?: false}

  defp texto_nivel(zona, "por_municipio"), do: texto_nivel(zona, "municipios")

  defp texto_nivel(zona, "municipios") do
    nombres = Enum.map(zona["municipios"] || [], & &1["nombre"])

    case {zona["entera"], nombres} do
      {true, [_]} -> %{frase: "De la zona", ajeno?: false}
      {true, _} -> %{frase: "Suma de los #{length(nombres)} municipios", ajeno?: false}
      {_, [n]} -> %{frase: "De #{n} entero, no de la zona", ajeno?: true}
      {_, ns} -> %{frase: "De #{Enum.join(ns, ", ")} enteros, no de la zona", ajeno?: true}
    end
  end

  ## Población

  attr :titulo, :string, required: true
  attr :valor, :string, required: true
  attr :nota, :string, default: nil

  def casilla(assigns) do
    ~H"""
    <div class="casilla">
      <dt>{@titulo}</dt>
      <dd>{@valor} <small :if={@nota}>{@nota}</small></dd>
    </div>
    """
  end

  attr :partes, :list, required: true, doc: "`{nombre, cantidad o nil, nota}`, en orden"
  attr :etiqueta, :string, required: true

  attr :orden, :list,
    default: nil,
    doc: "todas las partes posibles: su tinta no cambia si falta una"

  # Una tira de partes en orden (de menos a más tinta), con su leyenda en texto: la
  # cifra nunca depende solo del color.
  def tramos(assigns) do
    total = assigns.partes |> Enum.map(&(elem(&1, 1) || 0)) |> Enum.sum()

    assigns =
      assign(assigns,
        partes:
          assigns.partes
          |> Enum.with_index()
          |> Enum.map(fn {{nombre, n, nota}, i} ->
            %{
              nombre: nombre,
              n: n,
              nota: nota,
              i: if(assigns.orden, do: Enum.find_index(assigns.orden, &(&1 == nombre)), else: i),
              parte: if(n && total > 0, do: n / total * 100)
            }
          end)
      )

    ~H"""
    <div class="tramos" role="img" aria-label={@etiqueta}>
      <i
        :for={p <- @partes}
        :if={p.parte && p.parte > 0}
        data-i={p.i}
        style={"width: #{p.parte}%"}
        title={"#{p.nombre}: #{p.nota}"}
      ></i>
    </div>
    <ul class="tramos-leyenda">
      <li :for={p <- @partes}>
        <span class="muestra" data-i={p.i} aria-hidden="true"></span>
        <span>{p.nombre}</span>
        <b class="num">{if p.parte, do: pct(p.parte), else: "reservado"}</b>
        <small>{p.nota}</small>
      </li>
    </ul>
    """
  end

  ## Vivienda

  ## Servicios a pie

  ## Negocios

  ## Gasto

  ## Seguridad

  attr :tipos, :list, required: true
  attr :maximo, :any, required: true

  def barras(assigns) do
    ~H"""
    <ul class="barras">
      <li :for={[tipo, n] <- @tipos}>
        <span>{tipo}</span>
        <span class="carril">
          <i class="barra" style={"width: #{if @maximo > 0, do: n / @maximo * 100, else: 0}%"}></i>
        </span>
        <span class="num">{cifra(n)}</span>
      </li>
    </ul>
    """
  end

  ## Empleo

  ## Hacienda

  ## Cifras

  @doc "Un número del perfil, o \"sin dato\"."
  def dato(v, decimales \\ nil)
  def dato(nil, _), do: "sin dato"
  def dato(v, nil), do: cifra(v)
  def dato(v, decimales), do: cifra(v, decimales)

  @doc """
  Gente o viviendas: exacta si la zona son municipios enteros; si es una
  estimación, con dos cifras significativas y ≈, para no fingir precisión.

      iex> MapoWeb.PerfilDocumentos.aprox(2811)
      "≈ 2,800"
      iex> MapoWeb.PerfilDocumentos.aprox(64)
      "≈ 64"
      iex> MapoWeb.PerfilDocumentos.aprox(128_400.7)
      "≈ 130,000"
  """
  def aprox(v) do
    n = round(v)
    paso = Integer.pow(10, max(length(Integer.digits(n)) - 2, 0))
    "≈ #{cifra(round(n / paso) * paso)}"
  end

  def gente(nil, _clave), do: "sin dato"

  def gente(d, clave) do
    cond do
      is_nil(d[clave]) -> "sin dato"
      d["estimada"] -> aprox(d[clave])
      true -> cifra(round(d[clave]))
    end
  end

  def vivienda(_perfil, nil), do: "sin dato"

  def vivienda(perfil, v),
    do: if(perfil["zona"]["entera"], do: cifra(round(v)), else: aprox(v))

  def superficie(nil), do: "sin dato"
  def superficie(km2) when km2 < 10, do: "#{cifra(km2 / 1, 2)} km²"
  def superficie(km2), do: "#{cifra(round(km2))} km²"

  def pct(nil), do: "sin dato"
  def pct(v) when v > 0 and v < 0.05, do: "<0.1 %"
  def pct(v), do: "#{cifra(v / 1, 1)} %"

  def cuantos(1, uno, _varios), do: "1 #{uno}"
  def cuantos(n, _uno, varios), do: "#{cifra(n)} #{varios}"

  # De quién son los documentos por municipio, dentro de una frase.
  def suyos(perfil) do
    case perfil["zona"]["municipios"] do
      [m] -> m["nombre"]
      _ -> "estos municipios"
    end
  end

  def maximo(pares), do: pares |> Enum.map(&List.last/1) |> Enum.max(fn -> 0 end)
end
