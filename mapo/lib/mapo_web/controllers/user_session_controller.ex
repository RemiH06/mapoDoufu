defmodule MapoWeb.UserSessionController do
  use MapoWeb, :controller

  alias Mapo.Accounts
  alias Mapo.Accounts.{Passkeys, Seguridad}
  alias Mapo.Limite
  alias MapoWeb.UserAuth

  # Por correo, exista o no la cuenta, para no revelar cuáles existen.
  @max_contrasena 10
  @ventana_contrasena 15 * 60

  # Segundo paso: intentos por cuenta y cuánto dura el paso pendiente.
  @max_segundo 5
  @ventana_segundo 15 * 60
  @vigencia_segundo 5 * 60

  # Firmas con passkey que no pasan, por IP.
  @max_passkey 20
  @ventana_passkey 15 * 60

  # Quien vuelve a entrar desde la configuración (modo sudo) regresa al apartado
  # del que venía. Solo apartados conocidos: nada de rutas arbitrarias.
  @apartados ~w(cuenta seguridad apariencia formato avisos uso datos ayuda)

  def create(conn, %{"_action" => "confirmed"} = params) do
    create(conn, params, "Cuenta confirmada con éxito.")
  end

  def create(conn, params) do
    create(conn, params, "De vuelta en la mesa.")
  end

  # magic link login
  defp create(conn, %{"user" => %{"token" => token} = user_params}, info) do
    case Accounts.login_user_by_magic_link(token) do
      {:ok, {user, tokens_to_disconnect}} ->
        UserAuth.disconnect_sessions(tokens_to_disconnect)
        entrar(conn, user, user_params, "enlace", info)

      _ ->
        conn
        |> put_flash(:error, "El enlace no es válido o ya expiró.")
        |> redirect(to: ~p"/users/log-in")
    end
  end

  # email + password login
  defp create(conn, %{"user" => user_params}, info) do
    %{"email" => email, "password" => password} = user_params

    clave = {:contrasena, email |> String.trim() |> String.downcase()}

    cond do
      not Limite.permitir?(clave, @max_contrasena, @ventana_contrasena) ->
        conn
        |> put_flash(:error, "Demasiados intentos con ese correo. Espera 15 minutos.")
        |> put_flash(:email, String.slice(email, 0, 160))
        |> redirect(to: ~p"/users/log-in")

      user = Accounts.get_user_by_email_and_password(email, password) ->
        entrar(conn, user, user_params, "contrasena", info)

      true ->
        # La persona dueña del correo lo ve en su registro de actividad; a quien
        # intenta no se le dice si el correo existe.
        if user = Accounts.get_user_by_email(email) do
          Seguridad.registrar(user, "entrada_fallida", UserAuth.meta(conn))
        end

        conn
        |> put_flash(:error, "Correo o contraseña inválidos")
        |> put_flash(:email, String.slice(email, 0, 160))
        |> redirect(to: ~p"/users/log-in")
    end
  end

  # Con segundo factor, el primer paso solo deja pendiente la entrada (en la
  # cookie firmada de sesión, por 5 minutos) y pide el código.
  defp entrar(conn, user, params, con, info) do
    conn = volver_a(conn, params)

    if Seguridad.totp_activo?(user) do
      conn
      |> put_session(:segundo_paso, %{
        "id" => user.id,
        "en" => System.os_time(:second),
        "recordar" => params["remember_me"] == "true",
        "con" => con
      })
      |> redirect(to: ~p"/users/segundo-paso")
    else
      Seguridad.registrar(user, "entrada", UserAuth.meta(conn), %{"con" => con})

      conn
      |> put_flash(:info, info)
      |> UserAuth.log_in_user(user, params)
    end
  end

  defp volver_a(conn, %{"volver" => apartado}) when apartado in @apartados,
    do: put_session(conn, :user_return_to, "/configuracion/" <> apartado)

  defp volver_a(conn, _params), do: conn

  def segundo_paso(conn, _params) do
    if paso = pendiente(conn) do
      user = Accounts.get_user(paso["id"])

      render(conn, :segundo_paso,
        page_title: "Segundo paso",
        passkeys?: user != nil and Passkeys.tiene?(user)
      )
    else
      expirado(conn)
    end
  end

  def verificar(conn, %{"segundo" => %{"codigo" => codigo}}) when is_binary(codigo) do
    with %{"id" => id} = paso <- pendiente(conn),
         %Accounts.User{} = user <- Accounts.get_user(id),
         true <- Limite.permitir?({:segundo_paso, id}, @max_segundo, @ventana_segundo) || :limite,
         {:ok, user, como} <- Seguridad.verificar(user, String.slice(codigo, 0, 40)) do
      meta = UserAuth.meta(conn)

      if como == :recuperacion do
        Seguridad.registrar(user, "codigo_usado", meta, %{
          "quedan" => length(user.codigos_recuperacion)
        })
      end

      Seguridad.registrar(user, "entrada", meta, %{
        "con" => paso["con"],
        "segundo" => to_string(como)
      })

      conn
      |> delete_session(:segundo_paso)
      |> put_flash(:info, aviso_codigos(como, user))
      |> UserAuth.log_in_user(
        user,
        if(paso["recordar"], do: %{"remember_me" => "true"}, else: %{})
      )
    else
      :limite ->
        conn
        |> put_flash(
          :error,
          "Demasiados intentos. Espera 15 minutos o entra con un código de recuperación más tarde."
        )
        |> redirect(to: ~p"/users/segundo-paso")

      {:error, :codigo} ->
        %{"id" => id} = pendiente(conn)
        Seguridad.registrar(id, "segundo_paso_fallido", UserAuth.meta(conn))

        conn
        |> put_flash(
          :error,
          "Ese código no sirve. Revisa que sea el de Mapo y que el reloj del teléfono esté a la hora."
        )
        |> redirect(to: ~p"/users/segundo-paso")

      _ ->
        expirado(conn)
    end
  end

  def verificar(conn, _params), do: redirect(conn, to: ~p"/users/segundo-paso")

  defp aviso_codigos(:recuperacion, %{codigos_recuperacion: []}),
    do: "Entraste con tu último código de recuperación: genera otros en Configuración, Seguridad."

  defp aviso_codigos(:recuperacion, %{codigos_recuperacion: quedan}),
    do: "Entraste con un código de recuperación; te quedan #{length(quedan)}."

  defp aviso_codigos(_, _), do: "De vuelta en la mesa."

  defp pendiente(conn) do
    case get_session(conn, :segundo_paso) do
      %{"en" => en} = paso -> if System.os_time(:second) - en <= @vigencia_segundo, do: paso
      _ -> nil
    end
  end

  defp expirado(conn) do
    conn
    |> delete_session(:segundo_paso)
    |> put_flash(:error, "Pasaron más de 5 minutos: vuelve a entrar.")
    |> redirect(to: ~p"/users/log-in")
  end

  ## Passkeys

  @doc """
  El reto para `navigator.credentials.get`, en JSON. Queda en la sesión (cookie
  firmada) hasta que se manda la firma. Con `para=segundo` y un segundo paso
  pendiente, solo valen las passkeys de esa cuenta.
  """
  def reto_passkey(conn, params) do
    user =
      with "segundo" <- params["para"],
           %{"id" => id} <- pendiente(conn),
           do: Accounts.get_user(id),
           else: (_ -> nil)

    {reto, publicas} = Passkeys.reto_entrada(user)

    conn
    |> put_session(:reto_passkey, reto)
    |> json(publicas)
  end

  def entrar_passkey(conn, %{"passkey" => params}) when is_map(params) do
    reto = get_session(conn, :reto_passkey)
    conn = delete_session(conn, :reto_passkey)
    paso = pendiente(conn)
    segundo? = is_map(reto) and is_integer(reto["user_id"])
    meta = UserAuth.meta(conn)

    with true <-
           Limite.permitir?({:passkey, meta[:ip]}, @max_passkey, @ventana_passkey) || :limite,
         true <- not segundo? or (paso && paso["id"] == reto["user_id"]) || :vencido,
         {:ok, user, pk} <- Passkeys.verificar_entrada(reto, params) do
      detalle =
        if segundo?,
          do: %{"con" => paso["con"], "segundo" => "passkey", "passkey" => pk.nombre},
          else: %{"con" => "passkey", "passkey" => pk.nombre}

      Seguridad.registrar(user, "entrada", meta, detalle)
      recordar = if segundo?, do: paso["recordar"], else: true

      conn
      |> delete_session(:segundo_paso)
      |> volver_a(params)
      |> put_flash(:info, "De vuelta en la mesa.")
      |> UserAuth.log_in_user(user, if(recordar, do: %{"remember_me" => "true"}, else: %{}))
    else
      error ->
        conn
        |> put_flash(:error, error_passkey(error))
        |> redirect(
          to: if(segundo? and paso, do: ~p"/users/segundo-paso", else: ~p"/users/log-in")
        )
    end
  end

  def entrar_passkey(conn, _params), do: redirect(conn, to: ~p"/users/log-in")

  defp error_passkey(:limite), do: "Demasiados intentos. Espera 15 minutos."

  defp error_passkey({:error, :desconocida}),
    do:
      "Esa passkey no es de ninguna cuenta de Mapo. Entra con contraseña o enlace y agrégala en Configuración, Seguridad."

  defp error_passkey({:error, :contador}),
    do: "Esa passkey parece copiada: no se aceptó. Entra de otra forma y revisa tus passkeys."

  defp error_passkey(_), do: "No se pudo comprobar la passkey. Vuelve a intentarlo."

  def update_password(conn, %{"user" => user_params}) do
    user = conn.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)
    {:ok, {user, expired_tokens}} = Accounts.update_user_password(user, user_params)
    Seguridad.registrar(user, "contrasena", UserAuth.meta(conn))

    # disconnect all existing LiveViews with old sessions
    UserAuth.disconnect_sessions(expired_tokens)

    # Ya estaba en modo sudo (con su segundo factor, si lo tiene): entra de
    # nuevo sin pedirlo otra vez.
    conn
    |> put_session(:user_return_to, ~p"/configuracion/seguridad")
    |> put_flash(:info, "¡Contraseña actualizada con éxito!")
    |> UserAuth.log_in_user(user, user_params)
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "Sesión cerrada con éxito.")
    |> UserAuth.log_out_user()
  end
end
