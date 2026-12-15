defmodule MapoWeb.MapaLive.Despacho do
  @moduledoc """
  Qué módulo atiende cada evento de un acetato de /mapa y qué cambia sin cuenta
  (docs/producto/mapa-sin-cuenta.md): nada de "Tus datos", y lo que consulta a
  mapo_core cuenta contra el tope por IP (quitar no consulta).
  """

  use MapoWeb, :html

  alias Mapo.Limite
  alias MapoWeb.MapaLive.Calle
  alias MapoWeb.MapaLive.Coloreado
  alias MapoWeb.MapaLive.Coropleta
  alias MapoWeb.MapaLive.Edificios3d
  alias MapoWeb.MapaLive.Grados
  alias MapoWeb.MapaLive.Isocronas
  alias MapoWeb.MapaLive.Meta
  alias MapoWeb.MapaLive.Municipios
  alias MapoWeb.MapaLive.Propios
  alias MapoWeb.MapaLive.Riesgos
  alias MapoWeb.MapaLive.Servicios
  alias MapoWeb.MapaLive.TablaMeta
  alias MapoWeb.MapaLive.Tablas
  alias MapoWeb.MapaLive.Transporte
  alias MapoWeb.MapaLive.Voronoi
  alias MapoWeb.MapaLive.Vivienda
  alias MapoWeb.MapaLive.Zonas

  # De una tabla ligada al plano (`MapoWeb.TablaLigada.aplicar/4`), cada una con su prefijo.
  @de_tabla ~w(elegir todas soltar ocultar mostrar desplegar)
  @de_meta ["meta_orden" | Enum.map(@de_tabla, &"meta_tabla_#{&1}")]
  @de_municipios Enum.map(@de_tabla, &"muni_#{&1}")

  @por_modulo [
    {Calle, ~w(mostrar_calle cambiar_calle quitar_calle)},
    {Edificios3d, ~w(edificios_3d sol_3d viento_3d)},
    {MapoWeb.MapaLive.Centro3d, ~w(centro_3d)},
    {MapoWeb.MapaLive.Noche3d, ~w(noche_3d)},
    {MapoWeb.MapaLive.Medidas, ~w(calle_medidas quitar_medidas)},
    {Coloreado, ~w(mostrar_coloreado quitar_coloreado)},
    {Coropleta, ~w(cambiar_coropleta mostrar_coropleta escala_coropleta quitar_coropleta)},
    {Grados, ~w(mostrar_grados quitar_grados)},
    {Isocronas, ~w(agregar_isocrona cancelar_isocrona quitar_isocrona)},
    {Meta, ~w(meta_cambiar meta_calcular meta_punto meta_criterio meta_resaltar quitar_meta)},
    {TablaMeta, @de_meta},
    {Municipios, @de_municipios},
    {Propios, ~w(agregar_capa quitar_capa pintar_capa fechar_capa ver_fila)},
    {Riesgos, ~w(mostrar_riesgos quitar_riesgos)},
    {Servicios, ~w(cambiar_servicios mostrar_servicios escala_servicios quitar_servicios)},
    {Tablas, ~w(tabla_riesgos tabla_servicios vista ver fijar soltar citar)},
    {Transporte, ~w(mostrar_transporte color_rutas quitar_transporte)},
    {Voronoi, ~w(mostrar_voronoi quitar_voronoi)},
    {Vivienda,
     ~w(cambiar_vivienda mostrar_vivienda quitar_vivienda ficha_vivienda cerrar_ficha_vivienda escala_vivienda)},
    {Zonas, ~w(quitar_zonas)}
  ]

  # Sin cuenta, lo que no pide nada a mapo_core no cuenta contra el tope por IP.
  @libres ~w(vista fijar soltar citar) ++ @de_meta ++ @de_municipios

  @doc "Evento => módulo que lo atiende."
  def eventos, do: for({m, evs} <- @por_modulo, e <- evs, into: %{}, do: {e, m})

  @doc """
  Atiende `evento`. La escala de una capa propia pintada por columna
  (`escala_propia:<id>`, 29) va a Propios.
  """
  def evento("escala_propia:" <> _ = evento, params, socket),
    do: atender(Propios, evento, params, socket)

  def evento(evento, params, socket),
    do: atender(Map.fetch!(eventos(), evento), evento, params, socket)

  defp atender(modulo, evento, params, socket) do
    cond do
      socket.assigns.cuenta? ->
        modulo.evento(evento, params, socket)

      modulo == Propios ->
        {:noreply, socket}

      String.starts_with?(evento, "quitar_") or evento in @libres or
          Limite.consulta_anonima?(socket.assigns.ip) ->
        modulo.evento(evento, params, socket)

      true ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :error, Limite.aviso_anonimo())}
    end
  end

  @doc "La cinta de \"Tus datos\" sin cuenta."
  def propios_sin_cuenta(assigns) do
    ~H"""
    <p class="cinta-texto">
      Tus datos se suben a un equipo. <.link navigate={~p"/users/log-in"} class="enlace">Entra</.link>
      o <.link navigate={~p"/users/register"} class="enlace">crea una cuenta</.link>.
    </p>
    """
  end

  attr :cuenta?, :boolean, required: true

  @doc "La acción del rótulo: descargar con cuenta; sin ella, la invitación a entrar."
  def descargar(assigns) do
    ~H"""
    <button :if={@cuenta?} type="button" id="abrir-lamina" class="enlace" data-abrir-lamina>
      Descargar
    </button>
    <.link :if={not @cuenta?} navigate={~p"/users/log-in"} class="enlace">
      Entra para descargar
    </.link>
    """
  end

  attr :lugar, :string, required: true
  attr :acetatos, :string, required: true
  attr :fuentes, :string, required: true
  attr :sesion, :any, default: nil
  attr :cuenta?, :boolean, required: true

  @doc "El rótulo de la lámina: dónde, qué hay puesto y qué se puede hacer con ello."
  def rotulo(assigns) do
    ~H"""
    <dl class="rotulo pegado">
      <div class="rotulo-titulo">{@lugar}</div>

      <dt>Lámina</dt>

      <dd>{@acetatos}</dd>

      <dt :if={@sesion}>Marcas</dt>

      <dd :if={@sesion}>{@sesion.nombre}</dd>

      <dt>Fuentes</dt>

      <dd>{@fuentes}</dd>

      <dt class="sr-only">Guardar y exportar</dt>

      <dd class="rotulo-accion">
        <MapoWeb.GuardarMapa.boton_guardar :if={@cuenta?} />
        <.descargar cuenta?={@cuenta?} />
      </dd>
    </dl>
    """
  end

  attr :id, :string, required: true
  attr :citando, :string, default: nil
  attr :citas, :list, default: []
  attr :enlace, :string, default: nil

  @doc "\"Cómo citar\" al pie de la cinta de un acetato público."
  def citar(assigns) do
    ~H"""
    <div class="cinta-citar">
      <button
        type="button"
        id={"citar-#{@id}"}
        class="enlace"
        phx-click="citar"
        phx-value-capa={@id}
        aria-expanded={to_string(@citando == @id)}
      >
        {if @citando == @id, do: "Cerrar la cita", else: "Cómo citar"}
      </button>

      <MapoWeb.Cita.como_citar
        :if={@citando == @id}
        id={"cita-#{@id}"}
        citas={@citas}
        enlace={@enlace}
      />
    </div>
    """
  end

  attr :id, :string, required: true
  attr :orden, :list, required: true

  @doc "Subir o bajar un acetato puesto en la pila."
  def orden(assigns) do
    ~H"""
    <div class="cinta-orden">
      <button
        type="button"
        phx-click="mover"
        phx-value-capa={@id}
        phx-value-hacia="arriba"
        disabled={hd(@orden) == @id}
      >
        Más arriba
      </button>

      <button
        type="button"
        phx-click="mover"
        phx-value-capa={@id}
        phx-value-hacia="abajo"
        disabled={List.last(@orden) == @id}
      >
        Más abajo
      </button>
    </div>
    """
  end
end
