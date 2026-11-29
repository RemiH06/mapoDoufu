defmodule Mapo.Accounts.Avisos do
  @moduledoc """
  Avisos por correo de la cuenta (sesión 29j, docs/producto/configuracion.md).

  - **De seguridad, siempre:** cambio de contraseña, segundo factor activado o
    desactivado, códigos de recuperación nuevos, passkey agregada o quitada, borrado de la cuenta pedido o
    cancelado, y cambio de correo (al correo de antes).
  - **Entrada desde un navegador nuevo** (`aviso_entrada`, sí por omisión): el
    navegador no aparece en ninguna entrada de los últimos 90 días del registro.
  - **Sesión nueva en uno de tus equipos** (`aviso_sesiones`, no por omisión).
  - **Reporte de un dato:** al contacto de la instalación (`MAPO_CONTACTO`), si hay.

  Lo que se consulta en la base va en el proceso que llama; el envío va aparte
  (`Task.start`) para que un correo lento no detenga una entrada. En test va en
  el mismo proceso (`config :mapo, :avisos_en_linea, true`).
  """

  import Ecto.Query, warn: false
  import Swoosh.Email, except: [from: 2]

  alias Mapo.Accounts.{Evento, User}
  alias Mapo.Mailer
  alias Mapo.Repo
  alias Mapo.Teams.Membership

  @remitente {"Mapo", "no-reply@mail.mapo.remlam.dev"}

  @siempre %{
    "contrasena" =>
      {"Cambió la contraseña de tu cuenta", "Se cambió la contraseña de tu cuenta de Mapo."},
    "totp_activado" =>
      {"Activaste el segundo factor", "Se activó el segundo factor en tu cuenta de Mapo."},
    "totp_desactivado" =>
      {"Se desactivó el segundo factor",
       "Se desactivó el segundo factor de tu cuenta de Mapo: para entrar ya solo hace falta la contraseña o el enlace al correo."},
    "codigos_nuevos" =>
      {"Códigos de recuperación nuevos",
       "Se generaron códigos de recuperación nuevos para tu cuenta de Mapo; los anteriores ya no sirven."},
    "passkey_agregada" =>
      {"Se agregó una passkey",
       "Se agregó una passkey a tu cuenta de Mapo: con ella se entra desde ese dispositivo sin contraseña."},
    "passkey_quitada" => {"Se quitó una passkey", "Se quitó una passkey de tu cuenta de Mapo."},
    "baja_cancelada" =>
      {"Tu cuenta ya no se borrará",
       "Se canceló el borrado de tu cuenta de Mapo. Todo sigue como estaba."}
  }

  @doc "Manda el aviso que toque por un evento del registro de actividad."
  def de_seguridad(%Evento{tipo: tipo} = evento) when is_map_key(@siempre, tipo) do
    {asunto, texto} = @siempre[tipo]

    with %User{} = user <- Repo.get(User, evento.user_id) do
      mandar(
        user.email,
        asunto,
        cuerpo(
          texto,
          evento,
          "Si no fuiste tú, entra y cambia tu contraseña, y revisa tus sesiones abiertas en Configuración, Seguridad."
        )
      )
    end
  end

  # Al correo de antes: si alguien más lo cambió, la persona dueña se entera.
  def de_seguridad(%Evento{tipo: "correo", detalle: %{"antes" => antes}} = evento)
      when is_binary(antes) do
    with %User{email: nuevo} <- Repo.get(User, evento.user_id) do
      mandar(
        antes,
        "Cambió el correo de tu cuenta de Mapo",
        cuerpo(
          "El correo de tu cuenta de Mapo cambió de #{antes} a #{nuevo}.",
          evento,
          "Si no fuiste tú, alguien entró a tu cuenta: escribe al contacto del aviso de privacidad de Mapo."
        )
      )
    end
  end

  def de_seguridad(%Evento{tipo: "baja_programada"} = evento) do
    with %User{eliminar_en: %DateTime{} = cuando} = user <- Repo.get(User, evento.user_id) do
      mandar(
        user.email,
        "Tu cuenta de Mapo se borrará",
        cuerpo(
          "Pediste borrar tu cuenta de Mapo. Se borrará el #{dia(cuando)} (hora del centro de México); hasta entonces puedes cancelarlo en Configuración, Datos y cuenta.",
          evento,
          "Si no fuiste tú, entra, cancela el borrado y cambia tu contraseña."
        )
      )
    end
  end

  def de_seguridad(%Evento{tipo: "entrada", agente: agente} = evento) when is_binary(agente) do
    with %User{preferencias: %{aviso_entrada: true}} = user <- Repo.get(User, evento.user_id),
         false <- navegador_conocido?(evento) do
      mandar(
        user.email,
        "Entraron a tu cuenta desde un navegador nuevo",
        cuerpo(
          "Alguien entró a tu cuenta de Mapo desde un navegador que no se había usado en los últimos 90 días.",
          evento,
          "Si fuiste tú, no hace falta hacer nada. Si no, entra, cierra esa sesión en Configuración, Seguridad, y cambia tu contraseña. Este aviso se apaga en Configuración, Avisos."
        )
      )
    end
  end

  def de_seguridad(_evento), do: :ok

  # La primera entrada que registra la cuenta (recién creada, o la primera después
  # de que existe el registro) no avisa: no hay con qué comparar.
  defp navegador_conocido?(%Evento{} = e) do
    desde = DateTime.add(e.inserted_at, -90, :day)

    antes =
      from x in Evento,
        where: x.user_id == ^e.user_id and x.tipo == "entrada" and x.id != ^e.id,
        where: x.inserted_at >= ^desde

    not Repo.exists?(antes) or Repo.exists?(from x in antes, where: x.agente == ^e.agente)
  end

  @doc "Avisa a quien lo pidió que alguien abrió una sesión en su equipo."
  def sesion_nueva(sesion, team_nombre, %User{id: autor_id, email: autor}) do
    correos =
      Repo.all(
        from m in Membership,
          join: u in User,
          on: u.id == m.user_id,
          where: m.team_id == ^sesion.team_id and u.id != ^autor_id,
          where: fragment("(?->>'aviso_sesiones')::boolean", u.preferencias),
          select: u.email
      )

    for correo <- correos do
      mandar(
        correo,
        "Sesión nueva en #{team_nombre}",
        """
        #{autor} abrió la sesión "#{sesion.nombre}" en el equipo #{team_nombre} de Mapo.

        Este aviso se apaga en Configuración, Avisos.
        """
      )
    end

    :ok
  end

  @doc "Manda un reporte de un dato al contacto de la instalación, si hay uno."
  def reporte_nuevo(reporte, %User{email: email}) do
    case Application.get_env(:mapo, :contacto_privacidad) do
      contacto when is_binary(contacto) and contacto != "" ->
        mandar(contacto, "Reporte de un dato: #{reporte.fuente}", """
        #{email} reportó un dato que no cuadra.

        Fuente: #{reporte.fuente}
        Zona: #{reporte.zona || "sin decir"}

        #{reporte.descripcion}
        """)

      _ ->
        :ok
    end
  end

  defp cuerpo(texto, evento, cierre) do
    donde =
      [evento.agente && "Navegador: #{evento.agente}", evento.ip && "IP: #{evento.ip}"]
      |> Enum.filter(& &1)
      |> Enum.join("\n")

    """
    #{texto}

    Cuándo: #{dia(evento.inserted_at)}
    #{donde}

    #{cierre}
    """
  end

  defp dia(dt), do: dt |> DateTime.add(-6 * 3600) |> Calendar.strftime("%Y-%m-%d %H:%M")

  defp mandar(para, asunto, texto) do
    correo =
      new() |> to(para) |> Swoosh.Email.from(@remitente) |> subject(asunto) |> text_body(texto)

    if Application.get_env(:mapo, :avisos_en_linea, false) do
      Mailer.deliver(correo)
    else
      Task.start(fn -> Mailer.deliver(correo) end)
    end

    :ok
  end
end
