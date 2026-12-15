defmodule MapoWeb.MapaLive.Zonas do
  @moduledoc """
  El acetato "Zonas candidatas" de /mapa (docs/producto/buscador.md): las mismas
  AGEB que da `/buscador` al preguntar dónde poner algo, con sus criterios y su
  tabla ligada al plano, junto a los demás acetatos. El cálculo, los criterios y
  la tabla son de `BuscadorLive.Candidatas`; aquí están el giro, el enlace y la
  cinta.

  En el enlace, `candidatas=rubro:floreria` (o `sector:CLAVE`) y los parámetros
  del buscador con `c_` delante: `/mapa` ya usa `cerca` para Riesgos.

  Pide cuenta, como el buscador.
  """

  use MapoWeb, :html

  import Phoenix.LiveView, only: [push_event: 3, put_flash: 3]
  import MapoWeb.BuscadorLive.Zonas, only: [zonas: 1]
  import MapoWeb.MapaLive.Mesa, only: [actualizar_mesa: 1]
  import MapoWeb.MapaLive.Url, only: [sincronizar_url: 1]

  alias Mapo.MapoCore
  alias MapoWeb.BuscadorLive.Candidatas
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.Rubros
  alias MapoWeb.TablaLigada

  @prefijo "c_"
  @ajustes ~w(indicador minimo lejos cerca orden ocultas)

  def inicial(socket) do
    socket
    |> Candidatas.montar(%{
      consulta: &consulta/1,
      escribir: &sincronizar_url/1,
      completar: &con_geometria/2,
      prefijo: @prefijo
    })
    |> assign(candidatas: nil)
  end

  # --- Poner y quitar ---

  @doc "Elegir el giro lo pone de una vez, con los criterios que ya estaban."
  def elegir(socket, que),
    do: socket |> poner(%{que: que, publicos?: false}) |> sincronizar_url()

  def poner(socket, candidatas) do
    a = socket.assigns

    cond do
      not a.cuenta? ->
        put_flash(socket, :error, "Entra con tu cuenta para calcular zonas candidatas.")

      is_nil(a.zona) ->
        put_flash(socket, :error, "Elige una zona primero.")

      is_nil(contexto(a.zona)) ->
        socket
        |> quitar()
        |> put_flash(
          :error,
          "Las zonas candidatas van por municipio y dentro de un solo estado: elige uno o varios municipios, o una metrópoli que no cruce estados."
        )

      true ->
        socket
        |> assign(candidatas: candidatas, zonas: nil, zonas_error: nil)
        |> actualizar_mesa()
        |> Candidatas.pedir()
    end
  end

  def quitar(%{assigns: %{candidatas: nil}} = socket), do: socket

  def quitar(socket) do
    socket
    |> Candidatas.limpiar()
    |> assign(candidatas: nil)
    |> push_event("capa_zonas", %{activa: false})
    |> actualizar_mesa()
  end

  def evento("quitar_zonas", _params, socket),
    do: {:noreply, socket |> quitar() |> sincronizar_url()}

  @doc "Con otra zona, el mismo giro y los mismos criterios."
  def reaplicar(%{assigns: %{candidatas: nil}} = socket), do: socket
  def reaplicar(socket), do: poner(socket, socket.assigns.candidatas)

  # --- Qué se pide ---

  defp consulta(%{candidatas: %{que: que} = c, zona: zona}) do
    with {ent, municipios} <- contexto(zona) do
      [tipo, clave] = String.split(que, ":", parts: 2)

      {ent,
       %{
         "intencion" => "donde_poner",
         tipo => clave,
         "municipios" => municipios,
         "solo_publicos" => c.publicos?
       }}
    end
  end

  defp consulta(_assigns), do: nil

  # Igual que en /buscador: por municipio y dentro de un estado.
  defp contexto(%{"tipo" => t, "estados" => [ent], "municipios" => [_ | _] = ms})
       when t in ~w(municipios metropoli),
       do: {ent, Enum.map(ms, & &1["cve_mun"])}

  defp contexto(_zona), do: nil

  # Las AGEB que cumplen, con lo de su renglón: es lo que se dibuja y se descarga.
  defp con_geometria(zonas, clave) do
    with {:ok, %{"features" => agebs}} <-
           MapoCore.coropleta_censo_poblacion(zonas["indicador"], clave) do
      filas = Map.new(zonas["filas"], &{&1["cvegeo"], &1})

      features =
        for f <- agebs, fila = filas[f["properties"]["cvegeo"]] do
          %{
            "type" => "Feature",
            "geometry" => f["geometry"],
            "properties" => Map.take(fila, ~w(cvegeo municipio ageb valor minutos))
          }
        end

      {:ok, Map.put(zonas, "geojson", %{"type" => "FeatureCollection", "features" => features})}
    end
  end

  # --- El enlace ---

  def a_url(%{candidatas: %{que: que} = c} = a) do
    ajustes = for {k, v} <- Candidatas.criterios_url(a), do: {:"#{@prefijo}#{k}", to_string(v)}
    [candidatas: que] ++ if(c.publicos?, do: [c_publicos: "1"], else: []) ++ ajustes
  end

  def a_url(_assigns), do: []

  @doc "Los parámetros de la vista con lo oculto completo: lo que guarda un mapa."
  def para_guardar(a) do
    for {clave, %{ocultas: ocultas}} <- [
          c_ocultas: a.candidatas && a.tabla,
          meta_ocultas: a.meta_resultado && a.meta_tabla,
          ocultos: Municipios.ligada(a)
        ],
        not Enum.empty?(ocultas),
        reduce: a.url_params do
      params -> Keyword.put(params, clave, TablaLigada.juntas(ocultas))
    end
  end

  def de_url(socket, %{"candidatas" => que} = params) when is_binary(que) do
    socket = if socket.assigns.cuenta?, do: Rubros.catalogo(socket), else: socket
    catalogo = socket.assigns.rubros_catalogo

    cond do
      not socket.assigns.cuenta? ->
        put_flash(socket, :error, "Entra con tu cuenta para ver las zonas candidatas.")

      is_nil(Rubros.nombre(catalogo, que)) ->
        socket

      true ->
        mapa = socket.assigns.mapa_abierto
        guardado = mapa && %{params: sin_prefijo(mapa.params)}

        socket
        |> Candidatas.poner_ajustes(Candidatas.leer(sin_prefijo(params), catalogo, guardado))
        |> poner(%{que: que, publicos?: params["c_publicos"] == "1"})
    end
  end

  def de_url(socket, _params), do: socket

  defp sin_prefijo(params),
    do: for(k <- @ajustes, v = params[@prefijo <> k], into: %{}, do: {k, v})

  # --- La cinta ---

  @doc "Lo que necesita `cinta/1`, de los assigns de la vista."
  def de_cinta(a),
    do:
      Map.take(
        a,
        ~w(candidatas zonas zonas_error criterios tabla cuenta? rubros_catalogo)a
      )

  attr :candidatas, :map, default: nil
  attr :zonas, :map, default: nil
  attr :zonas_error, :string, default: nil
  attr :criterios, :map, required: true
  attr :tabla, :any, required: true
  attr :cuenta?, :boolean, required: true
  attr :rubros_catalogo, :map, default: nil

  def cinta(%{cuenta?: false} = assigns) do
    ~H"""
    <p class="cinta-texto">
      Las zonas candidatas piden cuenta.
      <.link navigate={~p"/users/log-in"} class="enlace">Entra</.link>
      o <.link navigate={~p"/users/register"} class="enlace">crea una cuenta</.link>.
    </p>
    """
  end

  def cinta(assigns) do
    que = assigns.candidatas && assigns.candidatas.que

    assigns =
      assign(assigns,
        nombre: que && Rubros.nombre(assigns.rubros_catalogo, que),
        cifras: %{"unidad" => unidad(assigns, que)}
      )

    ~H"""
    <div class="cinta-zonas">
      <p :if={@nombre} class="zonas-giro">
        <b>{@nombre}</b>{if @candidatas.publicos?, do: ", solo sector público"}
      </p>
      <p :if={is_nil(@nombre)} class="cinta-texto">
        Elige un giro y salen las AGEB que cumplen dos criterios a la vista: cuánta gente vive
        ahí y qué tan lejos queda el negocio más cercano del mismo giro.
      </p>
      <div class="cinta-botones">
        <button
          :if={@rubros_catalogo}
          type="button"
          class={["boton", is_nil(@nombre) && "primario"]}
          popovertarget="menu-rubros-mapa"
          aria-haspopup="dialog"
        >
          {if @nombre, do: "Cambiar el giro", else: "Elegir el giro"}
        </button>
        <button :if={@nombre} type="button" class="boton" phx-click="quitar_zonas">Quitar</button>
      </div>
      <p :if={is_nil(@rubros_catalogo)} class="cinta-texto">
        La lista de giros no está disponible ahorita mismo.
      </p>
      <.zonas
        :if={@nombre}
        catalogo={@rubros_catalogo}
        zonas={@zonas}
        error={@zonas_error}
        criterios={@criterios}
        cifras={@cifras}
        tabla={@tabla}
        en_mapa?
      />
    </div>
    """
  end

  defp unidad(%{candidatas: %{publicos?: true}}, _que), do: "unidades"

  defp unidad(a, que),
    do: if(que && Rubros.de_gobierno?(a.rubros_catalogo, que), do: "unidades", else: "negocios")
end
