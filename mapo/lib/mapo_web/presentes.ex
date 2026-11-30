defmodule MapoWeb.Presentes do
  @moduledoc """
  Quién más está viendo una sesión del equipo, con su cara (sesión 29): la foto de
  perfil si la puso (`Mapo.Accounts.Foto`) o sus iniciales en el color de su
  lápiz. Lo usan `/sesiones/:id` y "Tus marcas" de `/mapa`: las dos se registran
  en el mismo tópico de `MapoWeb.Presence`, así que se ven entre ellas.
  """

  use Phoenix.Component

  alias Mapo.Accounts.Foto
  alias Mapo.Sesiones.Anotacion

  @doc "Registra a la persona en el tópico de la sesión (solo con el socket conectado)."
  def entrar(topico, scope, lapiz) do
    {:ok, _ref} =
      MapoWeb.Presence.track(self(), topico, to_string(scope.user.id), %{
        email: scope.user.email,
        lapiz: lapiz
      })

    :ok
  end

  def salir(topico, scope),
    do: MapoWeb.Presence.untrack(self(), topico, to_string(scope.user.id))

  @doc """
  Los demás presentes (la propia persona no: nadie necesita que le digan que ella
  misma está ahí), con la versión de su foto o `nil`.
  """
  def lista(topico, propio_user_id) do
    propio = to_string(propio_user_id)

    gente =
      for {id, %{metas: [meta | _]}} <- MapoWeb.Presence.list(topico), id != propio do
        %{id: String.to_integer(id), email: meta.email, lapiz: meta.lapiz}
      end
      |> Enum.uniq_by(& &1.id)
      |> Enum.sort_by(& &1.email)

    fotos = Foto.versiones(Enum.map(gente, & &1.id))
    Enum.map(gente, &Map.put(&1, :foto, fotos[&1.id]))
  end

  attr :presentes, :list, required: true

  def presentes(assigns) do
    ~H"""
    <div class="presentes">
      <span :if={@presentes == []} class="secundario">Nadie más está viendo la sesión.</span>
      <span :if={@presentes != []} class="secundario">Viendo ahora:</span>
      <ul :if={@presentes != []} class="caras" aria-label="Viendo ahora">
        <li :for={p <- @presentes}>
          <.cara id={p.id} email={p.email} lapiz={p.lapiz} foto={p.foto} />
          <span class="sr-only">{p.email}</span>
        </li>
      </ul>
    </div>
    """
  end

  attr :id, :integer, required: true
  attr :email, :string, required: true
  attr :lapiz, :integer, default: 0
  attr :foto, :integer, default: nil
  attr :tamano, :string, default: "chica"

  @doc "La cara de una persona: su foto o sus iniciales, con el borde de su lápiz."
  def cara(assigns) do
    ~H"""
    <span
      class={["cara", "cara-#{@tamano}"]}
      style={"--lapiz: var(--lapiz-#{@lapiz})"}
      title={@email}
      aria-hidden="true"
    >
      <img :if={@foto} src={"/fotos/#{@id}?v=#{@foto}"} alt="" loading="lazy" />
      <span :if={!@foto}>{Anotacion.firma(@email)}</span>
    </span>
    """
  end
end
