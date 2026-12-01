defmodule MapoWeb.RiesgosLive.Index do
  @moduledoc """
  Vista de riesgos: se elige una zona (con el selector común: estado,
  municipios, metrópoli, colonia, CP o un dibujo; o un círculo en el plano) y
  se ve cada peligro por separado, con su fuente, fecha, nivel y método, y
  cuánta gente vive dentro de la zona y cerca de cada uno. Nunca un índice ni
  "expuesta". El cálculo vive en `mapo_core/riesgos.py`; ver
  docs/producto/vista-riesgos.md y docs/producto/zona.md.
  """

  use MapoWeb, :live_view

  import MapoWeb.Cifras
  import MapoWeb.RiesgosLive.Resultado

  alias Mapo.Limite
  alias Mapo.MapoCore
  alias MapoWeb.Cita
  alias MapoWeb.Cotejo
  alias MapoWeb.ZonaSelector

  # Un municipio grande cruza millones de focos y miles de polígonos.
  @max_consultas 60
  @ventana 3600
  @cercas [
    {"250 m", "250"},
    {"500 m", "500"},
    {"1 km", "1000"},
    {"2 km", "2000"},
    {"5 km", "5000"}
  ]
  @cercas_validas Enum.map(@cercas, &elem(&1, 1))
  @vistas ~w(lista matriz mapas)
  # Zonas que se dejan fijas en la matriz para comparar con la siguiente.
  @max_fijas 4
  # Entre las claves de las fijas en la URL: las de un dibujo ya usan `;` y `,`.
  @sep_fijas "~"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} seccion="riesgos" full_width?={true}>
      <:membrete><span class="mano">Riesgos ambientales de una zona</span></:membrete>

      <div
        id="riesgos-map"
        phx-hook="RiesgosMapa"
        phx-update="ignore"
        data-peligros={Cotejo.plano_json()}
        class="plano-gl flex-1 min-h-0 w-full"
        role="region"
        aria-label="Plano de la zona"
      >
      </div>

      <section
        id="hoja"
        class={[
          "hoja pegado riesgos cotejo-peligros",
          @plegada && "plegada",
          @resultado && @vista != "lista" && "ancha"
        ]}
        data-piel="laboral"
        aria-labelledby="t-hoja"
      >
        <div class="hoja-cab">
          <h1 id="t-hoja">
            {if @resultado, do: "Riesgos de #{lugar(@resultado)}", else: "Riesgos de la zona"}
          </h1>

          <button :if={@resultado} type="button" id="abrir-lamina" class="chico" data-abrir-lamina>
            Descargar
          </button>
          <button
            type="button"
            class="chico plegar"
            phx-click="plegar"
            aria-expanded={to_string(!@plegada)}
          >
            {if @plegada, do: "Ver la hoja", else: "Plegar"}
          </button>
          <span :if={@resultado} class="tipo">{cifra(@resultado["zona"]["km2"], 1)} km²</span>
        </div>

        <div class="riesgos-cuerpo">
          <p :if={is_nil(@resultado)} class="pista">
            Cada peligro por separado, sin índice. Cercanía no dice causa.
          </p>

          <div :if={@resultado} class="cotejo-barra">
            <Cotejo.vistas vista={@vista} />
            <div class="cotejo-acciones">
              <button
                type="button"
                id="ajustar"
                class="enlace"
                phx-click="ajustar"
                aria-expanded={to_string(@ajustes?)}
                aria-controls="ajustes"
              >
                {if @ajustes?, do: "Cerrar", else: "Cambiar la zona"}
              </button>
              <.link id="abrir-mapa" class="enlace" navigate={ruta_mapa(@consultada, @peligro)}>
                Abrir en el mapa
              </.link>
              <.link
                id="abrir-perfil"
                class="enlace"
                navigate={"/perfil?" <> ZonaSelector.query(zona: @consultada[:zona])}
              >
                Su perfil
              </.link>
            </div>
          </div>

          <div id="ajustes" hidden={@resultado && !@ajustes?}>
            <div class="riesgos-modo" role="group" aria-label="Cómo elegir la zona">
              <button
                :for={
                  {texto, modo} <- [
                    {"Buscar una zona", "zona"},
                    {"Un círculo en el plano", "circulo"}
                  ]
                }
                type="button"
                id={"modo-#{modo}"}
                class="chico"
                phx-click="modo"
                phx-value-modo={modo}
                aria-pressed={to_string(@modo == modo)}
              >
                {texto}
              </button>
            </div>

            <.live_component
              :if={@modo == "zona"}
              module={ZonaSelector}
              id="zona"
              zona={@zona}
              scope={@current_scope}
            />
          </div>

          <.form
            for={@form}
            id="riesgos_form"
            class={@resultado && !@ajustes? && "en-linea"}
            phx-change="cambiar"
            phx-submit="consultar"
          >
            <%= if @modo == "circulo" do %>
              <div hidden={@resultado && !@ajustes?}>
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

            <.input
              field={@form[:cerca_m]}
              type="select"
              label="Contar como cerca"
              options={@cercas}
            />
            <div class="botones" hidden={@resultado && !@ajustes?}>
              <.button variant="primary" phx-disable-with="Consultando..." disabled={@consultando}>
                {if @consultando, do: "Consultando...", else: "Consultar la zona"}
              </.button>
            </div>
          </.form>

          <p :if={@consultando} class="secundario" role="status">Consultando la zona...</p>

          <p :if={@error} class="aviso" role="alert">{@error}</p>

          <.resultado
            :if={@resultado}
            resultado={@resultado}
            vista={@vista}
            peligro={@peligro}
            fijas={@fijas}
            max_fijas={@max_fijas}
            fijas_pendientes={@fijas_pendientes}
            citando={@citando}
            citas={@citas}
            cita_enlace={@cita_enlace}
          />
        </div>
      </section>

      <MapoWeb.Descarga.dialogo
        plano="riesgos-map"
        titulo_datos="Capas"
        ayuda_datos="La zona y cada peligro consultado, aunque esté apagado en el plano, tal como se dibujó: cada uno con su fuente, sin combinar."
        vacio="Consulta una zona primero."
      />
    </Layouts.app>
    """
  end

  # Varios municipios se comparan; uno solo se lee en lista.
  defp vista_inicial(nil), do: nil
  defp vista_inicial(resultado), do: if(varios?(resultado), do: "matriz", else: "lista")

  # Con un peligro elegido, el acetato de /mapa abre con él; si no, con los de puntos.
  defp ruta_mapa(consultada, peligro) do
    claves =
      if Cotejo.dibujable?(peligro),
        do: peligro,
        else: "agua_superficial,agua_subterranea,descargas,retc,fuego"

    ~p"/mapa" <>
      "?" <>
      ZonaSelector.query(
        zona: consultada[:zona],
        riesgos: claves,
        cerca: consultada[:cerca],
        ver: "riesgos"
      )
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Riesgos",
       cercas: @cercas,
       modo: "zona",
       zona: nil,
       punto: nil,
       resultado: nil,
       error: nil,
       consultando: false,
       plegada: false,
       vista: nil,
       peligro: nil,
       ajustes?: false,
       fijas: [],
       # Las fijas de un enlace (`fijas=`), en su orden, mientras se consultan.
       fijas_url: [],
       fijas_pendientes: [],
       max_fijas: @max_fijas,
       form: formulario(%{}),
       consultada: nil,
       pedida: nil,
       nombre_pedido: nil,
       citando: nil,
       citas: [],
       cita_enlace: nil
     )}
  end

  # Enlace permanente: la zona y la cercanía de la última consulta. Al abrirlo
  # se consulta igual que con el botón (con el mismo límite por hora). Cada
  # valor pasa por la misma validación que el formulario; uno raro deja la
  # hoja vacía, sin error. Los enlaces de antes de la 29b (`modo=municipio`
  # con `ent` y `mun`, o `modo=circulo` con `lat`, `lon` y `radio`) se leen
  # como su clave de zona: ya hay citas con ellos.
  @impl true
  def handle_params(params, _uri, socket) do
    cond do
      not connected?(socket) or not is_nil(socket.assigns.consultada) -> {:noreply, socket}
      params != %{} -> {:noreply, consultar_de_url(socket, params)}
      # Sin zona en el enlace, la que guardó quien abre (sin consultar sola).
      true -> {:noreply, ZonaSelector.con_zona_inicial(socket)}
    end
  end

  defp consultar_de_url(socket, params) do
    cerca = params["cerca"] || "1000"

    socket =
      assign(socket,
        vista: if(params["vista"] in @vistas, do: params["vista"]),
        peligro: if(is_binary(params["peligro"]), do: params["peligro"])
      )

    case clave_de_url(params) do
      {:circulo, lon, lat, km} ->
        form = %{"radio_km" => km, "cerca_m" => cerca}

        socket
        |> assign(modo: "circulo", punto: %{lat: lat, lon: lon}, form: formulario(form))
        |> previa()
        |> consultar(form)

      {:zona, clave} ->
        with {:ok, _} <- cerca(cerca), {:ok, zona} <- ZonaSelector.resolver(clave) do
          socket
          |> assign(zona: zona, form: formulario(%{"cerca_m" => cerca}))
          |> push_event("zona_elegida", %{geojson: zona["geojson"]})
          |> consultar(%{"cerca_m" => cerca})
        else
          _ -> socket
        end

      nil ->
        socket
    end
    |> pedir_fijas(params["fijas"], cerca)
  end

  # Las zonas fijas de un enlace se consultan al abrirlo, junto con la principal,
  # y cuentan contra el mismo límite por cuenta. Llegan en el orden del enlace.
  defp pedir_fijas(socket, texto, cerca) when is_binary(texto) do
    with {:ok, metros} <- cerca(cerca),
         claves = texto |> String.split(@sep_fijas, trim: true) |> Enum.uniq(),
         [_ | _] = claves <- Enum.take(claves, @max_fijas) do
      Enum.reduce(claves, assign(socket, fijas_url: claves), fn clave, s ->
        case limite(s) do
          :ok ->
            s
            |> update(:fijas_pendientes, &(&1 ++ [clave]))
            |> start_async({:fija, clave}, fn ->
              {ZonaSelector.resolver(clave), MapoCore.riesgos_zona(clave, metros)}
            end)

          {:error, _} ->
            s
        end
      end)
    else
      _ -> socket
    end
  end

  defp pedir_fijas(socket, _texto, _cerca), do: socket

  # Las que ya llegaron y las que siguen en camino, en el orden del enlace (las
  # fijadas aquí, al final): el enlace no pierde ninguna ni las revuelve.
  defp claves_fijas(a) do
    (Enum.map(a.fijas, & &1.fija) ++ a.fijas_pendientes)
    |> Enum.uniq()
    |> Enum.sort_by(&(Enum.find_index(a.fijas_url, fn c -> c == &1 end) || length(a.fijas_url)))
  end

  defp clave_de_url(%{"zona" => "cir:" <> resto}) do
    with [lon, lat, radio] <- String.split(resto, ","),
         {lon, ""} <- Float.parse(lon),
         {lat, ""} <- Float.parse(lat),
         {radio, ""} <- Float.parse(radio) do
      {:circulo, lon, lat, to_string(radio / 1000)}
    else
      _ -> nil
    end
  end

  defp clave_de_url(%{"zona" => clave}) when is_binary(clave), do: {:zona, clave}

  defp clave_de_url(%{"modo" => "circulo"} = params) do
    with {lat, ""} <- Float.parse(params["lat"] || ""),
         {lon, ""} <- Float.parse(params["lon"] || "") do
      {:circulo, lon, lat, params["radio"] || ""}
    else
      _ -> nil
    end
  end

  defp clave_de_url(%{"ent" => ent, "mun" => mun}) when is_binary(ent) and is_binary(mun) do
    if String.match?(ent, ~r/^\d{2}$/) and String.match?(mun, ~r/^\d{3}$/),
      do: {:zona, "mun:#{ent}#{mun}"},
      else: nil
  end

  defp clave_de_url(_params), do: nil

  # La vista solo va si no es la que saldría sola, y el peligro si hay uno abierto.
  defp ruta_riesgos(a) do
    extra =
      Enum.filter(
        [
          vista: a.vista != vista_inicial(a.resultado) && a.vista,
          peligro: a.peligro,
          fijas: claves_fijas(a) != [] && Enum.join(claves_fijas(a), @sep_fijas)
        ],
        fn {_k, v} -> v end
      )

    ~p"/riesgos" <> "?" <> ZonaSelector.query(a.consultada ++ extra)
  end

  defp formulario(params) do
    base = %{"radio_km" => "2", "cerca_m" => "1000"}
    to_form(Map.merge(base, Map.take(params, Map.keys(base))), as: "riesgos")
  end

  @impl true
  def handle_info({:zona_elegida, zona}, socket) do
    socket = assign(socket, zona: zona, modo: "zona")
    {:noreply, consultar(socket, socket.assigns.form.params)}
  end

  @impl true
  def handle_event("cambiar", %{"riesgos" => params}, socket) do
    socket = assign(socket, form: formulario(params))
    a = socket.assigns

    # Con la zona ya consultada, otra cercanía vuelve a consultar sola.
    if a.consultada && !a.consultando && !a.ajustes? && params["cerca_m"] in @cercas_validas &&
         String.to_integer(params["cerca_m"]) != a.consultada[:cerca],
       do: {:noreply, consultar(socket, params)},
       else: {:noreply, previa(socket)}
  end

  def handle_event("ajustar", _params, socket),
    do: {:noreply, assign(socket, ajustes?: !socket.assigns.ajustes?)}

  def handle_event("vista", %{"vista" => vista}, socket) when vista in @vistas do
    if socket.assigns.resultado,
      do: {:noreply, socket |> assign(vista: vista) |> escribir_url()},
      else: {:noreply, socket}
  end

  # Elegir un peligro lo deja solo en el plano; elegirlo otra vez los regresa todos.
  def handle_event("ver", %{"clave" => clave}, socket) when is_binary(clave) do
    a = socket.assigns

    if a.resultado && (clave == "poblacion" or bloque(a.resultado, clave)) do
      peligro = if a.peligro != clave, do: clave

      {:noreply,
       socket
       |> assign(peligro: peligro, citando: nil)
       |> push_event("solo", %{clave: solo(peligro)})
       |> escribir_url()}
    else
      {:noreply, socket}
    end
  end

  def handle_event("fijar", _params, %{assigns: a} = socket) do
    if a.resultado && not fija?(a.fijas, a.resultado) && length(a.fijas) < @max_fijas do
      clave = a.resultado["zona"]["clave"]

      fija =
        Map.merge(fila_zona(a.resultado), %{
          id: "fija-#{:erlang.phash2(clave)}",
          nota: "fija",
          fija: clave
        })

      {:noreply, socket |> assign(fijas: a.fijas ++ [fija], ajustes?: true) |> escribir_url()}
    else
      {:noreply, socket}
    end
  end

  def handle_event("soltar", %{"clave" => clave}, socket) do
    {:noreply,
     socket
     |> assign(fijas: Enum.reject(socket.assigns.fijas, &(&1.fija == clave)))
     |> escribir_url()}
  end

  def handle_event("modo", %{"modo" => modo}, socket) when modo in ~w(zona circulo) do
    {:noreply, socket |> assign(modo: modo, error: nil) |> previa()}
  end

  def handle_event("punto", %{"lat" => lat, "lon" => lon}, socket)
      when is_number(lat) and is_number(lon) do
    {:noreply, socket |> assign(punto: %{lat: lat, lon: lon}, modo: "circulo") |> previa()}
  end

  def handle_event("punto", _params, socket), do: {:noreply, socket}

  def handle_event("plegar", _params, socket),
    do: {:noreply, assign(socket, plegada: !socket.assigns.plegada)}

  def handle_event("consultar", _params, %{assigns: %{consultando: true}} = socket),
    do: {:noreply, socket}

  def handle_event("consultar", %{"riesgos" => params}, socket) do
    {:noreply, consultar(socket, params)}
  end

  # Lo que "Descargar" (assets/js/lamina.js) no sabe del plano: el lugar, las
  # fuentes de cada peligro con su versión y las notas de método.
  def handle_event("lamina", _params, %{assigns: %{resultado: nil}} = socket),
    do: {:reply, %{lugar: "Riesgos de la zona", fecha: Cita.fecha_larga(Cita.hoy())}, socket}

  def handle_event("lamina", _params, socket) do
    a = socket.assigns
    r = a.resultado
    enlace = Cita.enlace(ruta_riesgos(a))

    por_capa =
      for b <- r["bloques"], Cotejo.fuente_peligro(b["clave"]), into: %{} do
        {b["clave"],
         r |> citas(b["clave"], enlace) |> Enum.reject(&is_nil/1) |> Enum.map(& &1.corta)}
      end

    abierto = bloque(r, a.peligro)

    {:reply,
     %{
       lugar: "Riesgos de #{lugar(r)}",
       fecha: Cita.fecha_larga(Cita.hoy()),
       enlace: enlace,
       fuentes: por_capa |> Map.values() |> List.flatten() |> Enum.uniq(),
       fuentes_por_capa: por_capa,
       notas:
         Enum.reject(
           [
             "Cada peligro por separado, sin índice. Cercanía no dice causa.",
             abierto && "#{abierto["titulo"]}: #{abierto["metodo"]}"
           ],
           &(&1 in [nil, false])
         )
     }, socket}
  end

  def handle_event("citar", %{"clave" => clave}, socket) when is_binary(clave) do
    a = socket.assigns

    cond do
      a.citando == clave ->
        {:noreply, assign(socket, citando: nil)}

      is_nil(a.resultado) or is_nil(Cotejo.fuente_peligro(clave)) or
          (clave != "poblacion" and not Enum.any?(a.resultado["bloques"], &(&1["clave"] == clave))) ->
        {:noreply, socket}

      true ->
        enlace = Cita.enlace(ruta_riesgos(a))

        {:noreply,
         assign(socket,
           citando: clave,
           citas: citas(a.resultado, clave, enlace),
           cita_enlace: enlace
         )}
    end
  end

  defp consultar(socket, params) do
    socket = assign(socket, form: formulario(params))

    with {:ok, clave, nombre} <- zona(socket.assigns, params),
         {:ok, cerca} <- cerca(params["cerca_m"]),
         :ok <- limite(socket) do
      socket
      |> assign(
        consultando: true,
        error: nil,
        pedida: [zona: clave, cerca: cerca],
        nombre_pedido: nombre
      )
      |> start_async(:riesgos, fn -> MapoCore.riesgos_zona(clave, cerca) end)
    else
      {:error, mensaje} -> assign(socket, error: mensaje)
    end
  end

  defp citas(resultado, "poblacion", enlace) do
    [
      Cita.armar("censo",
        que: "#{titulo_poblacion(resultado)} (AGEB urbanos y localidades)",
        datos: "2020",
        enlace: enlace
      )
    ]
  end

  defp citas(resultado, clave, enlace) do
    b = Enum.find(resultado["bloques"], &(&1["clave"] == clave))

    [
      Cita.armar(Cotejo.fuente_peligro(clave),
        que: "#{b["titulo"]}, #{lugar(resultado)}, por #{b["nivel"]}",
        datos: b["fecha_dato"] not in [nil, ""] && b["fecha_dato"],
        enlace: enlace
      )
    ]
  end

  @impl true
  def handle_async(:riesgos, {:ok, {:ok, resultado}}, socket) do
    capas =
      for b <- resultado["bloques"], b["capa"] && b["capa"]["features"] != [] do
        %{clave: b["clave"], titulo: b["titulo"], datos: b["capa"]}
      end

    a = socket.assigns
    resultado = Map.put(resultado, "nombre_zona", a.nombre_pedido)
    # Con un peligro que ya no está en el resultado (o inventado en la URL), ninguno.
    peligro = if a.peligro == "poblacion" or bloque(resultado, a.peligro), do: a.peligro

    {:noreply,
     socket
     |> assign(
       consultando: false,
       resultado: resultado,
       consultada: a.pedida,
       vista: a.vista || vista_inicial(resultado),
       peligro: peligro,
       ajustes?: false,
       # Contadas a otra cercanía no se comparan.
       fijas: if(a.consultada[:cerca] in [nil, a.pedida[:cerca]], do: a.fijas, else: []),
       citando: nil
     )
     |> push_event("zona", %{
       zona: resultado["zona"]["geojson"],
       limites: resultado["zona"]["limites"],
       capas: capas,
       solo: solo(peligro)
     })
     |> escribir_url()}
  end

  def handle_async(:riesgos, {:ok, {:error, {:status, 422, %{"detail" => d}}}}, socket)
      when is_binary(d),
      do: {:noreply, assign(socket, consultando: false, error: "La zona no sirve: #{d}.")}

  def handle_async(:riesgos, {:ok, {:error, {:status, 404, _}}}, socket),
    do:
      {:noreply,
       assign(socket, consultando: false, error: "Esa zona no toca nada cargado en Mapo.")}

  def handle_async({:fija, clave}, {:ok, {{:ok, zona}, {:ok, r}}}, socket) do
    a = socket.assigns
    resultado = Map.put(r, "nombre_zona", zona["nombre"])

    fija =
      Map.merge(fila_zona(resultado), %{
        id: "fija-#{:erlang.phash2(clave)}",
        nota: "fija",
        fija: clave
      })

    orden = &Enum.find_index(a.fijas_url, fn c -> c == &1.fija end)

    {:noreply,
     assign(socket,
       fijas: Enum.sort_by(Enum.reject(a.fijas, &(&1.fija == clave)) ++ [fija], orden),
       fijas_pendientes: List.delete(a.fijas_pendientes, clave)
     )}
  end

  def handle_async({:fija, clave}, _fallo, socket) do
    {:noreply,
     socket
     |> update(:fijas_pendientes, &List.delete(&1, clave))
     |> put_flash(:error, "Una de las zonas fijas del enlace no se pudo consultar.")}
  end

  def handle_async(:riesgos, _resultado, socket) do
    {:noreply,
     assign(socket,
       consultando: false,
       error: "No se pudo consultar la zona. Inténtalo de nuevo en un momento."
     )}
  end

  defp escribir_url(socket),
    do: push_patch(socket, to: ruta_riesgos(socket.assigns), replace: true)

  # Lo que se ve solo en el plano; la población no tiene capa.
  defp solo(peligro), do: if(Cotejo.dibujable?(peligro), do: peligro)

  defp zona(%{modo: "circulo", punto: punto}, params) do
    with %{lat: lat, lon: lon} <- punto,
         {km, ""} when km >= 0.1 and km <= 25 <- Float.parse(params["radio_km"] || "") do
      {:ok, "cir:#{Float.round(lon / 1, 5)},#{Float.round(lat / 1, 5)},#{round(km * 1000)}", nil}
    else
      nil -> {:error, "Toca el plano para poner el centro del círculo."}
      _ -> {:error, "El radio va de 0.1 a 25 km."}
    end
  end

  defp zona(%{zona: %{"clave" => clave, "nombre" => nombre}}, _params), do: {:ok, clave, nombre}
  defp zona(_assigns, _params), do: {:error, "Elige una zona."}

  defp cerca(valor) when valor in @cercas_validas, do: {:ok, String.to_integer(valor)}
  defp cerca(_), do: {:error, "Elige qué tan cerca contar."}

  defp limite(socket) do
    if Limite.permitir?(
         {:riesgos, socket.assigns.current_scope.user.id},
         @max_consultas,
         @ventana
       ),
       do: :ok,
       else: {:error, "Llevas #{@max_consultas} consultas en una hora. Espera un poco."}
  end

  # El círculo se dibuja en cuanto hay centro y radio, antes de consultar.
  defp previa(%{assigns: %{modo: "circulo", punto: %{lat: lat, lon: lon}, form: form}} = socket) do
    with {km, ""} when km >= 0.1 and km <= 25 <- Float.parse(form.params["radio_km"] || "") do
      push_event(socket, "previa", %{lat: lat, lon: lon, radio_m: km * 1000})
    else
      _ -> socket
    end
  end

  defp previa(socket), do: socket
end
