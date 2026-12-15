defmodule MapoWeb.GuardarMapa do
  @moduledoc """
  "Guardar en mapa" (docs/producto/mapas-guardados.md): un papel que se abre con
  cualquier `<.boton_guardar />` de la vista y guarda sus parámetros con un
  nombre. Nada se guarda solo: "Guardar los cambios" reescribe el mapa abierto y
  "Guardar copia" hace otro.

  La vista lo engancha con `montar/2`: desde ahí `@mapa_abierto` es el mapa de
  `?mapa=ID` (si la cuenta lo puede ver) y, al guardar, se llama a `escribir`
  para que el enlace lo lleve.
  """

  use MapoWeb, :live_component

  import MapoWeb.Cifras, only: [fecha: 1]

  alias Mapo.Mapas
  alias Mapo.Mapas.{Mapa, Versiones}
  alias Mapo.Teams
  alias MapoWeb.Mapas.{Ligado, Seguir}
  alias MapoWeb.TablaLigada
  alias MapoWeb.ZonaSelector

  # Los parámetros de lo oculto, uno por tabla ligada (docs/producto/tablas.md).
  @de_ocultas ~w(ocultas c_ocultas meta_ocultas ocultos)

  # --- La vista ---

  def montar(socket, escribir) do
    socket
    |> assign(mapa_abierto: nil)
    |> attach_hook(:mapa_abierto, :handle_params, &abrir/3)
    |> attach_hook(:mapa_guardado, :handle_info, fn
      {:mapa_guardado, mapa}, socket ->
        {:halt, socket |> assign(mapa_abierto: mapa) |> escribir.()}

      _mensaje, socket ->
        {:cont, socket}
    end)
  end

  defp abrir(%{"mapa" => id}, _uri, socket) do
    %{mapa_abierto: abierto, current_scope: scope} = socket.assigns

    cond do
      abierto && to_string(abierto.id) == id ->
        {:cont, socket}

      mapa = Mapas.obtener(scope, id) ->
        aviso = Ligado.aviso(scope, mapa)
        socket = if aviso, do: put_flash(socket, :info, aviso), else: socket
        {:cont, assign(socket, mapa_abierto: mapa)}

      true ->
        {:cont,
         socket
         |> assign(mapa_abierto: nil)
         |> put_flash(:error, "Ese mapa guardado ya no existe o no es de tus equipos.")}
    end
  end

  defp abrir(_params, _uri, socket), do: {:cont, assign(socket, mapa_abierto: nil)}

  @doc """
  El enlace que abre un mapa guardado. Lo oculto que no cabe en el enlace va como
  `ocultas=mapa`, con el parámetro de su tabla: la vista lo lee del mapa.
  """
  # Los planes de logística juntos van completos en el mapa: no caben en un enlace.
  def ruta(%Mapa{vista: "logistica/juntos"} = m), do: "/logistica/juntos?mapa=#{m.id}"

  def ruta(%Mapa{} = m) do
    params =
      Map.new(m.params, fn {k, texto} ->
        if k in @de_ocultas and not TablaLigada.en_enlace?(String.split(texto, ",")),
          do: {k, "mapa"},
          else: {k, texto}
      end)

    "/#{m.vista}?" <> ZonaSelector.query(Enum.sort(params) ++ [mapa: m.id])
  end

  @doc "El enlace sin lo que solo abre quien tiene el mapa, para citar."
  def ruta_publica(ruta),
    do: String.replace(ruta, ~r/&(mapa=\d+|((c_|meta_)?ocultas|ocultos)=mapa)/, "")

  attr :class, :string, default: "enlace"
  attr :rest, :global

  def boton_guardar(assigns) do
    ~H"""
    <button type="button" class={@class} popovertarget="guardar-mapa" {@rest}>
      Guardar en mapa
    </button>
    """
  end

  # --- El papel ---

  attr :vista, :string, required: true
  attr :params, :list, required: true
  attr :scope, :map, required: true
  attr :mapa, :any, default: nil
  attr :sugerido, :string, default: ""
  attr :nota, :string, default: nil

  def guardar(assigns) do
    ~H"""
    <.live_component
      module={__MODULE__}
      id="guardar"
      vista={@vista}
      params={@params}
      scope={@scope}
      mapa={@mapa}
      sugerido={@sugerido}
      nota={@nota}
    />
    """
  end

  @impl true
  def mount(socket),
    do: {:ok, assign(socket, error: nil, cambios: [], mapa: nil, equipos: nil, original: nil)}

  @impl true
  def update(assigns, socket) do
    antes = socket.assigns.mapa
    params = normalizar(assigns.params)
    mapa = assigns.mapa

    socket =
      socket
      |> assign(assigns)
      |> assign(
        params: params,
        mio?: mapa != nil and Mapas.mio?(assigns.scope, mapa),
        igual?:
          mapa != nil and mapa.vista == assigns.vista and
            sin_cinta(mapa.params) == sin_cinta(params)
      )
      |> assign_new(:equipos_cuenta, fn -> Teams.list_teams(assigns.scope) end)

    {:ok,
     if(mapa && (antes == nil or antes.id != mapa.id),
       do: socket |> assign(original: Seguir.original(assigns.scope, mapa)) |> revisar(),
       else: socket
     )}
  end

  # ¿Se recargó alguna fuente desde que se guardó? Aparte, para no detener la vista.
  defp revisar(%{assigns: %{mapa: mapa}} = socket) do
    socket = assign(socket, cambios: [])

    if connected?(socket),
      do:
        start_async(socket, :versiones, fn ->
          {mapa.id, Versiones.cambios(mapa.versiones, Versiones.de(mapa.vista, mapa.params))}
        end),
      else: socket
  end

  @impl true
  def handle_async(:versiones, {:ok, {id, cambios}}, %{assigns: %{mapa: %{id: id}}} = socket),
    do: {:noreply, assign(socket, cambios: cambios)}

  def handle_async(:versiones, _tarde, socket), do: {:noreply, socket}

  # Abrir otra cinta en /mapa no es un cambio por guardar.
  defp sin_cinta(params), do: Map.delete(params, "ver")

  defp normalizar(params) do
    for {k, v} <- params, to_string(k) != "mapa", into: %{}, do: {to_string(k), to_string(v)}
  end

  @impl true
  def handle_event("guardar", %{"mapa" => %{"nombre" => nombre} = campos}, socket) do
    a = socket.assigns

    attrs = %{
      "nombre" => nombre,
      "team_id" => campos["team_id"],
      "vista" => a.vista,
      "params" => a.params,
      "versiones" => Versiones.de(a.vista, a.params),
      "origenes" => if(a.mapa, do: [Mapas.origen(a.mapa)], else: [])
    }

    listo(socket, Mapas.crear(a.scope, attrs))
  end

  def handle_event("guardar_cambios", _params, %{assigns: %{mapa: %Mapa{}} = a} = socket) do
    listo(
      socket,
      Mapas.actualizar(a.scope, a.mapa, %{
        "params" => a.params,
        "versiones" => Versiones.de(a.vista, a.params)
      })
    )
  end

  def handle_event("traer", _params, %{assigns: %{mapa: %Mapa{}, igual?: true} = a} = socket),
    do: reabrir(socket, Seguir.traer(a.scope, a.mapa.id), "Listo: trae lo último del original.")

  def handle_event(
        "volver",
        %{"parte" => parte},
        %{assigns: %{mapa: %Mapa{}, igual?: true} = a} = socket
      ) do
    aviso = "#{Seguir.nombre(parte)}: otra vez como en el original."
    reabrir(socket, Seguir.volver(a.scope, a.mapa.id, parte), aviso)
  end

  def handle_event("dejar_de_seguir", _params, %{assigns: %{mapa: %Mapa{}} = a} = socket),
    do: listo(socket, Mapas.dejar_de_seguir(a.scope, a.mapa))

  def handle_event(_evento, _params, socket), do: {:noreply, socket}

  # La vista se arma desde su enlace: con otros parámetros, se abre otra vez.
  defp reabrir(socket, {:ok, mapa}, aviso),
    do: {:noreply, socket |> put_flash(:info, aviso) |> push_navigate(to: ruta(mapa))}

  defp reabrir(socket, {:error, mensaje}, _aviso), do: {:noreply, assign(socket, error: mensaje)}

  defp listo(socket, {:ok, mapa}) do
    send(self(), {:mapa_guardado, mapa})
    {:noreply, assign(socket, error: nil, cambios: [])}
  end

  defp listo(socket, {:error, mensaje}), do: {:noreply, assign(socket, error: mensaje)}

  defp falta("buscador"), do: "resuelve una pregunta primero."
  defp falta("logistica"), do: "pon una parada primero."
  defp falta(_mapa), do: "pon una zona o un acetato primero."

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <div
        id="guardar-mapa"
        popover
        class="guardar-mapa pegado"
        role="dialog"
        aria-labelledby="guardar-titulo"
      >
        <h2 id="guardar-titulo">Guardar en mapa</h2>

        <p :if={@params == %{}} class="leyenda">
          Todavía no hay nada que guardar: {falta(@vista)}
        </p>

        <div :if={@mapa} id="guardar-abierto" class="guardar-abierto">
          <p role="status">
            <b>{@mapa.nombre}</b>
            · {cond do
              not @igual? -> "con cambios sin guardar"
              true -> "guardado el #{fecha(@mapa.updated_at)}"
            end}
          </p>
          <p :if={@cambios != []} class="aviso">
            Se recargó desde que lo guardaste: {Enum.map_join(@cambios, ", ", fn {n, antes, ahora} ->
              "#{n} (#{antes} → #{ahora})"
            end)}. Las cifras pueden ser otras.
          </p>
          <button
            :if={@mio?}
            type="button"
            class="boton primario"
            phx-click="guardar_cambios"
            phx-target={@myself}
            disabled={@igual? and @cambios == []}
          >
            Guardar los cambios
          </button>
          <p :if={not @mio?} class="leyenda">
            Es de {@mapa.user.email}. Para cambiarlo, guarda una copia.
          </p>
          <Ligado.ligado
            :if={@mio? and @mapa.sigue != nil}
            mapa={%{@mapa | params: @params}}
            original={@original}
            guardado?={@igual?}
            target={@myself}
          />
          <p :if={Seguir.se_sigue?(@mapa)} class="leyenda">
            <.link navigate={~p"/mapas/#{@mapa.id}/seguir"}>Hacer un mapa que siga a este</.link>
          </p>
        </div>

        <.form
          :if={@params != %{}}
          for={%{}}
          as={:mapa}
          id="guardar_mapa_form"
          phx-submit="guardar"
          phx-target={@myself}
        >
          <label>
            <span class="etiqueta">{if @mapa, do: "Nombre de la copia", else: "Nombre"}</span>
            <input
              type="text"
              name="mapa[nombre]"
              value={if @mapa, do: "#{@mapa.nombre} (copia)", else: @sugerido}
              maxlength="120"
              required
              autocomplete="off"
              class="campo"
            />
          </label>
          <label :if={@equipos_cuenta != []}>
            <span class="etiqueta">Quién lo ve</span>
            <select name="mapa[team_id]" class="campo">
              <option value="">Solo tú</option>
              <option :for={t <- @equipos_cuenta} value={t.id}>También {t.name}</option>
            </select>
          </label>
          <button class={["boton", !@mapa && "primario"]} phx-disable-with="Guardando...">
            {if @mapa, do: "Guardar copia", else: "Guardar"}
          </button>
        </.form>

        <p :if={@error} class="aviso" role="alert">{@error}</p>
        <p :if={@nota} class="leyenda">{@nota}</p>
        <p class="leyenda">
          Guarda lo que pusiste, no las cifras: al abrirlo se calcula con los datos del día.
          <.link navigate={~p"/mapas"}>Tus mapas guardados</.link>
        </p>
      </div>
    </div>
    """
  end
end
