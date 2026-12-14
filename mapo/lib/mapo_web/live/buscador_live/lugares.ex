defmodule MapoWeb.BuscadorLive.Lugares do
  @moduledoc """
  Los huecos para elegir lugares en /buscador: los municipios, una colonia, y el dato
  con sus condiciones cuando se pide ordenar (docs/producto/buscador.md).
  """

  use MapoWeb, :html

  alias MapoWeb.BuscadorLive.Plantilla

  attr :plantilla, :map, required: true
  attr :municipios, :list, required: true
  attr :vacio, :string, default: nil, doc: "lo que quiere decir no elegir ninguno"

  def municipios(%{plantilla: %{"colonia" => c, "intencion" => i}} = assigns)
      when is_binary(c) and i in ~w(cuantos perfil) do
    ~H"""
    <span class="recorte">
      {@plantilla["colonia_nombre"] || @plantilla["colonia"]}
      <button type="button" phx-click="quitar_colonia" aria-label="Quitar la colonia">×</button>
    </span>
    """
  end

  def municipios(assigns) do
    ~H"""
    <span :for={cve <- @plantilla["municipios"]} class="recorte">
      <input type="hidden" name="plantilla[municipios][]" value={cve} /> {nombre_de(@municipios, cve)}
      <button
        type="button"
        phx-click="quitar_municipio"
        phx-value-cve={cve}
        aria-label={"Quitar #{nombre_de(@municipios, cve)}"}
      >
        ×
      </button>
    </span>

    <select
      name="plantilla[agregar]"
      aria-label="Agregar municipio"
      class={["hueco", @plantilla["municipios"] == [] && is_nil(@vacio) && "vacio"]}
    >
      <option value="" selected>
        {if @plantilla["municipios"] == [], do: @vacio || "qué municipios", else: "+ municipio"}
      </option>
      {Phoenix.HTML.Form.options_for_select(
        Enum.reject(@municipios, fn {_, cve} -> cve in @plantilla["municipios"] end),
        nil
      )}
    </select>
    """
  end

  attr :plantilla, :map, required: true
  attr :catalogo, :map, required: true
  attr :municipios, :list, required: true
  slot :giro, doc: "el hueco del rubro, si se ordena por cuántos negocios hay"

  def listado(assigns) do
    datos = assigns.catalogo["datos"] || []
    nivel = assigns.plantilla["nivel"]

    assigns =
      assign(assigns,
        datos: Enum.filter(datos, &(is_nil(nivel) or nivel in &1["niveles"])),
        con_colonia: for(d <- datos, "colonia" in d["niveles"], do: d["dato"]),
        tope: assigns.catalogo["max_filtros"] || 4
      )

    ~H"""
    Los
    <select
      name="plantilla[nivel]"
      aria-label="Municipios o colonias"
      class={["hueco", is_nil(@plantilla["nivel"]) && "vacio"]}
    >
      {Phoenix.HTML.Form.options_for_select(
        [{"municipios", "municipio"}, {"colonias", "colonia"}],
        @plantilla["nivel"]
      )}
    </select>
    <input type="hidden" name="plantilla[niveles]" value={Enum.join(@con_colonia, ",")} /> con
    <select name="plantilla[orden]" aria-label="Orden" class="hueco">
      {Phoenix.HTML.Form.options_for_select([{"más", "mas"}, {"menos", "menos"}], @plantilla["orden"])}
    </select>
    <select
      name="plantilla[dato]"
      aria-label="Dato"
      class={["hueco", is_nil(@plantilla["dato"]) && "vacio"]}
    >
      <option value="">qué dato</option>
      {Phoenix.HTML.Form.options_for_select(por_tema(@datos), @plantilla["dato"])}
    </select>
    {if @plantilla["dato"] == "giro", do: render_slot(@giro)} en
    <.municipios plantilla={@plantilla} municipios={@municipios} vacio="todo el estado" />
    <span :for={{f, i} <- Enum.with_index(@plantilla["filtros"])} class="condicion">
      y
      <input type="hidden" name={"plantilla[filtros][#{i}][dato]"} value={f["dato"]} /> {dato(
        @datos,
        f["dato"]
      )}
      <input
        type="text"
        inputmode="decimal"
        name={"plantilla[filtros][#{i}][valor]"}
        value={Plantilla.numero(f["valor"])}
        phx-debounce="400"
        autocomplete="off"
        aria-label={"Cuánto: #{dato(@datos, f["dato"])}"}
        class={["hueco corto", is_nil(f["valor"]) && "vacio"]}
      />
      <select name={"plantilla[filtros][#{i}][op]"} aria-label="O más, o menos" class="hueco">
        {Phoenix.HTML.Form.options_for_select([{"o más", ">="}, {"o menos", "<="}], f["op"])}
      </select>
      <button
        type="button"
        class="enlace"
        phx-click="quitar_condicion"
        phx-value-i={i}
        aria-label={"Quitar la condición de #{dato(@datos, f["dato"])}"}
      >
        ×
      </button>
    </span>
    <select
      :if={length(@plantilla["filtros"]) < @tope}
      name="plantilla[nuevo_filtro]"
      aria-label="Agregar una condición"
      class="hueco"
    >
      <option value="" selected>+ condición</option>
      {Phoenix.HTML.Form.options_for_select(por_tema(Enum.reject(@datos, & &1["giro"])), nil)}
    </select>
    """
  end

  attr :colonias, :list, required: true

  @doc "Las colonias que se llaman igual, para elegir cuál."
  def colonias(assigns) do
    ~H"""
    <ul :if={@colonias != []} class="opciones-colonia" aria-label="Colonias con ese nombre">
      <li :for={c <- @colonias}>
        <button
          type="button"
          class="enlace"
          phx-click="elegir_colonia"
          phx-value-colonia={c["colonia"]}
        >
          {c["nombre"]}, {c["municipio"]}
        </button>
        <span :if={c["poblacion"]}>
          {MapoWeb.Cifras.cifra(round(c["poblacion"]))} habitantes
        </span>
      </li>
    </ul>
    """
  end

  defp por_tema(datos) do
    datos
    |> Enum.chunk_by(& &1["tema"])
    |> Enum.map(fn [d | _] = de ->
      {d["tema"], Enum.map(de, &{"#{&1["nombre"]} (#{&1["unidad"]})", &1["dato"]})}
    end)
  end

  defp dato(datos, clave),
    do: Enum.find_value(datos, clave, &(&1["dato"] == clave && &1["nombre"]))

  defp nombre_de(opciones, valor),
    do: Enum.find_value(opciones, valor, fn {n, v} -> if v == valor, do: n end)
end
