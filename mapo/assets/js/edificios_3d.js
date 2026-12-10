// Edificios en 3D, del acetato "Calle a pie" (docs/producto/caminabilidad.md,
// "Edificios en 3D"): las huellas de Overture con la altura de Google Open
// Buildings 2.5D (2023, a 4 m), en mosaicos propios (edificios.pmtiles, solo de
// las trece metrópolis). Sin altura medida, van planos y en gris: no se inventa.
// Los árboles: las copas de CHMv2 (Meta y WRI, 2026) vueltas manchas con su altura en pasos de
// 3 m (arboles.pmtiles, scripts/caminabilidad/arboles_relieve.py --paso arboles), en verde.
// Con ellos, la luz del sol de la temporada y la hora elegidas (hora_3d.js mueve la hora sin
// esperar al servidor, entre la salida y la puesta que se calculan aquí), la sombra que los edificios proyectan y el viento de ERA5 (luz_3d.js, con
// Three.js).
// Va aparte de mapa_tecnico.js, que ya está en su tope de tamaño.

import {oscuro} from "./plano"
import {diaSolar, horaClima, huellasAltas, instante, posicionSol, zonaHoraria} from "./sol"
import {cargarThree, crearLuz} from "./luz_3d"

const CAPA = "e3d:edificios"
const FUENTE = "e3d"
const ARBOLES = "e3d:arboles"
const FUENTE_ARBOLES = "e3d_arboles"
const VERDE = "#4f8a3c"
const LUZ = "e3d:luz"
// Desde el zoom 15 una pantalla trae pocos miles de huellas; en el 14, decenas de miles.
const ZOOM_SOMBRA = 15
const TOPE = 6000
const TOPE_ARBOLES = 8000
// La luz de omisión del estilo, para regresarla al quitar los edificios.
const LUZ_OMISION = {anchor: "viewport", color: "#ffffff", intensity: 0.5, position: [1.15, 210, 30]}
// Las clases de la validación de la altura (docs/producto/caminabilidad.md):
// menos de 6 m, de 6 a 12, de 12 a 30 y 30 o más. En morados (la mitad de PuOr), que no
// usa ninguna coropleta: los edificios se distinguen del acetato que tengan debajo.
const COLORES = ["#d8daeb", "#b2abd2", "#8073ac", "#542788"]
const SIN_ALTURA = "#bdbdbd"

// La frase de la temperatura y el viento de esa hora, como clima_ahora de MapaLive.Edificios3d.
const climaAhora = c => c?.t == null ? "" :
  `${c.t.toFixed(1)} °C a 2 m${c.ms != null ? `; viento a 10 m ${c.rumbo}, ${c.ms.toFixed(1)} m/s` : ""}.`

