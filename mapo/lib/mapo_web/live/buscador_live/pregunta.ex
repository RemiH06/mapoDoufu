defmodule MapoWeb.BuscadorLive.Pregunta do
  @moduledoc """
  La pregunta de /buscador escrita como frase con huecos: la intención, el
  rubro o sector y los lugares, cada hueco un botón que abre su campo.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras

  alias MapoWeb.BuscadorLive.{Lugares, MetaGuiada}

  attr :intencion, :string, required: true
  attr :plantilla, :map, required: true
  attr :catalogo, :map, required: true
  attr :municipios, :list, required: true

  def frase(%{intencion: "donde_poner"} = assigns) do
    ~H"""
    ¿Dónde poner <.que plantilla={@plantilla} catalogo={@catalogo} /> en
    <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  def frase(%{intencion: "cuantos"} = assigns) do
    ~H"""
    ¿Cuántos negocios de <.que plantilla={@plantilla} catalogo={@catalogo} /> hay en
    <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  def frase(%{intencion: "cuantos_cerca"} = assigns) do
    ~H"""
    ¿Cuántos negocios de <.que plantilla={@plantilla} catalogo={@catalogo} /> hay a
    <input
      type="number"
      name="plantilla[minutos]"
      value={@plantilla["minutos"]}
      min="1"
      phx-debounce="400"
      aria-label="Minutos"
      class={["hueco corto", is_nil(@plantilla["minutos"]) && "vacio"]}
    /> minutos en auto de
    <%= if @plantilla["lat"] do %>
      <span class="hueco lleno">
        {cifra(@plantilla["lat"], 4)}, {cifra(@plantilla["lon"], 4)}
      </span>?
    <% else %>
      <span class="hueco vacio">un punto: clic en el plano</span>?
    <% end %>
    <button type="button" phx-click="usar_ubicacion" class="enlace">Usar mi ubicación</button>
    """
  end

  def frase(%{intencion: "donde_contratar"} = assigns) do
    ~H"""
    ¿Dónde busco gente de
    <select
      name="plantilla[edad]"
      aria-label="Edad"
      class={["hueco", is_nil(@plantilla["edad"]) && "vacio"]}
    >
      <option value="">qué edad</option>
      {Phoenix.HTML.Form.options_for_select(
        Enum.map(@catalogo["edades"], &{&1["nombre"], &1["edad"]}),
        @plantilla["edad"]
      )}
    </select>
    en <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  def frase(%{intencion: "listado"} = assigns) do
    ~H"""
    <Lugares.listado plantilla={@plantilla} catalogo={@catalogo} municipios={@municipios}>
      <:giro><.que plantilla={@plantilla} catalogo={@catalogo} /></:giro>
    </Lugares.listado>
    """
  end

  def frase(%{intencion: "comparar"} = assigns) do
    ~H"""
    Comparar <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />
    """
  end

  def frase(%{intencion: "meta"} = assigns) do
    ~H"""
    <MetaGuiada.frase plantilla={@plantilla} municipios={@municipios}>
      <:giro>, giro: <.que plantilla={@plantilla} catalogo={@catalogo} /></:giro>
    </MetaGuiada.frase>
    """
  end

  def frase(%{intencion: "perfil", plantilla: %{"colonia" => c}} = assigns) when is_binary(c) do
    ~H"""
    ¿Cómo es <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />?
    """
  end

  def frase(%{intencion: "perfil"} = assigns) do
    ~H"""
    ¿Cómo es <select
      name="plantilla[municipio]"
      aria-label="Municipio"
      class={["hueco", length(@plantilla["municipios"]) != 1 && "vacio"]}
    >
      <option value="">qué municipio</option>
      {Phoenix.HTML.Form.options_for_select(@municipios, List.first(@plantilla["municipios"]))}
    </select>?
    """
  end

  attr :plantilla, :map, required: true
  attr :catalogo, :map, required: true

  # Abre el menú de rubros (`menu_rubros`), que vive fuera de la plantilla.
  defp que(assigns) do
    ~H"""
    <button
      type="button"
      id="hueco-rubro"
      popovertarget="menu-rubros"
      aria-haspopup="dialog"
      aria-label={"Rubro o sector: #{nombre_que(@plantilla, @catalogo) || "sin elegir"}"}
      class={["hueco", is_nil(@plantilla["rubro"] || @plantilla["sector"]) && "vacio"]}
    >
      {nombre_que(@plantilla, @catalogo) || "qué rubro"}
    </button>
    """
  end

  defp nombre_que(%{"rubro" => r}, catalogo) when is_binary(r) do
    Enum.find_value(catalogo["sectores"], fn s ->
      Enum.find_value(s["rubros"], &(&1["rubro"] == r && &1["nombre"]))
    end)
  end

  defp nombre_que(%{"sector" => clave}, catalogo) when is_binary(clave) do
    Enum.find_value(catalogo["sectores"], &(&1["sector"] == clave && "todo #{&1["nombre"]}"))
  end

  defp nombre_que(_, _), do: nil
end
