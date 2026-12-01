defmodule MapoWeb.ConfigLive.SegundoFactor do
  @moduledoc """
  Los eventos del segundo factor en /configuracion (docs/producto/configuracion.md):
  la app de códigos (TOTP), los códigos de respaldo y las passkeys. Cada
  cambio pide el modo sudo. Lo que se pinta está en
  `MapoWeb.ConfigLive.Seguridad`; los eventos le llegan de
  `MapoWeb.ConfigLive.Index`.
  """

  use MapoWeb, :html

  import Phoenix.LiveView
  import MapoWeb.ConfigLive.Seguridad, only: [cargar_seguridad: 1]
  import MapoWeb.ConfigLive.Sudo

  alias Mapo.Accounts.Passkeys
  alias Mapo.Accounts.Seguridad, as: Seg
  alias MapoWeb.Agente

  def evento("totp_empezar", _params, socket) do
    if sudo(socket),
      do: {:noreply, assign(socket, totp_nuevo: Seg.nuevo_secreto(), codigos: nil)},
      else: {:noreply, sin_sudo(socket)}
  end

  def evento("totp_cancelar", _params, socket),
    do: {:noreply, assign(socket, totp_nuevo: nil)}

  def evento("totp_activar", %{"totp" => %{"codigo" => codigo}}, socket) do
    with true <- sudo(socket),
         secreto when is_binary(secreto) <- socket.assigns.totp_nuevo,
         {:ok, user, codigos} <- Seg.activar_totp(socket.assigns.current_scope, secreto, codigo) do
      Seg.registrar(user, "totp_activado", socket.assigns.meta)

      {:noreply,
       socket
       |> con_usuario(user)
       |> assign(totp_nuevo: nil, codigos: codigos)
       |> cargar_seguridad()
       |> put_flash(:info, "Segundo factor activado. Guarda los códigos de recuperación.")}
    else
      false ->
        {:noreply, sin_sudo(socket)}

      nil ->
        {:noreply, socket}

      {:error, :codigo} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Ese código no coincide. Revisa la hora del teléfono e inténtalo con el siguiente."
         )}
    end
  end

  def evento("totp_desactivar", %{"totp" => %{"codigo" => codigo}}, socket) do
    with true <- sudo(socket),
         {:ok, user} <- Seg.desactivar_totp(socket.assigns.current_scope, codigo) do
      Seg.registrar(user, "totp_desactivado", socket.assigns.meta)

      {:noreply,
       socket
       |> con_usuario(user)
       |> assign(codigos: nil)
       |> cargar_seguridad()
       |> put_flash(:info, "Segundo factor desactivado.")}
    else
      false -> {:noreply, sin_sudo(socket)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Ese código no sirve.")}
    end
  end

  def evento("codigos_nuevos", _params, socket) do
    with true <- sudo(socket),
         true <- Seg.totp_activo?(socket.assigns.current_scope.user),
         {:ok, user, codigos} <- Seg.regenerar_codigos(socket.assigns.current_scope) do
      Seg.registrar(user, "codigos_nuevos", socket.assigns.meta)
      {:noreply, socket |> con_usuario(user) |> assign(codigos: codigos) |> cargar_seguridad()}
    else
      false -> {:noreply, sin_sudo(socket)}
      _ -> {:noreply, put_flash(socket, :error, "No se pudieron generar.")}
    end
  end

  def evento("ocultar_codigos", _params, socket),
    do: {:noreply, assign(socket, codigos: nil)}

  # Passkeys: el JS pide el reto (con respuesta), crea la llave en el dispositivo
  # y manda lo que regresó. El reto se queda aquí, en el proceso.
  def evento("passkey_empezar", _params, socket) do
    if sudo(socket) do
      {reto, user, opciones} = Passkeys.reto_registro(socket.assigns.current_scope)

      {:reply, %{opciones: opciones}, socket |> con_usuario(user) |> assign(passkey_reto: reto)}
    else
      {:reply, %{}, sin_sudo(socket)}
    end
  end

  def evento("passkey_crear", params, socket) do
    user = socket.assigns.current_scope.user
    nombre = Agente.resumir(socket.assigns.meta[:agente])

    with true <- sudo(socket),
         %Wax.Challenge{} = reto <- socket.assigns.passkey_reto,
         {:ok, pk} <- Passkeys.registrar(user, reto, params, nombre) do
      Seg.registrar(user, "passkey_agregada", socket.assigns.meta, %{"nombre" => pk.nombre})

      {:noreply,
       socket
       |> assign(passkey_reto: nil, passkey_editando: pk.id)
       |> cargar_seguridad()
       |> put_flash(:info, "Passkey agregada. Ponle un nombre que la distinga.")}
    else
      false ->
        {:noreply, sin_sudo(socket)}

      error ->
        {:noreply, socket |> assign(passkey_reto: nil) |> put_flash(:error, error_passkey(error))}
    end
  end

  def evento("passkey_fallo", %{"motivo" => motivo}, socket) do
    {:noreply,
     socket
     |> assign(passkey_reto: nil)
     |> put_flash(:error, error_passkey({:navegador, motivo}))}
  end

  def evento("passkey_editar", %{"id" => id}, socket) do
    case Integer.parse(to_string(id)) do
      {n, ""} -> {:noreply, assign(socket, passkey_editando: n)}
      _ -> {:noreply, socket}
    end
  end

  def evento("passkey_renombrar", %{"passkey" => %{"id" => id, "nombre" => nombre}}, socket) do
    case Passkeys.renombrar(socket.assigns.current_scope, id, nombre) do
      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "El nombre va de 1 a 60 caracteres.")}

      _ ->
        {:noreply, socket |> assign(passkey_editando: nil) |> cargar_seguridad()}
    end
  end

  def evento("passkey_quitar", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope

    with true <- sudo(socket),
         {:ok, pk} <- Passkeys.quitar(scope, id) do
      Seg.registrar(scope.user, "passkey_quitada", socket.assigns.meta, %{"nombre" => pk.nombre})
      {:noreply, socket |> cargar_seguridad() |> put_flash(:info, "Passkey quitada.")}
    else
      false -> {:noreply, sin_sudo(socket)}
      _ -> {:noreply, cargar_seguridad(socket)}
    end
  end

  defp error_passkey({:error, :limite}),
    do: "Ya tienes #{Passkeys.max()} passkeys, el máximo. Quita una para agregar otra."

  defp error_passkey({:error, :repetida}), do: "Esa passkey ya estaba agregada."
  defp error_passkey({:navegador, "NotAllowedError"}), do: "Se canceló o pasó el tiempo."

  defp error_passkey({:navegador, "InvalidStateError"}),
    do: "Este dispositivo ya tiene una passkey de tu cuenta."

  defp error_passkey({:navegador, "SecurityError"}),
    do: "Las passkeys solo sirven en #{Passkeys.rp_id()}."

  defp error_passkey(_), do: "No se pudo agregar la passkey. Vuelve a intentarlo."
end
