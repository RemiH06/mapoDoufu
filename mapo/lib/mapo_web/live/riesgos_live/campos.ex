defmodule MapoWeb.RiesgosLive.Campos do
  @moduledoc """
  El formulario de `/riesgos` y lo que se lee de su URL: el radio del círculo,
  qué tan cerca contar la gente (metros) y hasta dónde buscar lo que ha pasado
  alrededor (kilómetros: sismos, volcanes, ciclones; `MapoWeb.Eventos`). Ver
  docs/producto/vista-riesgos.md y docs/producto/citar.md.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  alias MapoWeb.Eventos

  @cercas [
    {"250 m", "250"},
    {"500 m", "500"},
    {"1 km", "1000"},
    {"2 km", "2000"},
    {"5 km", "5000"}
  ]
  @cercas_validas Enum.map(@cercas, &elem(&1, 1))

  def cercas_validas, do: @cercas_validas

  @doc "Los valores del formulario, con los de siempre donde falten."
  def formulario(params) do
    base = %{"radio_km" => "2", "cerca_m" => "1000", "alrededor_km" => "50"}
    to_form(Map.merge(base, Map.take(params, Map.keys(base))), as: "riesgos")
  end

  def cerca(valor) when valor in @cercas_validas, do: {:ok, String.to_integer(valor)}
  def cerca(_), do: {:error, "Elige qué tan cerca contar."}

  def alrededor(valor) do
    if valor in Eventos.alrededores_validos(),
      do: {:ok, String.to_integer(valor)},
      else: {:error, "Elige hasta dónde buscar sismos, volcanes y ciclones."}
  end

  @doc "Si la zona ya consultada cambió de cercanía o de alrededor: se vuelve a consultar sola."
  def cambio?(params, consultada) do
    otra = fn campo, clave ->
      case {campo.(params), consultada[clave]} do
        {{:ok, v}, actual} -> v != actual
        _ -> false
      end
    end

    otra.(&cerca(&1["cerca_m"]), :cerca) or otra.(&alrededor(&1["alrededor_km"]), :alrededor)
  end

  attr :form, :any, required: true
  attr :modo, :string, required: true
  attr :punto, :map, default: nil
  attr :oculto, :boolean, required: true, doc: "con la zona ya consultada, solo los selectores"
  attr :consultando, :boolean, required: true

  def campos(assigns) do
    assigns = assign(assigns, cercas: @cercas, alrededores: Eventos.alrededores())

    ~H"""
    <.form
      for={@form}
      id="riesgos_form"
      class={@oculto && "en-linea"}
      phx-change="cambiar"
      phx-submit="consultar"
    >
      <%= if @modo == "circulo" do %>
        <div hidden={@oculto}>
          <.input
            field={@form[:radio_km]}
            type="number"
            min="0.1"
            max="25"
            step="0.1"
            label="Radio (km)"
          />
          <p class="secundario">
            {if @punto,
              do:
                "Centro en #{cifra(@punto.lat, 4)}, #{cifra(@punto.lon, 4)}. Toca otro lugar para moverlo.",
              else: "Toca el plano para poner el centro."}
          </p>
        </div>
      <% end %>

      <.input field={@form[:cerca_m]} type="select" label="Contar como cerca" options={@cercas} />
      <.input
        field={@form[:alrededor_km]}
        type="select"
        label="Sismos, volcanes y ciclones a"
        options={@alrededores}
      />
      <div class="botones" hidden={@oculto}>
        <.button variant="primary" phx-disable-with="Consultando..." disabled={@consultando}>
          {if @consultando, do: "Consultando...", else: "Consultar la zona"}
        </.button>
      </div>
    </.form>
    """
  end

  @doc """
  La zona de un enlace: `{:circulo, lon, lat, km}`, `{:zona, clave}` o `nil`. Los
  enlaces de antes de la 29b (`modo=municipio` con `ent` y `mun`, o
  `modo=circulo` con `lat`, `lon` y `radio`) se leen como su clave de zona: ya
  hay citas con ellos.
  """
  def clave_de_url(%{"zona" => "cir:" <> resto}) do
    with [lon, lat, radio] <- String.split(resto, ","),
         {lon, ""} <- Float.parse(lon),
         {lat, ""} <- Float.parse(lat),
         {radio, ""} <- Float.parse(radio) do
      {:circulo, lon, lat, to_string(radio / 1000)}
    else
      _ -> nil
    end
  end

  def clave_de_url(%{"zona" => clave}) when is_binary(clave), do: {:zona, clave}

  def clave_de_url(%{"modo" => "circulo"} = params) do
    with {lat, ""} <- Float.parse(params["lat"] || ""),
         {lon, ""} <- Float.parse(params["lon"] || "") do
      {:circulo, lon, lat, params["radio"] || ""}
    else
      _ -> nil
    end
  end

  def clave_de_url(%{"ent" => ent, "mun" => mun}) when is_binary(ent) and is_binary(mun) do
    if String.match?(ent, ~r/^\d{2}$/) and String.match?(mun, ~r/^\d{3}$/),
      do: {:zona, "mun:#{ent}#{mun}"},
      else: nil
  end

  def clave_de_url(_params), do: nil
end
