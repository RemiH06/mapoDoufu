defmodule MapoWeb.Matriz do
  @moduledoc """
  La matriz de una plantilla de /mapa (`MapoWeb.Cotejo`): zonas por columnas, cada
  celda con su clase y su cifra. Con `ligada`, los municipios se eligen y se
  ocultan (`MapoWeb.MapaLive.Municipios`); la zona entera y las fijas, no.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras
  import MapoWeb.Iconos, only: [icono: 1]

  alias MapoWeb.Cotejo

  # El id de un municipio es su clave; los demás son "zona" y "fija-...".
  @municipio ~r/\A\d{5}\z/

  attr :id, :string, required: true
  attr :titulo, :string, required: true, doc: "el caption, para lectores de pantalla"
  attr :columnas, :list, required: true, doc: "`%{clave, corto, titulo, inactiva}`"
  attr :filas, :list, required: true, doc: "`%{id, nombre, nota, gente, celdas, fija}`"
  attr :activa, :string, default: nil
  attr :ligada, :any, default: nil, doc: "lo elegido y lo oculto, si los municipios se eligen"

  @doc "Zonas por columnas: cada celda con su clase y su cifra."
  def matriz(assigns) do
    %{filas: filas, ligada: ligada} = assigns
    filas = if ligada, do: Enum.reject(filas, &(&1.id in ligada.ocultas)), else: filas
    municipios = if ligada, do: for(f <- filas, f.id =~ @municipio, do: f.id), else: []

    assigns =
      assign(assigns,
        filas: filas,
        municipios: municipios,
        elegidas: if(ligada, do: ligada.elegidas, else: [])
      )

    ~H"""
    <div class="cotejo-matriz" tabindex="0" role="region" aria-label={@titulo}>
      <table id={@id} class={@municipios != [] && "tabla-ligada"}>
        <caption class="sr-only">{@titulo}</caption>

        <thead>
          <tr>
            <th scope="col" class="cotejo-zona">
              <label :if={@municipios != []}>
                <input
                  type="checkbox"
                  id="municipios-todas"
                  checked={Enum.all?(@municipios, &(&1 in @elegidas))}
                  phx-click="muni_todas"
                  aria-label="Elegir todos los municipios"
                /> Zona
              </label>
              <span :if={@municipios == []}>Zona</span>
            </th>

            <th scope="col" class="cotejo-gente">Gente</th>

            <th :for={c <- @columnas} scope="col" class={@activa == c.clave && "activa"}>
              <button
                type="button"
                phx-click="ver"
                phx-value-clave={c.clave}
                aria-pressed={to_string(@activa == c.clave)}
                aria-label={"Ver #{c.titulo}"}
                title={c.titulo}
                disabled={Map.get(c, :inactiva, false)}
              >
                <.icono nombre={c.clave} /> <span>{c.corto}</span>
                <small :if={Map.get(c, :unidad)}>{c.unidad}</small>
              </button>
            </th>
          </tr>
        </thead>

        <tbody>
          <tr
            :for={f <- @filas}
            id={"#{@id}-#{f.id}"}
            class={[f.id == "zona" && "total", f.id in @elegidas && "elegida"]}
          >
            <th scope="row" class="cotejo-zona">
              <label :if={f.id in @municipios}>
                <input
                  type="checkbox"
                  id={"elegir-#{f.id}"}
                  checked={f.id in @elegidas}
                  phx-click="muni_elegir"
                  phx-value-clave={f.id}
                /> {f.nombre}
              </label>
              <span :if={f.id not in @municipios}>{f.nombre}</span>
              <small :if={f.nota}>{f.nota}</small>
              <button
                :if={Map.get(f, :fija)}
                type="button"
                class="cotejo-quitar"
                phx-click="soltar"
                phx-value-clave={f.fija}
                aria-label={"Quitar #{f.nombre} de la matriz"}
              >
                ×
              </button>
            </th>

            <td class="cotejo-gente num" title={f.gente && "#{cifra(f.gente)} personas"}>
              {if f.gente, do: Cotejo.corta(f.gente), else: "sin dato"}
            </td>

            <td
              :for={c <- @columnas}
              data-clase={f.celdas[c.clave].clase}
              data-color={f.celdas[c.clave].color}
              data-estado={Cotejo.estado(f.celdas[c.clave])}
              class={@activa == c.clave && "activa"}
              title={f.celdas[c.clave].titulo}
            >
              <b class="num">{f.celdas[c.clave].cifra}</b>
              <small :if={f.celdas[c.clave].corto}>{f.celdas[c.clave].corto}</small>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end
end
