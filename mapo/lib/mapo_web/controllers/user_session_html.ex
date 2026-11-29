defmodule MapoWeb.UserSessionHTML do
  @moduledoc "El segundo paso al entrar con segundo factor (sesión 29j)."

  use MapoWeb, :html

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
