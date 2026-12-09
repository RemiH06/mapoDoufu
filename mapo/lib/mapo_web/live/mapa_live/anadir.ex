defmodule MapoWeb.MapaLive.Anadir do
  @moduledoc """
  "Añadir capa" en la charola de /mapa (docs/producto/mapa-completo.md): el catálogo de
  `MapoWeb.Catalogo`, un renglón por acetato, peligro, evento y servicio, cada
  uno con su ícono y con lo que hay de él en la zona.

  Un acetato abre su cinta, como antes su pestaña. Un peligro se suma a los de
  Riesgos y un servicio reemplaza al de Servicios (el acetato pinta uno a la
  vez): los dos se ponen de una vez si hay zona; si no, su cinta queda lista.
  """

  use MapoWeb, :html

  import MapoWeb.Iconos, only: [icono: 1]
  import MapoWeb.MapaLive.Riesgos, only: [poner_riesgos: 2]
  import MapoWeb.MapaLive.Servicios, only: [poner_servicios: 2]

  alias Mapo.Limite
  alias MapoWeb.Catalogo
  alias MapoWeb.Cotejo
  alias MapoWeb.MapaLive.Cobertura
  alias MapoWeb.MapaLive.Mesa

  attr :elegida, :string, default: nil
  attr :cobertura, :map, default: nil
  attr :puestas, :list, required: true, doc: "los id de las capas que están en el plano"

  def cinta_anadir(assigns) do
    capas = Catalogo.capas()

    grupos =
      for {id, titulo} <- Catalogo.grupos(),
          de_grupo = Enum.filter(capas, &(&1.grupo == id)),
          de_grupo != [],
          do: {id, titulo, de_grupo}

    assigns = assign(assigns, grupos: grupos)

    ~H"""
    <section
      id="cinta-anadir"
      class="cinta pegado cinta-anadir"
      hidden={@elegida != "anadir"}
      aria-label="Añadir capa"
    >
      <button type="button" class="asa" data-asa aria-label="Cambiar el alto de la cinta"></button>
      <div class="cinta-titulo">
        <h2>Añadir capa</h2>
      </div>

      <p class="anadir-nota">
        Un acetato abre su cinta. Un peligro se suma a los de Riesgos; un servicio cambia el de Servicios.
        <.link navigate={~p"/datos?#{[ver: "capas"]}"}>De dónde sale cada capa</.link>
      </p>

      <div :for={{id, titulo, capas} <- @grupos} id={"anadir-grupo-#{id}"} class="anadir-grupo">
        <h3>{titulo}</h3>

        <ul>
          <li :for={c <- capas}>
            <button
              type="button"
              id={"anadir-#{c.id}"}
              class={["anadir-capa", estado(@cobertura, c) == :nada && "sin-dato"]}
              style={"--capa: var(--f-#{c.enfoque})"}
              phx-click="anadir"
              phx-value-capa={c.id}
              aria-pressed={to_string(c.id in @puestas)}
            >
              <span class="anadir-icono" aria-hidden="true"><.icono nombre={c.icono} /></span>
              <b>{c.nombre}</b>
              <em>{rotulo(c.id in @puestas, estado(@cobertura, c))}</em>
            </button>
          </li>
        </ul>
      </div>
    </section>
    """
  end

  defp estado(cobertura, %{grupo: "acetatos", id: id}), do: Cobertura.estado(cobertura, id)
  defp estado(cobertura, capa), do: Cobertura.estado_de_fuentes(cobertura, capa.fuentes)

  defp rotulo(true, _), do: "en el plano"
  defp rotulo(_, :nada), do: "sin dato aquí"
  defp rotulo(_, :parte), do: "en parte"
  defp rotulo(_, _), do: nil

  @doc "Los id del catálogo que están en el plano: acetatos, peligros y el servicio."
  def puestas(assigns) do
    acetatos = for id <- Map.keys(Mesa.capas()), Mesa.activa?(assigns, id), do: id

    peligros =
      if assigns.riesgos_meta,
        do: for(c <- assigns.riesgos_form.params["peligros"], do: "peligro-" <> c),
        else: []

    servicio =
      if assigns.servicios_meta,
        do: ["servicio-" <> assigns.servicios_meta["servicio"]],
        else: []

    acetatos ++ peligros ++ servicio
  end

  @doc """
  "Añadir capa" con la capa `id`: un acetato abre su cinta con `abrir`; un
  peligro o un servicio, además, se pone antes (pide datos a mapo_core: sin
  cuenta, cuenta contra el tope de consultas). Un id fuera del catálogo no hace
  nada.
  """
  def anadir(socket, id, abrir) do
    case que_hacer(id) do
      {:abrir, acetato} ->
        abrir.(socket, acetato)

      {:poner, poner, acetato} ->
        a = socket.assigns

        if a.cuenta? or Limite.consulta_anonima?(a.ip),
          do: socket |> poner.() |> abrir.(acetato),
          else: Phoenix.LiveView.put_flash(socket, :error, Limite.aviso_anonimo())

      nil ->
        socket
    end
  end

  defp que_hacer("peligro-" <> clave) do
    if Cotejo.dibujable?(clave), do: {:poner, &poner_peligro(&1, clave), "riesgos"}
  end

  defp que_hacer("servicio-" <> clave) do
    if Enum.any?(Cotejo.servicios("pie"), &(elem(&1, 0) == clave)),
      do: {:poner, &poner_servicio(&1, clave), "servicios"}
  end

  defp que_hacer(id), do: if(Map.has_key?(Mesa.capas(), id), do: {:abrir, id})

  defp poner_peligro(socket, clave) do
    a = socket.assigns
    form = a.riesgos_form.params
    antes = if a.riesgos_meta, do: form["peligros"], else: []

    if clave in antes,
      do: socket,
      else: poner_riesgos(socket, Map.put(form, "peligros", antes ++ [clave]))
  end

  # El modo sigue el que estaba, salvo que el servicio solo se calcule a pie.
  defp poner_servicio(socket, clave) do
    form = socket.assigns.servicios_form.params
    en_auto = Enum.any?(Cotejo.servicios("auto"), &(elem(&1, 0) == clave))
    modo = if en_auto, do: form["modo"], else: "pie"

    if socket.assigns.servicios_meta && socket.assigns.servicios_meta["servicio"] == clave,
      do: socket,
      else: poner_servicios(socket, %{form | "servicio" => clave, "modo" => modo})
  end
end
