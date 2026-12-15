defmodule MapoWeb.MapaLive.CintaMeta do
  @moduledoc """
  La cinta del acetato "Meta" de /mapa (docs/producto/metas.md): elegir una
  plantilla y sus valores, y luego cada criterio por separado, con un botón para
  prenderlo o apagarlo de la intersección y otro para resaltarlo en el plano.
  Los eventos los atiende `MapoWeb.MapaLive.Index`.
  """

  use Phoenix.Component

  import MapoWeb.Cifras
  import MapoWeb.CoreComponents, only: [button: 1]

  alias MapoWeb.MapaLive.TablaMeta
  alias MapoWeb.Metas

  @doc "Lo que necesita `cinta/1`, de los assigns de la vista."
  def de_cinta(a) do
    %{
      plantilla: a.meta_plantilla && Metas.plantilla(a.meta_plantilla),
      valores: a.meta_valores,
      giro: a.meta_giro,
      punto: a.meta_punto,
      poniendo?: a.meta_poniendo?,
      resultado: a.meta_resultado,
      lugares: a.meta_lugares,
      tabla: a.meta_tabla,
      orden: a.meta_orden,
      fuera: a.meta_fuera,
      resalte: a.meta_resalte,
      conteo: a.meta_conteo,
      lista?: a.rubros_catalogo != nil,
      de_quien: de_quien(a.meta, a.mapa_abierto)
    }
  end

  attr :plantilla, :map, default: nil
  attr :valores, :map, required: true
  attr :giro, :string, default: ""
  attr :punto, :any, default: nil
  attr :poniendo?, :boolean, default: false
  attr :resultado, :map, default: nil
  attr :lugares, :list, default: []
  attr :tabla, :any, required: true
  attr :orden, :string, default: nil
  attr :fuera, :list, default: []
  attr :resalte, :string, default: nil
  attr :conteo, :map, default: nil
  attr :lista?, :boolean, default: false
  attr :de_quien, :map, default: %{}, doc: "en un cruce, de qué mapa viene cada criterio"

  def cinta(assigns) do
    ~H"""
    <div :if={@resultado} class="meta-resultado">
      <p class="meta-suma" data-lamina-nota>
        {suma(@resultado, @fuera, @conteo)}
      </p>

      <ul class="cinta-clases" aria-label="Qué se pinta">
        <li>
          <span
            class="muestra-peligro"
            style="--color: color-mix(in srgb, var(--f-seguridad) 60%, transparent)"
            aria-hidden="true"
          ></span>
          Cumplen todos los criterios prendidos
        </li>
        <li>
          <span
            class="muestra-peligro hueca punteada"
            style="--color: var(--f-seguridad)"
            aria-hidden="true"
          ></span>
          No se sabe: les falta un dato
        </li>
        <li :if={@resalte}>
          <span class="muestra-peligro hueca" style="--color: var(--text)" aria-hidden="true"></span>
          Cumplen el criterio resaltado
        </li>
      </ul>

      <ol class="meta-criterios">
        <li :for={c <- @resultado["criterios"]} class={c["id"] in @fuera && "apagado"}>
          <button
            type="button"
            class="meta-prender"
            phx-click="meta_criterio"
            phx-value-id={c["id"]}
            aria-pressed={to_string(c["id"] not in @fuera)}
          >
            <span class="meta-caja" aria-hidden="true"></span>
            <span data-lamina-nota={c["id"] not in @fuera}>{c["texto"]}</span>
          </button>
          <span :if={@de_quien[c["id"]]} class="meta-origen">De {@de_quien[c["id"]]}</span>
          <span class="meta-cifras num">
            sí {lugares(c["si"])}{grupo(c)} · no {cifra(c["no"]["lugares"])} · sin dato {cifra(
              c["sin_dato"]["lugares"]
            )}
          </span>
          <em :if={c["aviso"]} class="meta-aviso">{String.capitalize(c["aviso"])}.</em>
          <button
            type="button"
            class="meta-resaltar"
            phx-click="meta_resaltar"
            phx-value-id={c["id"]}
            aria-pressed={to_string(@resalte == c["id"])}
          >
            {if @resalte == c["id"], do: "Quitar resalte", else: "Resaltar"}
          </button>
        </li>
      </ol>

      <details class="meta-metodo">
        <summary>Cómo se calcula cada criterio</summary>
        <p :for={c <- @resultado["criterios"]}><b>{c["texto"]}.</b> {c["metodo"]}</p>
        <p :if={@plantilla}>{@plantilla.nota}</p>
      </details>
      <%!-- Para el mapo completo (lamina.js): solo lo que limita a la plantilla. --%>
      <p :if={@plantilla} hidden class="cinta-metodo">{@plantilla.nota}</p>

      <.button
        :if={@de_quien != %{}}
        type="button"
        phx-click="quitar_meta"
        class="boton meta-quitar"
      >
        Quitar el cruce
      </.button>
      <details :if={@de_quien == %{}} class="meta-armar">
        <summary>Cambiar la meta o sus valores</summary>
        <.formulario {assigns} />
      </details>

      <TablaMeta.tabla
        resultado={@resultado}
        fuera={@fuera}
        lugares={@lugares}
        tabla={@tabla}
        orden={@orden}
      />
    </div>

    <.formulario :if={is_nil(@resultado)} {assigns} />
    """
  end

  defp formulario(assigns) do
    ~H"""
    <form id="meta_form" phx-change="meta_cambiar" phx-submit="meta_calcular" class="meta-form">
      <label class="meta-campo">
        <span class="etiqueta">Meta</span>
        <select name="meta[plantilla]" class="cinta-control">
          <option value="" selected={is_nil(@plantilla)}>Elige una</option>
          {Phoenix.HTML.Form.options_for_select(
            Metas.opciones(),
            @plantilla && @plantilla.clave
          )}
        </select>
      </label>

      <p :if={is_nil(@plantilla)} class="cinta-texto">
        Cada meta arma sus criterios y pone los acetatos que la explican. Cada criterio va por separado: se prenden y apagan, nunca se suman en un puntaje.
      </p>

      <p :if={@plantilla} class="cinta-texto meta-pregunta">{@plantilla.pregunta}</p>

      <label :if={@plantilla && @plantilla.giro} class="meta-campo">
        <span class="etiqueta">{@plantilla.giro}</span>
        <input
          name="meta[giro]"
          value={@giro}
          maxlength="60"
          placeholder="cafetería, farmacia..."
          class="cinta-control"
          autocomplete="off"
        />
      </label>
      <button
        :if={@plantilla && @plantilla.giro && @lista?}
        type="button"
        class="enlace elegir-de-lista"
        popovertarget="menu-rubros-mapa"
        aria-haspopup="dialog"
      >
        Elegir de la lista
      </button>

      <div :if={@plantilla && @plantilla.punto} class="meta-campo meta-punto">
        <span class="etiqueta">{titulo_punto(@plantilla.punto)}</span>
        <span class="num">
          {if @punto,
            do: "#{cifra(elem(@punto, 0), 4)}, #{cifra(elem(@punto, 1), 4)}",
            else: "sin elegir"}
        </span>
        <.button type="button" phx-click="meta_punto" class="boton">
          {cond do
            @poniendo? -> "Toca el plano..."
            @punto -> "Moverlo"
            true -> "Elegir en el plano"
          end}
        </.button>
      </div>

      <label :for={c <- (@plantilla && @plantilla.criterios) || []} class="meta-campo">
        <span class="etiqueta">{c.etiqueta}</span>
        <select :if={c[:opciones]} name={"meta[valores][#{c.id}]"} class="cinta-control">
          <option :for={o <- c.opciones} value={o} selected={to_string(o) == @valores[c.id]}>
            {cifra(o)} m
          </option>
        </select>
        <input
          :if={!c[:opciones]}
          name={"meta[valores][#{c.id}]"}
          value={@valores[c.id]}
          inputmode="decimal"
          placeholder={if Metas.de_zona?(c), do: "la zona"}
          class="cinta-control meta-valor"
          autocomplete="off"
        />
      </label>

      <div :if={@plantilla} class="cinta-botones">
        <.button phx-disable-with="Calculando..." class="boton primario">
          {if @resultado, do: "Volver a calcular", else: "Calcular"}
        </.button>
        <.button :if={@resultado} type="button" phx-click="quitar_meta" class="boton">
          Quitar
        </.button>
      </div>
    </form>
    """
  end

  defp titulo_punto({:requerido, que}), do: "Dónde está " <> que
  defp titulo_punto({:opcional, que}), do: "Dónde está " <> que <> " (opcional)"

  defp lugares(%{"lugares" => n, "personas" => p}),
    do: "#{cifra(n)} (#{cifra(p)} #{if p == 1, do: "persona", else: "personas"})"

  defp grupo(%{"grupo_etiqueta" => e, "si" => %{"grupo" => g}}) when is_binary(e),
    do: ", #{cifra(g)} #{e}"

  defp grupo(_c), do: ""

  # De qué mapa viene cada criterio de un cruce; en las demás metas, `%{}`.
  defp de_quien(%{plantilla: "cruce", cruce: cruce}, mapa),
    do: MapoWeb.Mapas.Cruce.de_quien(cruce, mapa && mapa.origenes)

  defp de_quien(_meta, _mapa), do: %{}

  defp suma(resultado, fuera, conteo) do
    prendidos = length(resultado["criterios"]) - length(fuera)
    total = resultado["total"]

    cond do
      prendidos == 0 ->
        "Prende al menos un criterio para ver dónde se cumplen."

      true ->
        cuantos =
          if prendidos == 1,
            do: "el criterio prendido",
            else: "los #{prendidos} criterios prendidos"

        "Cumplen #{cuantos}: #{cifra(conteo.todos.lugares)} de #{cifra(total["lugares"])} AGEB y localidades, " <>
          "#{cifra(conteo.todos.personas)} de #{cifra(total["personas"])} personas." <>
          if(conteo.falta.lugares > 0,
            do:
              " En #{cifra(conteo.falta.lugares)} más (#{cifra(conteo.falta.personas)} personas) no se sabe: les falta un dato.",
            else: ""
          )
    end
  end
end
