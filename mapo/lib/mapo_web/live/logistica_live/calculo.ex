defmodule MapoWeb.LogisticaLive.Calculo do
  @moduledoc """
  De las paradas y la flota de /logistica a lo que pide mapo_core, de lo que
  contesta a las rutas de la hoja, y de ahí a las marcas del plano. Funciones
  puras: las usan la hoja de ruta y los planes juntos.
  """

  import MapoWeb.LogisticaLive.Flota
  import MapoWeb.LogisticaLive.Paradas

  @letras ~w(A B C D E F G H I J)

  @doc "Una letra por vehículo: son los que caben."
  def max_vehiculos, do: length(@letras)

  def tipos_flota(flota), do: flota |> Enum.map(& &1.tipo) |> Enum.uniq()

  # Lo que va a mapo_core: los depósitos sin vehículos no van (serían una entrega
  # más), y cada grupo se abre en sus vehículos, con su letra en orden.
  def solicitud(paradas, flota, opciones) do
    con_vehiculos = MapSet.new(flota, & &1.dep)
    foto = Enum.reject(paradas, &(&1.dep && not MapSet.member?(con_vehiculos, &1.dep)))

    indice =
      for {p, i} <- Enum.with_index(foto), p.dep, into: %{}, do: {p.dep, i}

    vehiculos =
      for g <- flota, _ <- 1..g.n do
        t = tipo(g.tipo)

        %{
          capacidad: g.cap,
          deposito: indice[g.dep],
          tipo: g.tipo,
          clase: t.clase,
          combustible: t.comb,
          rendimiento_km_l: g.rend
        }
      end

    paradas_req =
      Enum.map(foto, fn p ->
        base = %{lat: p.lat, lon: p.lon, demanda: if(p.dep, do: 0, else: p.demanda)}

        if p.dep do
          base
        else
          base
          |> Map.put(:servicio_min, opciones.servicio)
          |> Map.put(:tipos, p.tipos)
          |> Map.merge(
            if p.ventana,
              do: %{ventana_inicio_min: p.ventana.ini, ventana_fin_min: p.ventana.fin},
              else: %{}
          )
        end
      end)

    solicitud = %{
      paradas: paradas_req,
      vehiculos: vehiculos,
      deposito: vehiculos |> hd() |> Map.fetch!(:deposito),
      jornada_min: opciones.jornada_h && opciones.jornada_h * 60,
      evitar_cuotas: opciones.sin_cuotas
    }

    {foto, vehiculos, solicitud}
  end

  @doc "El cálculo de la hoja, de lo que contestó mapo_core a una solicitud."
  def leer(resultado, foto, vehiculos) do
    rutas =
      for ruta <- resultado["rutas"], length(ruta["orden_paradas"]) > 2 do
        visitadas = Enum.map(ruta["orden_paradas"], &Enum.at(foto, &1))
        v = Enum.at(vehiculos, ruta["vehiculo_id"])

        %{
          letra: Enum.at(@letras, ruta["vehiculo_id"]),
          tipo: v.tipo,
          cap: v.capacidad,
          ids: Enum.map(visitadas, & &1.id),
          km: ruta["distancia_km"] / 1,
          minutos: ruta["minutos"],
          carga: ruta["carga"],
          combustible: ruta["combustible"],
          casetas: ruta["casetas"],
          km_cuota: ruta["km_cuota"],
          libre: ruta["libre"],
          geometria: ruta["geometria"],
          puntos: Enum.map(visitadas, &[&1.lat, &1.lon])
        }
      end

    %{
      metodo: resultado["metodo"],
      total: resultado["distancia_total_km"] / 1,
      totales: resultado["totales"],
      rutas: rutas,
      omitidas:
        Enum.map(resultado["omitidas"] || [], &{Enum.at(foto, &1["parada"]).id, &1["motivo"]})
    }
  end

  @doc "Las paradas como las dibuja el plano: depósito, con su ruta o sin ella."
  def marcas(paradas, flota, calculo) do
    en_flota = Enum.map(tipos_flota(flota), &%{clave: &1, nombre: nombre_tipo(&1)})
    multiples = length(depositos(paradas)) > 1

    Enum.map(paradas, fn p ->
      %{
        id: p.id,
        lat: p.lat,
        lon: p.lon,
        demanda: p.demanda,
        deposito: p.dep != nil,
        etiqueta: etiqueta(p),
        nombre: nombre(p),
        ruta: ruta_de(p.id, calculo),
        omitida: omitida?(p.id, calculo),
        ventana: p.ventana && %{ini: hora(p.ventana.ini), fin: hora(p.ventana.fin)},
        tipos: p.tipos || Enum.map(en_flota, & &1.clave),
        flota: en_flota,
        quitar_deposito: p.dep != nil and multiples
      }
    end)
  end

  @doc "Las rutas del plano, con nombre, km y minutos para la leyenda y «Descargar»."
  def rutas(nil), do: []

  def rutas(calculo) do
    Enum.map(calculo.rutas, fn r ->
      r
      |> Map.take([:geometria, :puntos, :km, :minutos])
      |> Map.put(:nombre, "#{r.letra}, #{nombre_tipo(r.tipo)}")
    end)
  end
end
