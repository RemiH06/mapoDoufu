defmodule MapoWeb.ConfigLiveTest do
  use MapoWeb.ConnCase, async: true

  alias Mapo.Accounts
  alias Mapo.Accounts.{Scope, Seguridad}
  import Phoenix.LiveViewTest
  import Mapo.AccountsFixtures

  describe "la página" do
    test "abre en Cuenta con la barra de apartados", %{conn: conn} do
      {:ok, lv, html} = conn |> log_in_user(user_fixture()) |> live(~p"/configuracion")

      assert html =~ "Seguridad"
      assert html =~ "Cifras y fechas"
      assert render(lv) =~ "Cambiar correo"
    end

    test "un apartado que no existe abre Cuenta", %{conn: conn} do
      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/configuracion/nada")
      assert has_element?(lv, "#email_form")
    end

    test "pide haber entrado", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/configuracion/cuenta")
    end

    test "la ruta de antes lleva a la nueva", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> get(~p"/users/settings")
      assert redirected_to(conn) == ~p"/configuracion/cuenta"
    end

    test "sin modo sudo se ve, pero el correo y la contraseña piden volver a entrar", %{
      conn: conn
    } do
      hace_rato = DateTime.add(DateTime.utc_now(:second), -11, :minute)
      conn = log_in_user(conn, user_fixture(), token_authenticated_at: hace_rato)

      {:ok, lv, html} = live(conn, ~p"/configuracion/cuenta")
      assert html =~ "Volver a entrar"
      assert html =~ "/users/log-in?volver=cuenta"
      refute has_element?(lv, "#email_form")

      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")
      refute has_element?(lv, "#password_form")
    end
  end

  describe "correo" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "manda el enlace al correo nuevo", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/cuenta")

      result =
        lv
        |> form("#email_form", %{"user" => %{"email" => unique_user_email()}})
        |> render_submit()

      assert result =~ "Se envió un enlace de confirmación"
      assert Accounts.get_user_by_email(user.email)
    end

    test "dice qué está mal", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/cuenta")

      assert lv
             |> element("#email_form")
             |> render_change(%{"user" => %{"email" => "con espacios"}}) =~
               "debe tener un signo @ y sin espacios"

      assert lv |> form("#email_form", %{"user" => %{"email" => user.email}}) |> render_submit() =~
               "no cambió"
    end
  end

  describe "contraseña" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "la cambia y regresa a Seguridad", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")
      nueva = valid_user_password()

      form =
        form(lv, "#password_form", %{
          "user" => %{
            "email" => user.email,
            "password" => nueva,
            "password_confirmation" => nueva
          }
        })

      render_submit(form)
      conn2 = follow_trigger_action(form, conn)

      assert redirected_to(conn2) == ~p"/configuracion/seguridad"
      assert get_session(conn2, :user_token) != get_session(conn, :user_token)
      assert Accounts.get_user_by_email_and_password(user.email, nueva)
    end

    test "dice qué está mal", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")

      result =
        lv
        |> form("#password_form", %{
          "user" => %{"password" => "muy corta", "password_confirmation" => "otra"}
        })
        |> render_submit()

      assert result =~ "debe tener al menos 12 caracteres"
      assert result =~ "no coincide con la contraseña"
    end
  end

  describe "confirmar el correo nuevo" do
    setup %{conn: conn} do
      user = user_fixture()
      email = unique_user_email()

      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_update_email_instructions(%{user | email: email}, user.email, url)
        end)

      %{conn: log_in_user(conn, user), token: token, email: email, user: user}
    end

    test "con el enlace de siempre, una sola vez", %{
      conn: conn,
      user: user,
      token: token,
      email: email
    } do
      {:error, {:live_redirect, %{to: path, flash: flash}}} =
        live(conn, ~p"/users/settings/confirm-email/#{token}")

      assert path == ~p"/configuracion/cuenta"
      assert flash["info"] == "Correo cambiado con éxito."

      assert_received {:email,
                       %{subject: "Cambió el correo de tu cuenta de Mapo", to: [{"", antes}]}}

      assert antes == user.email
      refute Accounts.get_user_by_email(user.email)
      assert Accounts.get_user_by_email(email)

      {:error, {:live_redirect, %{flash: flash}}} =
        live(conn, ~p"/users/settings/confirm-email/#{token}")

      assert flash["error"] =~ "no es válido o ya expiró"
    end
  end

  describe "preferencias" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "accesibilidad: se guarda en la cuenta y se avisa a la página", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/apariencia")

      lv
      |> form("#pref_accesibilidad", %{
        "preferencias" => %{
          "movimiento" => "reducido",
          "contraste" => "normal",
          "daltonismo" => "true"
        }
      })
      |> render_change()

      assert_push_event(lv, "mapo:preferencias", %{
        "movimiento" => "reducido",
        "daltonismo" => "si",
        "contraste" => nil
      })

      p = Accounts.get_user!(user.id).preferencias
      assert p.movimiento == "reducido"
      assert p.daltonismo
      assert p.contraste == "normal"

      # Y en la siguiente página ya llegan en <html>.
      html = conn |> get(~p"/configuracion/apariencia") |> html_response(200)
      assert html =~ ~s(data-movimiento="reducido")
      assert html =~ ~s(data-daltonismo="si")
      refute html =~ "data-contraste"
    end

    test "un valor que no existe no se guarda", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/apariencia")

      assert render_change(lv, "preferencias", %{"preferencias" => %{"contraste" => "neón"}}) =~
               "No se pudo guardar"

      assert Accounts.get_user!(user.id).preferencias.contraste == "normal"
    end

    test "cifras y fechas cambian lo que arma el servidor", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/configuracion/formato")
      assert html =~ "1,385,629.5 habitantes"

      html =
        lv
        |> form("#pref_formato", %{"preferencias" => %{"cifras" => "punto", "fechas" => "iso"}})
        |> render_change()

      assert html =~ "1.385.629,5 habitantes"
      assert html =~ Date.to_iso8601(Date.utc_today())
      assert_push_event(lv, "mapo:preferencias", %{"cifras" => "punto"})
    end
  end

  describe "ayuda" do
    setup %{conn: conn}, do: %{conn: log_in_user(conn, user_fixture())}

    test "fecha de carga de cada fuente, o que no se pudo consultar", %{conn: conn} do
      Req.Test.stub(Mapo.MapoCore, fn conn ->
        tabla = conn.query_params["tabla"]

        Req.Test.json(conn, %{
          "tabla" => tabla,
          "cargada" => if(tabla == "shf", do: nil, else: "2026-11-03")
        })
      end)

      {:ok, lv, _html} = live(conn, ~p"/configuracion/ayuda")
      html = render_async(lv)

      assert html =~ "Preguntas frecuentes"
      assert html =~ "DENUE, negocios (INEGI)"
      assert html =~ "3 de noviembre de 2026"
      assert html =~ "sin cargar"
      assert html =~ "Business Source License 1.1"
    end

    test "si mapo_core no responde, lo dice", %{conn: conn} do
      Req.Test.stub(Mapo.MapoCore, &Req.Test.transport_error(&1, :econnrefused))

      {:ok, lv, _html} = live(conn, ~p"/configuracion/ayuda")
      # MapoCore.carga/1 regresa nil sin respuesta: cada fuente queda "sin cargar".
      assert render_async(lv) =~ "sin cargar"
    end
  end

  describe "volver a entrar desde la configuración" do
    test "regresa al apartado de donde venía", %{conn: conn} do
      user = user_fixture() |> set_password()

      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{
            "email" => user.email,
            "password" => valid_user_password(),
            "volver" => "seguridad"
          }
        })

      assert redirected_to(conn) == ~p"/configuracion/seguridad"
    end

    test "a un lugar que no es un apartado, no", %{conn: conn} do
      user = user_fixture() |> set_password()

      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{
            "email" => user.email,
            "password" => valid_user_password(),
            "volver" => "//otro.sitio"
          }
        })

      assert redirected_to(conn) == ~p"/"
    end
  end

  describe "seguridad" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "activar el segundo factor muestra el QR, pide un código y enseña los diez de recuperación",
         %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")

      html = lv |> element("button", "Activar segundo factor") |> render_click()
      assert html =~ "<svg"
      [clave] = Regex.run(~r/class="config-clave">([A-Z2-7 ]+)</, html, capture: :all_but_first)
      secreto = clave |> String.replace(" ", "") |> Base.decode32!(padding: false)

      assert lv |> form("#totp_activar", %{"totp" => %{"codigo" => "000000"}}) |> render_submit() =~
               "no coincide"

      html =
        lv
        |> form("#totp_activar", %{"totp" => %{"codigo" => NimbleTOTP.verification_code(secreto)}})
        |> render_submit()

      assert html =~ "Códigos de recuperación"
      assert length(Regex.scan(~r/<li>[a-z2-7]{5}-[a-z2-7]{5}<\/li>/, html)) == 10
      assert html =~ "Activó el segundo factor"
      assert Seguridad.totp_activo?(Accounts.get_user!(user.id))

      html = lv |> element("button", "Ya los guardé") |> render_click()
      assert html =~ "Te quedan"
      refute html =~ "config-codigos"
    end

    test "lista las sesiones y cierra otra, no la propia", %{conn: conn, user: user} do
      Accounts.generate_user_session_token(user, %{
        ip: "200.1.2.3",
        agente: "Mozilla/5.0 (Android 14) Chrome/131.0"
      })

      {:ok, lv, html} = live(conn, ~p"/configuracion/seguridad")
      assert html =~ "Chrome en Android"
      assert html =~ "200.1.2.3"
      assert html =~ "Esta"

      html = lv |> element("#sesiones-abiertas button[phx-click=cerrar_sesion]") |> render_click()
      refute html =~ "200.1.2.3"
      assert html =~ "Cerró otra sesión"
      assert [_] = Seguridad.list_sesiones(Scope.for_user(user))
    end

    test "sin modo sudo no se puede activar", %{user: user} do
      hace_rato = DateTime.add(DateTime.utc_now(:second), -11, :minute)
      conn = log_in_user(build_conn(), user, token_authenticated_at: hace_rato)

      {:ok, lv, html} = live(conn, ~p"/configuracion/seguridad")
      assert html =~ "Para activarlo hay que confirmar que eres tú"
      refute has_element?(lv, "button", "Activar segundo factor")
      assert render_click(lv, "totp_empezar", %{}) =~ "vuelve a entrar"
    end
  end

  describe "passkeys" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "agregar una pasa por el dispositivo, queda en la lista y se puede renombrar y quitar",
         %{conn: conn, user: user} do
      {:ok, lv, html} = live(conn, ~p"/configuracion/seguridad")
      assert html =~ "Agregar passkey"

      lv |> element("#passkeys") |> render_hook("passkey_empezar", %{})
      assert_reply lv, %{opciones: opciones}
      assert opciones.rp.id == "localhost"

      {_a, params} = Mapo.AutenticadorFalso.crear(Mapo.AutenticadorFalso.nuevo(), opciones)
      html = lv |> element("#passkeys") |> render_hook("passkey_crear", params)

      assert html =~ "Passkey agregada"
      assert html =~ "Agregó una passkey"
      [pk] = Mapo.Accounts.Passkeys.list(user)
      # Recién agregada abre el nombre para cambiarlo
      assert has_element?(lv, "#passkey-nombre-#{pk.id}")

      html =
        lv
        |> form("#passkey-nombre-#{pk.id}", %{"passkey" => %{"nombre" => "Teléfono"}})
        |> render_submit()

      assert html =~ "Teléfono"
      assert html =~ "sin usar"

      html = lv |> element("#passkey-#{pk.id} button", "Quitar") |> render_click()
      assert html =~ "Passkey quitada"
      assert html =~ "Quitó una passkey (Teléfono)"
      assert Mapo.Accounts.Passkeys.list(user) == []
    end

    test "si el navegador falla o se cancela, lo dice", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")

      assert lv
             |> element("#passkeys")
             |> render_hook("passkey_fallo", %{"motivo" => "NotAllowedError"}) =~
               "Se canceló o pasó el tiempo"
    end

    test "una respuesta sin reto no agrega nada", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/seguridad")

      assert lv |> element("#passkeys") |> render_hook("passkey_crear", %{}) =~
               "No se pudo agregar"

      assert Mapo.Accounts.Passkeys.list(user) == []
    end

    test "sin modo sudo no se agrega", %{user: user} do
      hace_rato = DateTime.add(DateTime.utc_now(:second), -11, :minute)
      conn = log_in_user(build_conn(), user, token_authenticated_at: hace_rato)

      {:ok, lv, html} = live(conn, ~p"/configuracion/seguridad")
      assert html =~ "Para agregar o quitar una hay que confirmar que eres tú"
      refute has_element?(lv, "button", "Agregar passkey")

      lv |> element("#passkeys") |> render_hook("passkey_empezar", %{})
      assert_reply lv, reply
      assert reply == %{}
    end
  end

  describe "avisos, uso, datos y reportes" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "los avisos opcionales se prenden y se apagan", %{conn: conn, user: user} do
      {:ok, lv, html} = live(conn, ~p"/configuracion/avisos")
      assert html =~ "Esos no se apagan"

      lv
      |> form("#pref_avisos", %{
        "preferencias" => %{"aviso_entrada" => "false", "aviso_sesiones" => "true"}
      })
      |> render_change()

      p = Accounts.get_user!(user.id).preferencias
      refute p.aviso_entrada
      assert p.aviso_sesiones
    end

    test "cuota y uso", %{conn: conn, user: user} do
      Mapo.TeamsFixtures.team_fixture(Scope.for_user(user), %{name: "Equipo de uso"})
      {:ok, _lv, html} = live(conn, ~p"/configuracion/uso")
      assert html =~ "Equipo de uso"
      assert html =~ "0.0 MB de 500.0 MB"
      assert html =~ "Marcas que pusiste"
    end

    test "descargar mis datos", %{conn: conn, user: user} do
      conn = get(conn, ~p"/configuracion/exportar")
      assert [disp] = get_resp_header(conn, "content-disposition")
      assert disp =~ "mapo-mi-cuenta-"
      assert Jason.decode!(conn.resp_body)["cuenta"]["correo"] == user.email
    end

    test "borrar la cuenta pide el correo, avisa arriba y se cancela", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/configuracion/datos")

      assert lv
             |> form("#baja_form", %{"baja" => %{"correo" => "otro@example.com"}})
             |> render_submit() =~
               "no coincide"

      refute Accounts.get_user!(user.id).eliminar_en

      html =
        lv
        |> form("#baja_form", %{"baja" => %{"correo" => String.upcase(user.email)}})
        |> render_submit()

      assert html =~ "Tu cuenta se borrará el"
      assert html =~ "aviso-baja"
      assert Accounts.get_user!(user.id).eliminar_en

      html = lv |> element("button", "No borrar mi cuenta") |> render_click()
      refute html =~ "aviso-baja"
      refute Accounts.get_user!(user.id).eliminar_en

      assert Enum.map(Seguridad.list_eventos(Scope.for_user(user)), & &1.tipo) == [
               "baja_cancelada",
               "baja_programada"
             ]
    end

    test "reportar un dato", %{conn: conn, user: user} do
      Req.Test.stub(Mapo.MapoCore, &Req.Test.json(&1, %{"cargada" => "2026-11-03"}))
      {:ok, lv, _html} = live(conn, ~p"/configuracion/ayuda")

      assert lv
             |> form("#reporte_form", %{
               "reporte" => %{"fuente" => "DENUE, negocios (INEGI)", "descripcion" => "corto"}
             })
             |> render_submit() =~
               "de 10 a 4,000 caracteres"

      lv
      |> form("#reporte_form", %{
        "reporte" => %{
          "fuente" => "DENUE, negocios (INEGI)",
          "zona" => "14039",
          "descripcion" => "La farmacia de la esquina cerró en 2023."
        }
      })
      |> render_submit()

      assert [%{zona: "14039"}] = Mapo.Reportes.list_del_usuario(Scope.for_user(user))
      {:ok, _lv, html} = live(conn, ~p"/configuracion/datos")
      assert html =~ "Mis reportes de datos"
    end
  end
end