// Registra los eventos y regresa con qué volver a ponerlo tras un cambio de tema
// (el estilo nuevo trae solo el plano).
export function conEdificios(hook, cuando) {
  let activa = false
  let hora = "dic_09"
  let clima = null // el viento y la temperatura de ERA5 de la zona por mes y hora, o nulo
  let viento = false // las partículas
  let escuchando = false
  let sucio = true
  let cerca = false
  let luz = null
  const nombres = map => map.getStyle().layers.find(l => l.type === "symbol")?.id
  // Encima de los acetatos (si no, una coropleta los tapa) y debajo de los nombres, con la luz
  // justo después: pinta la sombra sobre las extrusiones. Los acetatos se acomodan después
  // y bajo los nombres: con cada capa nueva se vuelve a subir.
  const subir = () => {
    const map = hook.map
    if (!activa || !map?.getLayer(CAPA)) return
    const tope = nombres(map)
    const capas = map.getStyle().layers.map(l => l.id)
    const orden = [CAPA, ARBOLES, LUZ].filter(id => map.getLayer(id))
    if (tope && capas[capas.indexOf(tope) - 1] !== orden.at(-1))
      for (const id of orden) map.moveLayer(id, tope)
  }
  const sol = map => {
    const {lng, lat} = map.getCenter()
    return posicionSol(instante(hora, zonaHoraria(lng, lat)), lng, lat)
  }
  // La salida y la puesta del sol en el centro del plano, para la barra de la hora (hora_3d.js).
  const avisarDia = map => {
    const {lng, lat} = map.getCenter()
    window.mapoDia = {jun: diaSolar("jun", lng, lat), dic: diaSolar("dic", lng, lat)}
    window.dispatchEvent(new CustomEvent("mapo:dia", {detail: window.mapoDia}))
  }
  // La luz va con el sol del centro del plano; la sombra y el viento, con las huellas cargadas.
  const calcular = releer => {
    const map = hook.map
    if (!activa) return
    const s = sol(map)
    map.setLight({anchor: "map", color: "#ffffff", intensity: 0.6, position: [1.5, s.azimut, 90 - s.elevacion]})
    if (!luz) return
    luz.sol(s)
    luz.viento(viento ? clima?.[horaClima(hora)] ?? null : null)
    if (!releer) return
    avisarDia(map)
    // Con su medida en el perfil del navegador ("mapo:sombra"), para ver que no trabe el plano.
    const inicio = performance.now()
    const leer = (fuente, capa, tope) =>
      cerca ? huellasAltas(map.querySourceFeatures(fuente, {sourceLayer: capa, filter: ["has", "a"]}), tope) : []
    const huellas = leer(FUENTE, "edificios", TOPE)
    const arboles = leer(FUENTE_ARBOLES, "arboles", TOPE_ARBOLES)
    const leidas = performance.now()
    luz.edificios(huellas, map.getCenter(), arboles)
    performance.measure("mapo:sombra", {start: inicio, end: performance.now(),
      detail: {huellas: huellas.length, arboles: arboles.length, leer: Math.round(leidas - inicio)}})
  }
  const ponerLuz = () => {
    const map = hook.map
    if (!activa || !luz || map.getLayer(LUZ) || !map.getLayer(CAPA)) return
    map.addLayer(luz.capa, nombres(map))
    luz.tema(oscuro())
    calcular(true)
  }
  const poner = () => {
    const map = hook.map
    for (const id of [LUZ, ARBOLES, CAPA]) if (map.getLayer(id)) map.removeLayer(id)
    if (!activa) {
      map.setLight(LUZ_OMISION)
      return
    }
    if (!map.getSource(FUENTE))
      map.addSource(FUENTE, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/edificios.pmtiles`,
        attribution: "Overture Maps (ODbL) · Google Open Buildings (CC BY 4.0)",
      })
    map.addLayer({
      id: CAPA, type: "fill-extrusion", source: FUENTE, "source-layer": "edificios", minzoom: 14,
      paint: {
        "fill-extrusion-height": ["coalesce", ["get", "a"], 0],
        "fill-extrusion-color": ["case", ["has", "a"],
          ["step", ["get", "a"], COLORES[0], 6, COLORES[1], 12, COLORES[2], 30, COLORES[3]], SIN_ALTURA],
        "fill-extrusion-opacity": 0.85,
      },
    }, nombres(map))
    if (!map.getSource(FUENTE_ARBOLES))
      map.addSource(FUENTE_ARBOLES, {
        type: "vector",
        url: `pmtiles://${location.origin}/mosaicos/arboles.pmtiles`,
        attribution: "Meta y WRI, CHMv2 (CC BY 4.0)",
      })
    map.addLayer({
      id: ARBOLES, type: "fill-extrusion", source: FUENTE_ARBOLES, "source-layer": "arboles", minzoom: 14,
      paint: {"fill-extrusion-height": ["get", "a"], "fill-extrusion-color": VERDE, "fill-extrusion-opacity": 0.8},
    }, nombres(map))
    calcular(false)
    // Three.js se baja la primera vez que se prende el 3D.
    cargarThree().then(() => {
      luz ??= crearLuz(hook.map)
      ponerLuz()
    })
  }
  // Se recalcula al quedar quieto el plano, y solo si llegaron mosaicos o se cruzó el zoom 15:
  // nunca mientras se arrastra. No con `idle`: con el viento animado el plano no se queda quieto
  // nunca, así que se espera un rato tras el último movimiento o mosaico.
  let espera = null
  const pronto = () => {
    clearTimeout(espera)
    espera = setTimeout(quieto, 300)
  }
  const quieto = () => {
    if (!activa) return
    if (hook.map.isMoving()) return pronto()
    const ahora = hook.map.getZoom() >= ZOOM_SOMBRA
    if (ahora !== cerca) {
      cerca = ahora
      sucio = true
    }
    if (!sucio) return
    sucio = false
    calcular(true)
  }
  hook.handleEvent("edificios_3d", cuando(datos => {
    activa = datos.activa
    if (datos.hora) hora = datos.hora
    if (!activa) {
      viento = false
      clima = null
    }
    sucio = true
    poner()
    const map = hook.map
    if (!escuchando) {
      escuchando = true
      // Al arrastrar la barra o recorrer el día: solo la luz y el viento, sin el servidor.
      window.addEventListener("mapo:sol", e => {
        if (!hook.map) return
        hora = e.detail
        calcular(false)
        const cifra = document.getElementById("calle_clima_ahora")
        if (cifra) cifra.textContent = climaAhora(clima?.[horaClima(hora)])
      })
      map.on("styledata", subir)
      map.on("sourcedata", e => {
        if ((e.sourceId !== FUENTE && e.sourceId !== FUENTE_ARBOLES) || !e.tile) return
        sucio = true
        pronto()
      })
      map.on("moveend", pronto)
    }
    if (activa) {
      map.dragRotate.enable()
      // Solo con el botón: desde un enlace el encuadre de la zona llega después y lo pisaría.
      if (datos.encuadrar) map.easeTo({pitch: 55, zoom: Math.max(map.getZoom(), 15)})
    } else {
      map.dragRotate.disable()
      map.easeTo({pitch: 0, bearing: 0})
    }
  }))
  hook.handleEvent("sol_3d", cuando(datos => {
    hora = datos.hora
    calcular(false)
  }))
  hook.handleEvent("clima_3d", cuando(datos => {
    clima = datos.horas
    calcular(false)
  }))
  hook.handleEvent("viento_3d", cuando(datos => {
    viento = datos.activo
    calcular(false)
  }))
  return () => {
    if (!hook.map) return
    sucio = true
    poner()
  }
}
