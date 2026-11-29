defmodule MapoWeb.UserSessionHTML do
  @moduledoc "El segundo paso al entrar con segundo factor (sesión 29j)."

  use MapoWeb, :html

  attr :volver, :string, default: nil

  @doc "El formulario oculto que el JS de passkeys llena con la firma y manda."
  def passkey_form(assigns) do
    ~H"""
    <form data-passkey-form method="post" action={~p"/users/passkey"} hidden>
      <input type="hidden" name="_csrf_token" value={Phoenix.Controller.get_csrf_token()} />
      <input
        :for={c <- ~w(rawId authenticatorData signature clientDataJSON userHandle)}
        type="hidden"
        name={"passkey[#{c}]"}
        value=""
      />
      <input :if={@volver} type="hidden" name="passkey[volver]" value={@volver} />
    </form>
    """
  end

  def segundo_paso(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="doc pegado mx-auto max-w-md" aria-labelledby="t-segundo">
        <header class="doc-cab">
          <h1 id="t-segundo">Segundo paso</h1>
          <span class="doc-tipo">Ficha de acceso</span>
        </header>

        <div class="doc-seccion">
          <.form
            for={%{}}
            as={:segundo}
            id="segundo_paso_form"
            action={~p"/users/segundo-paso"}
            class="grid gap-3"
          >
            <.input
              name="segundo[codigo]"
              value=""
              type="text"
              label="Código de tu app (6 cifras) o uno de recuperación"
              autocomplete="one-time-code"
              inputmode="text"
              spellcheck="false"
              autofocus
              required
            />
            <div class="doc-botones">
              <.button variant="primary">Entrar</.button>
            </div>
          </.form>

          <div
            :if={@passkeys?}
            id="segundo-passkey"
            class="grid gap-3"
            data-passkey-estatico
            data-para="segundo"
            data-rp={Mapo.Accounts.Passkeys.rp_id()}
            hidden
          >
            <p>O usa una de tus passkeys, sin escribir código.</p>
            <.passkey_form />
            <div class="doc-botones">
              <.button type="button" data-passkey-boton>Usar una passkey</.button>
            </div>
            <p data-passkey-error class="nota" role="alert" hidden></p>
          </div>

          <p class="secundario">
            Si perdiste el teléfono, usa uno de los códigos de recuperación que guardaste al
            activar el segundo factor; cada uno sirve una vez.
          </p>
        </div>
      </section>
    </Layouts.app>
    """
  end
end
