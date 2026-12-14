defmodule MapoWeb.BuscadorLive.MetaGuiada do
  @moduledoc """
  Cuando la pregunta es una meta guiada (docs/producto/metas.md): se enseña cuál se
  entendió, se pide lo que le falte y un botón la abre ya llena en /mapa. Nunca se
  abre sola.
  """

  use MapoWeb, :html

  alias MapoWeb.BuscadorLive.Lugares
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.Metas
  alias MapoWeb.ZonaSelector

  attr :plantilla, :map, required: true
  attr :municipios, :list, required: true
  slot :giro

  def frase(assigns) do
    assigns =
      assign(assigns,
        meta: assigns.plantilla["meta"] && Metas.plantilla(assigns.plantilla["meta"])
      )

    ~H"""
    Meta guiada:
    <select
      name="plantilla[meta]"
      aria-label="Meta guiada"
      class={["hueco", is_nil(@meta) && "vacio"]}
    >
      <option value="">qué meta</option>
      {Phoenix.HTML.Form.options_for_select(
        Enum.map(Metas.plantillas(), &{&1.titulo, &1.clave}),
        @plantilla["meta"]
      )}
    </select>
    <%= if @meta do %>
      en <Lugares.municipios plantilla={@plantilla} municipios={@municipios} />
      {if @meta.giro, do: render_slot(@giro)}
      <%= if @meta.punto do %>
        <span :if={@plantilla["lat"]} class="hueco lleno">punto elegido</span>
        <span :if={is_nil(@plantilla["lat"])} class="hueco">{sin_punto(@meta.punto)}</span>
      <% end %>
      <span class="de-la-meta">{@meta.pregunta} {@meta.nota}</span>
    <% end %>
    """
  end

  defp sin_punto({:requerido, que}), do: "dónde está #{que}: clic en el plano"
  defp sin_punto({:opcional, que}), do: "#{que}, si la hay: clic en el plano"

  attr :ruta, :string, default: nil

  def abrir(assigns) do
    ~H"""
    <.link :if={@ruta} id="abrir-meta" class="boton primario" navigate={@ruta}>
      Abrir en el mapa
    </.link>
    """
  end

  attr :clave, :string, default: nil

  @doc "La meta que va más allá de la pregunta que ya se contestó."
  def ofrecida(assigns) do
    assigns = assign(assigns, meta: assigns.clave && Metas.plantilla(assigns.clave))

    ~H"""
    <p :if={@meta} class="meta-ofrecida">
      Con más criterios hay una meta guiada:
      <button type="button" class="enlace" phx-click="ver_meta">{@meta.titulo}</button>
    </p>
    """
  end

  @doc """
  La meta llena en /mapa, con los valores de omisión de su plantilla; `nil` si le
  falta la zona, el giro o el punto.
  """
  def ruta(%{"intencion" => "meta", "meta" => clave} = p, %{"clave" => zona}, catalogo)
      when is_binary(clave) do
    meta = Metas.plantilla(clave)
    punto = p["lat"] && {p["lat"], p["lon"]}
    giro = if meta.giro, do: Rubros.nombre(catalogo, que(p))

    with false <- p["municipios"] == [],
         {:ok, estado} <- Metas.normalizar(meta, Metas.valores_iniciales(meta), giro, punto) do
      "/mapa?" <> ZonaSelector.query([zona: zona] ++ limpio(Metas.a_url(estado, [])))
    else
      _ -> nil
    end
  end

  def ruta(_plantilla, _zona, _catalogo), do: nil

  defp limpio(params), do: Enum.reject(params, fn {_, v} -> v in [nil, false, ""] end)

  defp que(%{"rubro" => r}) when is_binary(r), do: "rubro:" <> r
  defp que(%{"sector" => s}) when is_binary(s), do: "sector:" <> s
  defp que(_), do: nil
end
