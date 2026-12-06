defmodule MapoWeb.PerfilFicha do
  @moduledoc """
  La ficha A4 de una zona (docs/producto/perfil.md, "Ficha A4"): el perfil en una
  hoja imprimible. Seis cifras, dos o tres datos de cada documento con de quién son,
  lo que falta dicho como falta y las fuentes con su periodo. Va dentro de
  `/perfil`, oculta en pantalla: "Ficha A4" abre el diálogo de imprimir del
  navegador (o guardar como PDF) y la hoja de estilos de impresión deja solo esto.
  Ningún dato se resume en un puntaje.
  """

  use MapoWeb, :html

  import MapoWeb.Cifras, only: [cifra: 1, cifra: 2, pesos: 1, mes: 1]
  import MapoWeb.PerfilDocumentos, only: [gente: 2, superficie: 1, vivienda: 2, pct: 1]

  alias MapoWeb.Cita
  alias MapoWeb.PerfilDocumentos
  alias MapoWeb.PerfilLive.Citas

  @doc "El botón de la cabeza de `/perfil` que imprime la ficha."
  def boton(assigns) do
    ~H"""
    <button
      id="ficha-imprimir"
      type="button"
      class="enlace"
      phx-click={JS.dispatch("mapo:imprimir", detail: %{id: "ficha-a4"})}
    >
      Ficha A4
    </button>
    """
  end

  attr :perfil, :map, required: true

  def ficha(assigns) do
    renglones = renglones(assigns.perfil)
    zona = assigns.perfil["zona"]
    enlace = Cita.enlace("/perfil?" <> MapoWeb.ZonaSelector.query(zona: zona["clave"]))

    faltas =
      for r <- renglones, {etiqueta, nil} <- r.datos, do: "#{etiqueta} (#{r.titulo})"

    fuentes =
      renglones
      |> Enum.flat_map(&Citas.de(assigns.perfil, &1.clave, enlace))
      |> Enum.map(& &1.corta)
      |> Enum.uniq()

    assigns =
      assign(assigns,
        renglones: renglones,
        faltas: faltas,
        fuentes: fuentes,
        enlace: enlace,
        zona: zona,
        d: assigns.perfil["demografia"],
        hoy: Cita.hoy() |> MapoWeb.Cifras.fecha()
      )

    ~H"""
    <article id="ficha-a4" class="ficha-a4" aria-label="Ficha A4 de la zona">
      <header>
        <p class="ficha-a4-sello">Mapo · Perfil de zona · {@hoy}</p>
        <h1>{@zona["nombre"]}</h1>
        <p :if={municipios(@zona) != ""} class="ficha-a4-municipios">{municipios(@zona)}</p>
      </header>

      <dl class="ficha-a4-cifras">
        <div>
          <dt>Personas</dt>
          <dd>{gente(@d, "pobtot")}</dd>
        </div>
        <div>
          <dt>Por km²</dt>
          <dd>{gente(@d, "densidad")}</dd>
        </div>
        <div>
          <dt>Superficie</dt>
          <dd>{superficie(@zona["km2"])}</dd>
        </div>
        <div>
          <dt>Escolaridad</dt>
          <dd>{if @d && @d["graproes"], do: "#{cifra(@d["graproes"], 1)} años", else: "sin dato"}</dd>
        </div>
      </dl>
      <p :if={@d && @d["estimada"]} class="ficha-a4-estimada">
        Gente y viviendas estimadas (≈) desde las manzanas del censo{if @d["error_pct"],
          do: ": en zonas de este tamaño fallan por ±#{round(@d["error_pct"])} %",
          else: ": con menos de 100 personas ninguna cifra del censo es de fiar"}.
      </p>

      <table class="ficha-a4-tabla">
        <thead>
          <tr>
            <th scope="col">Documento</th>
            <th scope="col">Qué dice</th>
            <th scope="col">De quién</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={r <- @renglones}>
            <th scope="row">{r.titulo}</th>
            <td>
              <ul>
                <li :for={{etiqueta, valor} <- r.datos} class={is_nil(valor) && "falta"}>
                  {etiqueta}: <b>{valor || "sin dato"}</b>
                </li>
              </ul>
            </td>
            <td>
              <PerfilDocumentos.nivel :if={r.de} perfil={@perfil} de={r.de} />
              <p :if={is_nil(r.de)} class="nivel">Cada apartado dice el suyo</p>
            </td>
          </tr>
        </tbody>
      </table>

      <section :if={@faltas != []} class="ficha-a4-faltas">
        <h2>Lo que falta</h2>
        <p>{Enum.join(@faltas, "; ")}.</p>
      </section>

      <section class="ficha-a4-fuentes">
        <h2>Fuentes</h2>
        <ul>
          <li :for={f <- @fuentes}>{f}</li>
        </ul>
      </section>

      <footer>
        Ningún dato se resume en un puntaje: cada uno va con su fuente y su nivel. Perfil completo,
        con métodos y notas: {@enlace}. Mapa base del perfil: © colaboradores de OpenStreetMap.
      </footer>
    </article>
    """
  end

  defp municipios(%{"municipios" => [_, _ | _] = ms}),
    do:
      "#{length(ms)} municipios: " <>
        Enum.map_join(Enum.take(ms, 8), ", ", & &1["nombre"]) <>
        if(length(ms) > 8, do: "...", else: "")

  defp municipios(%{"municipios" => [m], "entera" => false}), do: "En #{m["nombre"]}"
  defp municipios(_zona), do: ""

  # Cada documento con lo que más se pregunta de él. Un valor `nil` es una falta: se
  # imprime "sin dato" y se lista abajo.
  defp renglones(p) do
    titulos = Map.new(PerfilDocumentos.documentos(), fn {c, t, _, _} -> {c, t} end)

    [
      {"demografia", "zona", demografia(p)},
      {"vivienda", "zona", vivienda_datos(p)},
      {"servicios", "zona", servicios(p["servicios"])},
      {"comercio", "zona", comercio(p)},
      {"consumo", "estado", consumo(p["consumo"])},
      {"seguridad", "municipios", seguridad(p["seguridad"])},
      {"laboral", "municipios", laboral(p["empleo_formal"])},
      {"hacienda", "municipios", hacienda(p["hacienda"])},
      {"calle", "zona", calle(p["calle"])},
      {"ambiente", nil, ambiente(p)}
    ]
    |> Enum.map(fn {clave, de, datos} ->
      %{clave: clave, titulo: titulos[clave], de: de, datos: datos}
    end)
  end

  defp demografia(p) do
    d = p["demografia"]

    [
      {"Sin derechohabiencia a salud", d && d["sin_salud_pct"] && pct(d["sin_salud_pct"])},
      {"Nacidos en otro estado", d && d["nacidos_fuera_pct"] && pct(d["nacidos_fuera_pct"])},
      {"AGEB con rezago social alto o muy alto", grados_altos(p["rezago_social"])}
    ]
  end

  defp grados_altos(%{"grados" => grados}) do
    altas = Enum.filter(grados, &(&1["grado"] in ["Alto", "Muy alto"]))
    total = grados |> Enum.map(& &1["agebs"]) |> Enum.sum()

    if total > 0,
      do: "#{altas |> Enum.map(& &1["agebs"]) |> Enum.sum() |> cifra()} de #{cifra(total)}"
  end

  defp grados_altos(_), do: nil

  defp vivienda_datos(%{"vivienda" => v} = p) when is_map(v) do
    [
      {"Viviendas habitadas", v["habitadas"] && vivienda(p, v["habitadas"])},
      {"Deshabitadas", v["deshabitadas_pct"] && pct(v["deshabitadas_pct"])},
      {"Precio de oferta (mediana de anuncios, IIEG)", precio(v["precio"])}
    ]
  end

  defp vivienda_datos(_p),
    do: [{"Viviendas habitadas", nil}, {"Deshabitadas", nil}, {"Precio de oferta", nil}]

  defp precio(%{"mediana" => m}) when is_number(m), do: pesos(m)
  defp precio(_), do: nil

  # Los tres primeros servicios calculados: la parte de su gente a 15 minutos o menos.
  defp servicios(lista) when is_list(lista) and lista != [] do
    calculados = Enum.filter(lista, & &1["calculado"])

    case Enum.take(calculados, 3) do
      [] ->
        [{"Minutos a pie a servicios", nil}]

      tres ->
        for s <- tres,
            do: {"#{s["titulo"]} a 15 min o menos a pie", s["cerca_pct"] && pct(s["cerca_pct"])}
    end
  end

  defp servicios(_), do: [{"Minutos a pie a servicios", nil}]

  defp comercio(p) do
    c = p["comercio"]

    clase =
      case c && c["top_clases_actividad"] do
        [[nombre, n] | _] -> "#{nombre} (#{cifra(n)})"
        _ -> nil
      end

    [
      {"Negocios en DENUE", c && c["total_negocios"] && cifra(c["total_negocios"])},
      {"La actividad con más negocios", clase}
    ]
  end

  defp consumo(c) do
    e = c && c["estado"]

    [
      {"Gasto mediano por hogar al día (ENIGH, estado)", e && e["mediana"] && pesos(e["mediana"])}
    ]
  end

  defp seguridad(%{"total_delitos" => n, "anio" => anio} = s) do
    [
      {"Delitos denunciados en #{anio}", cifra(n)},
      {"Por cada mil habitantes", s["por_mil"] && cifra(s["por_mil"], 1)}
    ]
  end

  defp seguridad(_), do: [{"Delitos denunciados", nil}]

  defp laboral(%{"puestos" => puestos} = e) when not is_nil(puestos) do
    [
      {"Puestos con IMSS en #{mes(e["periodo"])}", cifra(puestos)},
      {"Salario diario promedio de cotización", e["salario_diario"] && pesos(e["salario_diario"])}
    ]
  end

  defp laboral(_), do: [{"Puestos con IMSS", nil}]

  defp hacienda(%{"anio" => anio, "total_ingresos" => total} = h) when is_number(total) do
    [
      {"Ingresos de #{anio}", pesos(total)},
      {"Parte de ingresos propios", h["propios_pct"] && pct(h["propios_pct"])}
    ]
  end

  defp hacienda(_), do: [{"Ingresos del municipio (EFIPEM)", nil}]

  # Lo que vio el censo en la banqueta y la traza: sin puntaje, dos datos sueltos.
  defp calle(c) do
    banqueta = Enum.find((c && c["entorno"]) || [], &(&1["clave"] == "banqueta"))
    red = c && c["red"]

    [
      {"Gente con banqueta en todos los frentes de su manzana", banqueta && todos(banqueta)},
      {"Cruces de calles por km²", red && red["cruces_km2"] && cifra(red["cruces_km2"])}
    ]
  end

  defp todos(%{"todos" => t, "algunos" => a, "ninguno" => n}) when t + a + n > 0,
    do: pct(t / (t + a + n) * 100)

  defp todos(_), do: nil

  # Cada apartado de la bitácora tiene su estación, su nivel y su periodo: en una
  # línea no cabe sin mezclarlos.
  defp ambiente(_),
    do: [
      {"Temperatura, lluvia, aire y agua", "en el perfil completo, con su estación y su periodo"}
    ]
end
