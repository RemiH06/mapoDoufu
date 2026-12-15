defmodule Mapo.Accounts.Exportar do
  @moduledoc """
  Todo lo que Mapo guarda de una cuenta, en un JSON para descargar (sesión 29j,
  derecho de acceso del aviso de privacidad). Lo del equipo que no es suyo (marcas
  de otras personas, capas que subió otra persona) no va: es del equipo.

  Nunca van la contraseña ni el secreto del segundo factor ni los códigos de
  recuperación, ni siquiera como hash: solo si el segundo factor está activo.
  """

  import Ecto.Query, warn: false

  alias Mapo.Accounts.{Evento, Scope, User, UserToken}
  alias Mapo.Capas.Capa
  alias Mapo.Mapas.Mapa
  alias Mapo.Notas.NotaPerfil
  alias Mapo.Repo
  alias Mapo.Reportes.Reporte
  alias Mapo.Sesiones.{Anotacion, Sesion}
  alias Mapo.Teams.{Membership, Team}

  @doc """
  Cuánto ocupa la cuenta, para "Cuota y uso": cada equipo con lo que gastó en
  datos propios (la cuota es por equipo) y cuántas marcas, notas y capas son suyas.
  """
  def resumen(%Scope{user: %User{id: id}}) do
    cuantas = fn schema -> Repo.aggregate(from(x in schema, where: x.user_id == ^id), :count) end

    %{
      equipos:
        Repo.all(
          from t in Team,
            join: m in Membership,
            on: m.team_id == t.id and m.user_id == ^id,
            left_join: c in Capa,
            on: c.team_id == t.id,
            group_by: [t.id, t.name, m.role],
            order_by: t.name,
            select: %{
              nombre: t.name,
              rol: m.role,
              bytes: type(coalesce(sum(c.tamano_bytes), 0), :integer)
            }
        ),
      marcas: cuantas.(Anotacion),
      notas: cuantas.(NotaPerfil),
      capas: cuantas.(Capa),
      mapas: cuantas.(Mapa)
    }
  end

  def datos(%Scope{user: %User{} = user}, ahora \\ DateTime.utc_now(:second)) do
    id = user.id

    %{
      "generado" => ahora,
      "aviso" =>
        "Datos de tu cuenta en Mapo. Las marcas y notas van con su equipo; las capas, solo las que subiste tú (sin sus renglones).",
      "cuenta" => %{
        "correo" => user.email,
        "creada" => user.inserted_at,
        "confirmada" => user.confirmed_at,
        "zona_en_la_que_opera" => user.zona_operacion,
        "preferencias" => Map.from_struct(user.preferencias),
        "segundo_factor_activo" => is_binary(user.totp_secreto),
        "segundo_factor_desde" => user.totp_desde,
        "passkeys" =>
          Enum.map(
            Mapo.Accounts.Passkeys.list(user),
            &%{"nombre" => &1.nombre, "agregada" => &1.inserted_at, "usada" => &1.usada_en}
          ),
        "se_borra_el" => user.eliminar_en
      },
      "equipos" =>
        Repo.all(
          from m in Membership,
            join: t in Team,
            on: t.id == m.team_id,
            where: m.user_id == ^id,
            order_by: t.name,
            select: %{"equipo" => t.name, "rol" => m.role, "desde" => m.inserted_at}
        ),
      "marcas" =>
        from(a in Anotacion,
          join: s in Sesion,
          on: s.id == a.sesion_id,
          join: t in Team,
          on: t.id == s.team_id,
          where: a.user_id == ^id,
          order_by: [a.inserted_at, a.id],
          select: {a, s.nombre, t.name}
        )
        |> Repo.all()
        |> Enum.map(fn {a, sesion, equipo} ->
          %{
            "equipo" => equipo,
            "sesion" => sesion,
            "forma" => a.forma,
            "texto" => a.texto,
            "detalle" => a.detalle,
            "radio_m" => a.radio_m,
            "geometria" => a.geom && Geo.JSON.encode!(a.geom),
            "creada" => a.inserted_at
          }
        end),
      "notas_de_perfil" =>
        Repo.all(
          from n in NotaPerfil,
            join: t in Team,
            on: t.id == n.team_id,
            where: n.user_id == ^id,
            order_by: [n.inserted_at, n.id],
            select: %{
              "equipo" => t.name,
              "zona" => n.zona,
              "documento" => n.documento,
              "texto" => n.texto,
              "creada" => n.inserted_at
            }
        ),
      "capas_que_subiste" =>
        Repo.all(
          from c in Capa,
            join: t in Team,
            on: t.id == c.team_id,
            where: c.user_id == ^id,
            order_by: [c.inserted_at, c.id],
            select: %{
              "equipo" => t.name,
              "nombre" => c.nombre,
              "archivo" => c.archivo,
              "tipo" => c.tipo,
              "renglones" => c.num_filas,
              "bytes" => c.tamano_bytes,
              "subida" => c.inserted_at
            }
        ),
      "mapas_guardados" =>
        Repo.all(
          from m in Mapa,
            left_join: t in Team,
            on: t.id == m.team_id,
            where: m.user_id == ^id,
            order_by: [m.inserted_at, m.id],
            select: %{
              "nombre" => m.nombre,
              "vista" => m.vista,
              "parametros" => m.params,
              "fuentes_cargadas" => m.versiones,
              "salio_de" => m.origenes,
              "sigue_a" => m.sigue["nombre"],
              "equipo" => t.name,
              "creado" => m.inserted_at,
              "guardado" => m.updated_at
            }
        ),
      "sesiones_abiertas" =>
        Repo.all(
          from t in UserToken,
            where: t.user_id == ^id and t.context == "session",
            order_by: [desc: t.inserted_at],
            select: %{"desde" => t.inserted_at, "navegador" => t.agente, "ip" => t.ip}
        ),
      "registro_de_actividad" =>
        Repo.all(
          from e in Evento,
            where: e.user_id == ^id,
            order_by: [desc: e.inserted_at, desc: e.id],
            select: %{
              "cuando" => e.inserted_at,
              "que" => e.tipo,
              "detalle" => e.detalle,
              "ip" => e.ip,
              "navegador" => e.agente
            }
        ),
      "reportes_de_datos" =>
        Repo.all(
          from r in Reporte,
            where: r.user_id == ^id,
            order_by: [r.inserted_at, r.id],
            select: %{
              "fuente" => r.fuente,
              "zona" => r.zona,
              "descripcion" => r.descripcion,
              "estado" => r.estado,
              "enviado" => r.inserted_at
            }
        )
    }
  end
end
