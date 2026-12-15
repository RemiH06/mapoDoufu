defmodule MapoWeb.MapaLive.TablaMeta do
  @moduledoc """
  La tabla del acetato "Meta" (docs/producto/tablas.md): un renglón por AGEB o
  localidad que cumple los criterios prendidos, con su cifra en cada criterio,
  ligada al plano. Sirve igual para un cruce de dos mapas, que es una meta.

  En el enlace: `meta_orden` (el criterio por el que va; sin él, por personas) y
  `meta_ocultas` (como `ocultas` en el buscador).
  """

  use MapoWeb, :html

  import Phoenix.LiveView, only: [push_event: 3]
  import MapoWeb.Cifras
  import MapoWeb.MapaLive.Url, only: [sincronizar_url: 1]
  import MapoWeb.TablaLigadaPartes

  alias MapoWeb.TablaLigada

  @max_listadas 20
  # Un AGEB (13) o una localidad (9).
  @clave ~r/\A(\d{12}[0-9A-Z]|\d{9})\z/

  def inicial(socket), do: assign(socket, meta_tabla: TablaLigada.nueva(), meta_orden: nil)

  @doc "Con otra plantilla se empieza de cero; con otros valores, no."
  def para(socket, estado) do
    if socket.assigns.meta && socket.assigns.meta.plantilla == estado.plantilla,
      do: socket,
      else: inicial(socket)
  end

  @doc "Con lugares nuevos: lo oculto y el orden que ya no existen se sueltan."
  def recibir(socket) do
    a = socket.assigns
    ids = Enum.map(a.meta_resultado["criterios"], & &1["id"])

    socket
    |> assign(
      meta_tabla: TablaLigada.limitar(a.meta_tabla, Enum.map(a.meta_lugares, & &1["c"])),
      meta_orden: if(a.meta_orden in ids, do: a.meta_orden)
    )
    |> depurar()
  end

  @doc "Prender o apagar un criterio cambia los renglones: se suelta lo que ya no cumple."
  def depurar(socket) do
    claves = Enum.map(filas(socket.assigns), & &1["c"])
    assign(socket, meta_tabla: TablaLigada.depurar(socket.assigns.meta_tabla, claves))
  end

  @doc "Lo que el plano repinta sin volver a pedir los lugares."
  def estado(a) do
    Map.merge(TablaLigada.para_plano(a.meta_tabla), %{
      activos: activos(a.meta_resultado, a.meta_fuera),
      resalte: a.meta_resalte
    })
  end

  def activos(resultado, fuera), do: Enum.map(resultado["criterios"], & &1["id"]) -- fuera

  # --- Eventos ---

  def evento(_evento, _params, %{assigns: %{meta_resultado: nil}} = socket),
    do: {:noreply, socket}

  def evento("meta_orden", params, socket) do
    ids = Enum.map(socket.assigns.meta_resultado["criterios"], & &1["id"])
    orden = if params["por"] in ids, do: params["por"]
    {:noreply, socket |> assign(meta_orden: orden) |> sincronizar_url()}
  end

  def evento("meta_tabla_" <> accion, params, socket) do
    a = socket.assigns
    filas = filas(a)

    if accion == "elegir" and not Enum.any?(filas, &(&1["c"] == params["clave"])) do
      {:noreply, socket}
    else
      listadas = Enum.map(partir(a.meta_tabla, filas).listadas, & &1["c"])
      {tabla, nueva} = TablaLigada.aplicar(a.meta_tabla, accion, params, listadas)
      plano? = params["plano"] == true
      socket = assign(socket, meta_tabla: tabla)
      estado = Map.put(estado(socket.assigns), :enfocar, if(plano?, do: nil, else: nueva))

      {:noreply,
       socket
       |> push_event("meta_estado", estado)
       |> then(
         &if(plano? and nueva != nil,
           do: push_event(&1, "a_la_vista", %{id: "lugar-#{nueva}"}),
           else: &1
         )
       )
       |> sincronizar_url()}
    end
  end

  # --- Los renglones ---

  # Los que cumplen todos los prendidos, por personas o por un criterio: primero
  # el que lo cumple con más margen. Sin cifra, al final.
  defp filas(a) do
    activos = activos(a.meta_resultado, a.meta_fuera)
    criterio = Enum.find(a.meta_resultado["criterios"], &(&1["id"] == a.meta_orden))

    valor =
      case criterio do
        nil -> &negar(&1["p"])
        %{"id" => id, "op" => op} when op in ["<", "<="] -> &(&1["v"] || %{})[id]
        %{"id" => id} -> &negar((&1["v"] || %{})[id])
      end

    # `nil` es mayor que cualquier número: queda al final.
    for(l <- a.meta_lugares, activos != [], Enum.all?(activos, &(l["k"][&1] == true)), do: l)
    |> Enum.sort_by(&{valor.(&1), &1["c"]})
  end

  defp negar(nil), do: nil
  defp negar(n), do: -n

  defp partir(tabla, filas), do: TablaLigada.partir(tabla, filas, @max_listadas, & &1["c"])

  # --- El enlace ---

  def a_url(%{meta_resultado: nil}), do: []

  def a_url(a) do
    guardadas = a.mapa_abierto && a.mapa_abierto.params["meta_ocultas"]
    [meta_orden: a.meta_orden, meta_ocultas: TablaLigada.a_enlace(a.meta_tabla, guardadas)]
  end

  @doc "Antes de poner la meta de un enlace: `recibir/1` quita lo que no exista."
  def de_url(socket, params) do
    mapa = socket.assigns.mapa_abierto
    guardadas = mapa && mapa.params["meta_ocultas"]

    assign(socket,
      meta_tabla:
        TablaLigada.nueva(TablaLigada.de_enlace(params["meta_ocultas"], guardadas, @clave)),
      meta_orden: params["meta_orden"]
    )
  end

  # --- La cinta ---

  attr :resultado, :map, required: true
  attr :fuera, :list, required: true
  attr :lugares, :list, required: true
  attr :tabla, :any, required: true
  attr :orden, :string, default: nil

  def tabla(assigns) do
    filas =
      filas(%{
        meta_resultado: assigns.resultado,
        meta_fuera: assigns.fuera,
        meta_lugares: assigns.lugares,
        meta_orden: assigns.orden
      })

    partes = partir(assigns.tabla, filas)

    assigns =
      assign(assigns,
        partes: partes,
        total: length(filas),
        ocultas: ocultas_de(partes, assigns),
        todas?:
          partes.listadas != [] and
            Enum.all?(partes.listadas, &(&1["c"] in assigns.tabla.elegidas))
      )

    ~H"""
    <section
      :if={@total > 0 or @ocultas != []}
      class="meta-tabla"
      aria-labelledby="lugares-titulo"
    >
      <h3 id="lugares-titulo">Los lugares que cumplen</h3>
      <%!-- Con tabindex: al ocultar, el botón se apaga y el foco regresa aquí. --%>
      <p
        id="lugares-cuenta"
        class="tabla-cuenta"
        tabindex="-1"
        role="status"
        data-lamina-nota={@partes.ocultas != []}
      >
        <b class="num">{cifra(@total)}</b>
        {if @total == 1, do: "lugar cumple", else: "lugares cumplen"}{if @partes.ocultas != [],
          do: ", #{cuantas(length(@partes.ocultas), "o")}"}.
      </p>

      <.acciones
        :if={@partes.listadas != []}
        id="lugares"
        evento="meta_tabla_"
        tabla={@tabla}
        pista="Marca un renglón o toca su lugar en el plano."
      />

      <div
        :if={@partes.listadas != []}
        class="tabla-ancha"
        tabindex="0"
        role="region"
        aria-label="Lugares por criterio"
      >
        <table class="cifras tabla-ligada">
          <thead>
            <tr>
              <th>
                <label>
                  <input
                    type="checkbox"
                    id="lugares-todas"
                    checked={@todas?}
                    phx-click="meta_tabla_todas"
                    aria-label="Elegir todos los de la lista"
                  /> Lugar
                </label>
              </th>
              <.columna orden={@orden} titulo="Personas" baja?={true} />
              <.columna
                :for={c <- @resultado["criterios"]}
                por={c["id"]}
                orden={@orden}
                titulo={c["corto"] || c["texto"]}
                unidad={unidad(c)}
                largo={c["texto"]}
                baja?={c["op"] not in ["<", "<="]}
                apagada?={c["id"] in @fuera}
              />
            </tr>
          </thead>

          <tbody>
            <tr
              :for={f <- @partes.listadas}
              id={"lugar-#{f["c"]}"}
              class={f["c"] in @tabla.elegidas && "elegida"}
            >
              <td>
                <label>
                  <input
                    type="checkbox"
                    id={"elegir-lugar-#{f["c"]}"}
                    checked={f["c"] in @tabla.elegidas}
                    phx-click="meta_tabla_elegir"
                    phx-value-clave={f["c"]}
                  /> {nombre(f, @resultado)}
                </label>
              </td>
              <td class="num">{if f["p"], do: cifra(f["p"]), else: "sin dato"}</td>
              <td
                :for={c <- @resultado["criterios"]}
                class={["num", c["id"] in @fuera && "apagada"]}
              >
                {celda(f, c)}
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <p :if={@partes.visibles > length(@partes.listadas)} class="leyenda">
        Se listan {length(@partes.listadas)}; en el plano van todos.
      </p>

      <.ocultas id="lugares" evento="meta_tabla_" tabla={@tabla} filas={@ocultas} />
    </section>
    """
  end

  attr :por, :string, default: nil
  attr :orden, :string, default: nil
  attr :titulo, :string, required: true
  attr :unidad, :string, default: nil
  attr :largo, :string, default: nil
  attr :baja?, :boolean, required: true, doc: "va del mayor al menor"
  attr :apagada?, :boolean, default: false

  defp columna(assigns) do
    ~H"""
    <th
      class={["num", @apagada? && "apagada"]}
      aria-sort={if @por == @orden, do: if(@baja?, do: "descending", else: "ascending")}
    >
      <button
        type="button"
        id={"orden-#{@por || "personas"}"}
        phx-click="meta_orden"
        phx-value-por={@por}
        title={@largo || @titulo}
      >
        {@titulo}<small :if={@unidad not in [nil, ""]}>{@unidad}</small><span
          :if={@por == @orden}
          aria-hidden="true"
        >{if @baja?, do: " ▼", else: " ▲"}</span>
      </button>
    </th>
    """
  end

  defp ocultas_de(partes, %{resultado: r, lugares: lugares}) do
    ausentes = MapSet.new(partes.ausentes)

    for(f <- partes.ocultas, do: %{clave: f["c"], nombre: nombre(f, r), cifra: f["p"]}) ++
      for f <- lugares, f["c"] in ausentes do
        %{clave: f["c"], nombre: nombre(f, r), nota: "con estos criterios no cumple"}
      end
  end

  defp nombre(%{"c" => c} = f, resultado) do
    municipio = (resultado["municipios"] || %{})[String.slice(c, 0, 5)]

    case f do
      %{"t" => "ageb"} -> "#{municipio || "AGEB"} · #{String.slice(c, -4, 4)}"
      %{"n" => n} when is_binary(n) -> Enum.join([n | List.wrap(municipio)], ", ")
      _ -> "Localidad #{c}"
    end
  end

  # Con sí o no pero sin cifra: un alcance que seguro queda más lejos.
  defp celda(f, %{"id" => id} = c) do
    case {(f["v"] || %{})[id], f["k"][id]} do
      {nil, true} -> "sí"
      {nil, false} -> "no"
      {nil, _} -> "sin dato"
      {v, _} -> cifra(v / 1, if(c["tipo"] in ~w(censo calle alcance giro), do: 1, else: 0))
    end
  end

  @doc "En qué está la cifra de un criterio."
  def unidad(%{"tipo" => "alcance"} = c), do: if(c["lat"], do: "min en auto", else: "km")
  def unidad(%{"tipo" => "servicio"}), do: "min"
  def unidad(%{"tipo" => "censo"}), do: "%"
  def unidad(%{"tipo" => "densidad"}), do: "personas por km²"
  def unidad(%{"cita" => %{"indicador" => "temperatura"}}), do: "°C"
  def unidad(%{"tipo" => "calle"}), do: "%"
  def unidad(%{"tipo" => "riesgo"}), do: "puntos cerca"
  def unidad(%{"tipo" => "gente"}), do: "del censo"
  def unidad(%{"tipo" => "giro"}), do: "min en auto"
  def unidad(%{"tipo" => "competencia"}), do: "negocios"
  def unidad(_c), do: ""
end
