defmodule MapoWeb.MapasLive.Combinar do
  @moduledoc """
  Combinar dos mapas guardados (docs/producto/mapas-guardados.md). Siempre hace
  uno nuevo, que dice de cuáles salió; los originales no cambian.

  - **Agregar:** los acetatos de los dos. Donde chocan, se pregunta.
  - **Cruzar:** los lugares que cumplen los criterios de los dos, cada uno por
    separado (`MapoWeb.Mapas.Cruce`).

  Los planes de /logistica se combinan entre ellos (`MapasLive.Planes`).
  """

  use MapoWeb, :live_view

  alias Mapo.Mapas
  alias Mapo.Mapas.Versiones
  alias Mapo.MapoCore
  alias MapoWeb.GuardarMapa
  alias MapoWeb.Mapas.Combinar
  alias MapoWeb.Mapas.Cruce
  alias MapoWeb.MapasLive.Planes
  alias MapoWeb.ZonaSelector

  @modos ~w(agregar cruzar juntos recalcular)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="guardados">
      <section class="doc pegado" aria-labelledby="t-combinar">
        <header class="doc-cab">
          <h1 id="t-combinar">Combinar dos mapas</h1>
          <.link navigate={~p"/mapas"} class="doc-tipo">Mapas guardados</.link>
        </header>

        <p :if={length(@mapas) < 2} class="doc-seccion nota">
          Hacen falta dos mapas guardados.
        </p>

        <form
          :if={length(@mapas) > 1}
          id="combinar"
          phx-change="cambiar"
          phx-submit="crear"
          class="combinar"
        >
          <div class="doc-seccion combinar-pares">
            <.elegir_mapa lado="a" titulo="El primero" mapas={@mapas} elegido={@a} otro={@b} />
            <.elegir_mapa lado="b" titulo="El segundo" mapas={@mapas} elegido={@b} otro={@a} />
          </div>

          <div class="doc-seccion">
            <fieldset>
              <legend class="etiqueta">Cómo</legend>
              <.opcion
                :for={{valor, titulo, que} <- modos(@planes?)}
                name="modo"
                value={valor}
                puesto={@modo}
              >
                <b>{titulo}:</b> {que}
              </.opcion>
            </fieldset>
          </div>

          <p :if={@error} class="doc-seccion aviso" role="alert">{@error}</p>

          <div :if={@listo?} class="doc-seccion" id="combinar-detalle">
            <fieldset :if={not @planes? and length(@zonas) > 1}>
              <legend class="etiqueta">La zona no es la misma. ¿Cuál queda?</legend>
              <.opcion
                :for={{valor, texto, _clave} <- @zonas}
                name="zona"
                value={valor}
                puesto={@elegido["zona"]}
              >
                {texto}
              </.opcion>
              <p :if={not List.keymember?(@zonas, "juntas", 0)} class="secundario">
                Solo se juntan zonas hechas de municipios enteros.
              </p>
            </fieldset>

            <Planes.detalle :if={@planes?} planes={@planes} modo={@modo} />
            <fieldset :if={@modo == "recalcular" and @planes.opciones != []}>
              <legend class="etiqueta">No calculan igual. ¿Con qué opciones?</legend>
              <.opcion
                :for={{valor, texto} <- @planes.opciones}
                name="elegido[opciones]"
                value={valor}
                puesto={@elegido["opciones"]}
              >
                {texto}
              </.opcion>
            </fieldset>
            <.agregar
              :if={@modo == "agregar"}
              choques={@choques}
              puestos={@puestos}
              elegido={@elegido}
            />
            <.cruzar
              :if={@modo == "cruzar"}
              criterios={@criterios}
              catalogo={@catalogo}
              elegido={@elegido}
              nombres={%{1 => @a.nombre, 2 => @b.nombre, 12 => "los dos"}}
              fuera={@fuera}
              ocultas?={@ocultas?}
            />

            <label :if={@crea?} class="combinar-nombre">
              <span class="etiqueta">Nombre del mapa nuevo</span>
              <input
                type="text"
                name="nombre"
                value={@nombre || sugerido(@modo, @a, @b)}
                maxlength="120"
                required
                autocomplete="off"
                class="campo"
              />
            </label>
            <div :if={@crea?} class="doc-botones">
              <button class="boton primario" phx-disable-with="Guardando...">
                Crear y abrir el mapa
              </button>
            </div>
          </div>
        </form>

        <p class="doc-seccion secundario">
          Los dos originales se quedan como están, y el nuevo no cambia si ellos cambian.
        </p>
      </section>
    </Layouts.app>
    """
  end

  attr :lado, :string, required: true
  attr :titulo, :string, required: true
  attr :mapas, :list, required: true
  attr :elegido, :any, required: true
  attr :otro, :any, required: true

  defp elegir_mapa(assigns) do
    ~H"""
    <label>
      <span class="etiqueta">{@titulo}</span>
      <select name={@lado} class="campo">
        <option value="">Elige uno</option>
        <option
          :for={m <- @mapas}
          value={m.id}
          selected={@elegido && @elegido.id == m.id}
          disabled={@otro != nil and @otro.id == m.id}
        >
          {m.nombre}
        </option>
      </select>
    </label>
    """
  end

  attr :name, :string, required: true
  attr :value, :string, required: true
  attr :puesto, :string, default: nil
  slot :inner_block, required: true

  defp opcion(assigns) do
    ~H"""
    <label class="combinar-opcion">
      <input type="radio" name={@name} value={@value} checked={@puesto == @value} required />
      <span>{render_slot(@inner_block)}</span>
    </label>
    """
  end

  defp agregar(assigns) do
    ~H"""
    <p>Queda con: {Enum.map_join(@puestos, ", ", &Combinar.nombre/1)}.</p>
    <fieldset :for={c <- @choques}>
      <legend class="etiqueta">
        {Combinar.nombre(c.que)}: los dos lo traen distinto. ¿Cuál queda?
      </legend>
      <.opcion
        :for={{valor, texto} <- c.opciones}
        name={"elegido[#{c.que}]"}
        value={valor}
        puesto={@elegido[c.que]}
      >
        {texto}
      </.opcion>
    </fieldset>
    """
  end

  defp cruzar(assigns) do
    ~H"""
    <p :if={@criterios == []} id="sin-criterios">
      No hay nada que cruzar: ninguno trae un criterio de sí o no.
    </p>
    <div :if={@criterios != []}>
      <p>
        Cada lugar sale con sí, no o sin dato en cada criterio, y en el mapa se prenden y se apagan:
      </p>
      <ul class="combinar-criterios">
        <li :for={{c, i} <- Enum.with_index(@criterios)}>
          <span>{Cruce.texto(c, @catalogo)}</span>
          <span class="secundario">De {@nombres[c.origen]}</span>
          <select
            :if={Cruce.con_lados?(c)}
            name={"lado[#{i}]"}
            class="campo"
            aria-label="De qué lado se cruza"
          >
            {Phoenix.HTML.Form.options_for_select(
              [{"Que quede cerca", "cerca"}, {"Que quede lejos", "lejos"}],
              Cruce.lado(c)
            )}
          </select>
        </li>
      </ul>
    </div>
    <p :if={@fuera != []} class="secundario">
      No entran, porque solo se pintan: {Enum.map_join(@fuera, ", ", &Combinar.nombre/1)}.
    </p>
    <p :if={@ocultas? and @criterios != []} class="secundario">
      Lo que ocultaste en un mapa no pasa al cruce: se vuelve a evaluar todo.
    </p>
    """
  end

  defp modos(false) do
    [
      {"agregar", "Agregar", "un mapa con los acetatos de los dos."},
      {"cruzar", "Cruzar", "los lugares que cumplen los criterios de los dos, por AGEB."}
    ]
  end

  defp modos(true) do
    [
      {"juntos", "Ver juntos", "los dos planes en el mismo plano, cada uno con su flota."},
      {"recalcular", "Recalcular juntos", "un solo plan con las paradas y las flotas de los dos."}
    ]
  end

  defp sugerido("cruzar", a, b), do: recortar("#{a.nombre} × #{b.nombre}")
  defp sugerido(_modo, a, b), do: recortar("#{a.nombre} + #{b.nombre}")
  defp recortar(texto), do: String.slice(texto, 0, 120)

  @impl true
  def mount(params, _session, socket) do
    mapas = Mapas.listar(socket.assigns.current_scope)

    catalogo =
      with true <- connected?(socket),
           {:ok, %{"sectores" => _} = c} <- MapoCore.buscador_catalogo(),
           do: c,
           else: (_ -> nil)

    {:ok,
     socket
     |> assign(page_title: "Combinar dos mapas", mapas: mapas, catalogo: catalogo)
     |> assign(modo: "agregar", elegido: %{}, lados: %{}, nombre: nil, resueltas: %{})
     |> elegir(params["a"], params["b"])}
  end

  @impl true
  def handle_event("cambiar", params, socket) do
    a = socket.assigns
    mismo? = params["a"] == id(a.a) and params["b"] == id(a.b)
    modo = if params["modo"] in @modos, do: params["modo"], else: a.modo
    igual? = mismo? and modo == a.modo

    # Con otros mapas, lo que se había decidido era de otro choque.
    socket =
      assign(socket,
        modo: modo,
        elegido: if(mismo?, do: decidido(params), else: %{}),
        lados: if(igual?, do: mapa(params["lado"]), else: %{}),
        nombre:
          if(igual? and params["_target"] == ["nombre"],
            do: params["nombre"],
            else: conservar(a, igual?)
          )
      )

    {:noreply, elegir(socket, params["a"], params["b"])}
  end

  def handle_event("crear", params, socket) do
    socket =
      socket
      |> assign(elegido: decidido(params), lados: mapa(params["lado"]), nombre: params["nombre"])
      |> elegir(params["a"], params["b"])

    a = socket.assigns

    with true <- a.listo?,
         {:ok, vista, nuevos} <- combinado(a),
         {:ok, mapa} <-
           Mapas.crear(a.current_scope, %{
             "nombre" => params["nombre"],
             "vista" => vista,
             "params" => nuevos,
             "versiones" => Versiones.de(vista, nuevos),
             "origenes" => [Mapas.origen(a.a), Mapas.origen(a.b)]
           }) do
      {:noreply, push_navigate(socket, to: GuardarMapa.ruta(mapa))}
    else
      {:error, mensaje} -> {:noreply, put_flash(socket, :error, mensaje)}
      _ -> {:noreply, socket}
    end
  end

  defp conservar(a, true), do: a.nombre
  defp conservar(_a, false), do: nil

  defp decidido(params), do: params["elegido"] |> mapa() |> Map.put("zona", params["zona"])
  defp mapa(m) when is_map(m), do: m
  defp mapa(_), do: %{}
  defp id(nil), do: ""
  defp id(m), do: to_string(m.id)

  defp zona_final(%{zonas: []}), do: {:error, "Ninguno de los dos tiene zona."}
  defp zona_final(%{zonas: [{_, _, clave}]}), do: {:ok, clave}

  defp zona_final(a) do
    case List.keyfind(a.zonas, a.elegido["zona"], 0) do
      {_, _, clave} -> {:ok, clave}
      nil -> {:error, "Falta decidir qué zona queda."}
    end
  end

  defp combinado(%{planes?: true} = a),
    do: Planes.combinado(a.planes, a.modo, a.elegido["opciones"])

  defp combinado(a) do
    with {:ok, zona} <- zona_final(a),
         {:ok, params} <- combinado(a, zona),
         do: {:ok, "mapa", params}
  end

  defp combinado(%{modo: "cruzar", criterios: []}, _zona), do: {:error, "No hay nada que cruzar."}
  defp combinado(%{modo: "cruzar"} = a, zona), do: {:ok, Combinar.cruzar(a.criterios, zona)}

  defp combinado(a, zona) do
    case Combinar.agregar(a.pa, a.pb, zona, a.elegido) do
      {:error, que} -> {:error, "Falta decidir: #{Combinar.nombre(que)}."}
      listo -> listo
    end
  end

  # --- Los dos mapas y lo que sale de ellos ---

  defp elegir(socket, id_a, id_b) do
    buscar = fn id -> Enum.find(socket.assigns.mapas, &(to_string(&1.id) == id)) end
    a = buscar.(id_a)
    b = if id_b != id_a, do: buscar.(id_b)
    planes? = Enum.any?([a, b], &(&1 != nil and Planes.de_logistica?(&1)))
    modos = planes? |> modos() |> Enum.map(&elem(&1, 0))
    modo = if socket.assigns.modo in modos, do: socket.assigns.modo, else: hd(modos)

    socket =
      assign(socket,
        a: a,
        b: b,
        error: nil,
        listo?: false,
        crea?: false,
        planes?: planes?,
        planes: nil,
        modo: modo
      )

    cond do
      is_nil(a) or is_nil(b) or not connected?(socket) ->
        socket

      planes? ->
        preparar_planes(socket, a, b)

      is_nil(socket.assigns.catalogo) ->
        assign(socket, error: "mapo_core no responde ahorita. Inténtalo en un momento.")

      true ->
        preparar(socket, a, b)
    end
  end

  defp preparar_planes(socket, a, b) do
    case Planes.preparar(a, b, socket.assigns.elegido["opciones"]) do
      {:ok, planes} ->
        crea? = socket.assigns.modo == "juntos" or match?({:ok, _}, planes.unido)
        assign(socket, planes: planes, listo?: true, crea?: crea?)

      {:error, motivo} ->
        assign(socket, error: motivo)
    end
  end

  defp preparar(socket, a, b) do
    catalogo = socket.assigns.catalogo
    {pa, pb} = {Combinar.en_mapa(a, catalogo), Combinar.en_mapa(b, catalogo)}

    case Enum.find([{a, pa}, {b, pb}], fn {_, p} -> is_nil(p) end) do
      {sin, _} ->
        assign(socket,
          error: "«#{sin.nombre}» es una respuesta del buscador que no tiene acetatos en el mapa."
        )

      nil ->
        criterios =
          Cruce.criterios(pa)
          |> Cruce.juntar(Cruce.criterios(pb))
          |> Enum.with_index()
          |> Enum.map(fn {c, i} ->
            if Cruce.con_lados?(c),
              do: Cruce.poner_lado(c, socket.assigns.lados[to_string(i)]),
              else: c
          end)

        socket
        |> zonas(pa, pb)
        |> assign(
          pa: pa,
          pb: pb,
          listo?: true,
          crea?: socket.assigns.modo == "agregar" or criterios != [],
          choques: Combinar.choques(pa, pb, catalogo),
          puestos: Enum.uniq(Combinar.puestos(pa) ++ Combinar.puestos(pb)),
          criterios: criterios,
          fuera: Enum.uniq(Combinar.sin_cruce(pa) ++ Combinar.sin_cruce(pb)),
          ocultas?: Enum.any?([pa, pb], &(&1["c_ocultas"] || &1["meta_ocultas"]))
        )
        |> revisar_tope()
    end
  end

  defp revisar_tope(%{assigns: %{modo: "cruzar", criterios: c}} = socket) do
    if length(c) > Cruce.max(),
      do:
        assign(socket,
          listo?: false,
          error:
            "Son #{length(c)} criterios y caben #{Cruce.max()}: apaga alguno en uno de los mapas y guárdalo."
        ),
      else: socket
  end

  defp revisar_tope(socket), do: socket

  # Las zonas posibles: `[{valor, texto, clave}]`, una sola si no hay que decidir.
  defp zonas(socket, pa, pb) do
    case Enum.uniq(Enum.reject([pa["zona"], pb["zona"]], &is_nil/1)) do
      [za, zb] ->
        {socket, [a, b]} = resolver(socket, [za, zb])
        juntas = a && b && Combinar.unir_zonas(a, b)

        assign(socket,
          zonas:
            [{"a", nombre_zona(a, za), za}, {"b", nombre_zona(b, zb), zb}] ++
              if(juntas,
                do: [{"juntas", "Las dos juntas#{aviso_estados(a, b)}", juntas}],
                else: []
              )
        )

      claves ->
        assign(socket, zonas: for(c <- claves, do: {"a", "", c}))
    end
  end

  defp nombre_zona(nil, clave), do: clave
  defp nombre_zona(zona, _clave), do: zona["nombre"]

  # Las zonas candidatas y algunas capas van dentro de un solo estado.
  defp aviso_estados(a, b) do
    if Enum.uniq(a["estados"] ++ b["estados"]) |> length() > 1,
      do: " (son de varios estados: las zonas candidatas y el censo por AGEB van en uno solo)",
      else: ""
  end

  # Una vez por clave: el formulario cambia a cada clic.
  defp resolver(socket, claves) do
    resueltas =
      Enum.reduce(claves, socket.assigns.resueltas, fn clave, ya ->
        Map.put_new_lazy(ya, clave, fn ->
          case ZonaSelector.resolver(clave) do
            {:ok, zona} -> zona
            _ -> nil
          end
        end)
      end)

    {assign(socket, resueltas: resueltas), Enum.map(claves, &resueltas[&1])}
  end
end
