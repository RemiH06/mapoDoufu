defmodule MapoWeb.MapaLive.Municipios do
  @moduledoc """
  Los municipios de la matriz de Riesgos o de Servicios, ligados al plano
  (docs/producto/tablas.md): elegir uno lo contorna, ocultarlo lo quita de la
  matriz y lo tapa en el plano. Sirve a la tabla que esté abierta (hay una a la
  vez) y guarda su estado en ella, en `ligada`. Las zonas fijas no entran: son de
  fuera y tienen su propio "Quitar".

  En el enlace, `ocultos` con claves de municipio. El dibujo está en
  `assets/js/municipios_plano.js`, con los límites que la tabla ya mandó.
  """

  use MapoWeb, :html

  import Phoenix.LiveView, only: [push_event: 3]
  import MapoWeb.MapaLive.Url, only: [sincronizar_url: 1]
  import MapoWeb.TablaLigadaPartes

  alias MapoWeb.TablaLigada

  # La tabla abierta: su assign, su estado y sus municipios (ninguno si es uno solo).
  defp abierta(%{riesgos_tabla: %{} = t}), do: {:riesgos_tabla, t, varios(t.resultado)}

  defp abierta(%{servicios_tabla: %{} = t} = a),
    do: {:servicios_tabla, t, varios(a.servicios_meta)}

  defp abierta(_a), do: nil

  defp varios(%{"zona" => %{"municipios" => [_, _ | _] = municipios}}), do: municipios
  defp varios(_resultado), do: []

  @doc "Con lo que contestó mapo_core: lo que no es de la zona se olvida."
  def recibir(socket) do
    {cual, t, municipios} = abierta(socket.assigns)
    ligada = TablaLigada.limitar(t.ligada, Enum.map(municipios, & &1["cvegeo"]))
    socket |> assign([{cual, %{t | ligada: ligada}}]) |> pintar()
  end

  @doc "Le dice al plano qué contornar y qué tapar; sin tabla abierta, nada."
  def pintar(socket, enfocar \\ nil) do
    case abierta(socket.assigns) do
      {cual, t, [_ | _] = municipios} ->
        push_event(
          socket,
          "municipios_tabla",
          Map.merge(TablaLigada.para_plano(t.ligada), %{
            activa: true,
            tipo: if(cual == :riesgos_tabla, do: "riesgos", else: "servicios"),
            claves: Enum.map(municipios, & &1["cvegeo"]),
            # Solo la matriz tiene renglones que elegir.
            elegible: matriz?(t),
            enfocar: enfocar
          })
        )

      _ ->
        push_event(socket, "municipios_tabla", %{activa: false})
    end
  end

  # Con varios municipios, la matriz es la de omisión.
  defp matriz?(t), do: t.vista in [nil, "matriz"]

  def evento("muni_" <> accion, params, socket) do
    with {cual, t, [_ | _] = municipios} <- abierta(socket.assigns),
         claves = Enum.map(municipios, & &1["cvegeo"]),
         true <- accion != "elegir" or params["clave"] in claves do
      listadas = Enum.reject(claves, &(&1 in t.ligada.ocultas))
      {ligada, nueva} = TablaLigada.aplicar(t.ligada, accion, params, listadas)
      plano? = params["plano"] == true

      {:noreply,
       socket
       |> assign([{cual, %{t | ligada: ligada}}])
       |> pintar(if(plano?, do: nil, else: nueva))
       |> then(
         &if(plano? and nueva != nil,
           do: push_event(&1, "a_la_vista", %{id: "matriz-#{nueva}"}),
           else: &1
         )
       )
       |> sincronizar_url()}
    else
      _ -> {:noreply, socket}
    end
  end

  # --- El enlace ---

  @doc "Lo elegido y lo oculto de la tabla abierta, o nil."
  def ligada(a) do
    case abierta(a) do
      {_cual, t, _municipios} -> t.ligada
      nil -> nil
    end
  end

  def a_url(a) do
    guardados = a.mapa_abierto && a.mapa_abierto.params["ocultos"]
    ligada = ligada(a)
    ligada && TablaLigada.a_enlace(ligada, guardados)
  end

  def de_url(socket, params) do
    mapa = socket.assigns.mapa_abierto
    guardados = mapa && mapa.params["ocultos"]
    TablaLigada.nueva(TablaLigada.de_enlace(params["ocultos"], guardados, ~r/\A\d{5}\z/))
  end

  # --- Arriba de la matriz ---

  attr :tabla, :map, required: true, doc: "la de Riesgos o la de Servicios"
  attr :resultado, :map, required: true

  def barra(assigns) do
    municipios = varios(assigns.resultado)
    ligada = assigns.tabla.ligada

    ocultos =
      for m <- municipios, m["cvegeo"] in ligada.ocultas do
        %{clave: m["cvegeo"], nombre: m["nombre"] || m["cvegeo"], cifra: m["poblacion"]}
      end

    assigns =
      assign(assigns,
        municipios: length(municipios),
        ligada: ligada,
        matriz?: matriz?(assigns.tabla),
        ocultos: ocultos
      )

    ~H"""
    <div :if={@municipios > 0} class="tabla-municipios">
      <p
        id="municipios-cuenta"
        class="tabla-cuenta"
        tabindex="-1"
        role="status"
        data-lamina-nota={@ocultos != []}
      >
        {@municipios} municipios{if @ocultos != [],
          do: ", #{cuantas(length(@ocultos), "o")}. Las cifras de toda la zona los incluyen"}.
      </p>
      <.acciones
        :if={@matriz? and length(@ocultos) < @municipios}
        id="municipios"
        evento="muni_"
        tabla={@ligada}
        pista="Marca un municipio o tócalo en el plano."
      />
      <.ocultas id="municipios" evento="muni_" tabla={@ligada} filas={@ocultos} />
    </div>
    """
  end
end
