import {bordes, css, escapar, ficha, fuente} from "./plano"
import {localeCifras} from "./preferencias"

// Las zonas candidatas de /buscador en el plano, ligadas a su tabla
// (docs/producto/tablas.md). Son AGEB que ya están en la coropleta: viajan solo
// sus claves, y mover un criterio no reencuadra. En /mapa (acetato "Zonas
// candidatas") llegan con su geometría: ahí no tiene por qué estar la coropleta, y
// la primera vez encuadran, como cualquier acetato. `zonas_estado` trae lo elegido y
// lo oculto: lo oculto no se dibuja, salvo tenue con "Oculto" desplegado.

const agebs = vista => (vista.datos.zonas?.geojson || vista.datos.coropleta?.geojson)?.features || []

export function conZonas(vista, cuando) {
  vista.handleEvent("capa_zonas", cuando(datos => {
    if (datos.geojson && !vista.datos.zonas) return vista._recibir("zonas", datos)
    vista.datos.zonas = datos.activa ? datos : null
    vista._dibujar("zonas")
  }))
  vista.handleEvent("zonas_estado", cuando(({enfocar, ...estado}) => {
    if (!vista.datos.zonas) return
    Object.assign(vista.datos.zonas, estado)
    vista._dibujar("zonas")
    // Sin nada elegido, la ficha sería de una zona que se soltó o se ocultó.
    if (!estado.elegidas.length) vista.map._fichaMapo?.remove()
    if (enfocar) alcanzarZona(vista, enfocar)
  }))
}

// Elegida en la tabla: si no cabe en el hueco que dejan los papeles, el plano va
// a ella sin acercarse más de lo que estaba.
function alcanzarZona(vista, clave) {
  const zona = agebs(vista).find(f => f.properties.cvegeo === clave)
  if (!zona) return
  const {map} = vista, recuadro = bordes(zona), m = vista._margen(recuadro)
  const [[oeste, sur], [este, norte]] = recuadro
  const a = map.project([oeste, norte]), b = map.project([este, sur]), {clientWidth: w, clientHeight: h} = map.getContainer()
  if (a.x >= m.left && a.y >= m.top && b.x <= w - m.right && b.y <= h - m.bottom) return
  map.fitBounds(recuadro, {padding: m, maxZoom: map.getZoom()})
}

export function pintarZonas(vista, {cvegeos, geojson, elegidas = [], ocultas = [], tenues = false}, tinta, p) {
  const {map} = vista
  const candidatas = new Set(cvegeos), marcadas = new Set(elegidas), fuera = new Set(ocultas)
  const features = agebs(vista).flatMap((f, i) => {
    const c = f.properties.cvegeo
    if (!candidatas.has(c) || (fuera.has(c) && !tenues)) return []
    const k = fuera.has(c) ? "oculta" : marcadas.has(c) ? "elegida" : "normal"
    return [{type: "Feature", geometry: f.geometry, properties: {i, k}}]
  })
  const es = k => ["==", ["get", "k"], k], visible = ["!=", ["get", "k"], "oculta"]
  fuente(map, `${p}f`, {type: "FeatureCollection", features})
  map.addLayer({id: `${p}toque`, type: "fill", source: `${p}f`, filter: visible,
    paint: {"fill-color": css("--accent"), "fill-opacity": ["case", es("elegida"), 0.3, 0]}})
  map.addLayer({id: `${p}tenue`, type: "line", source: `${p}f`, filter: es("oculta"),
    paint: {"line-color": css("--text"), "line-width": 1.2, "line-opacity": 0.45, "line-dasharray": [3, 3]}})
  // Con halo de papel: se lee sobre cualquier tinta y tema. En /mapa, la línea es la
  // tinta de su pestaña; en /buscador, la del texto. La elegida va además más gruesa:
  // no se distingue solo por el color.
  for (const [k, color, ancho] of [["normal", geojson ? tinta : css("--text"), geojson ? 2.2 : 1.8], ["elegida", css("--accent"), 4]]) {
    map.addLayer({id: `${p}halo-${k}`, type: "line", source: `${p}f`, filter: es(k),
      paint: {"line-color": css("--bg"), "line-width": ancho + 2.4, "line-opacity": 0.95}})
    map.addLayer({id: `${p}linea-${k}`, type: "line", source: `${p}f`, filter: es(k),
      paint: {"line-color": color, "line-width": ancho}})
  }
  vista.clic.en(`${p}toque`, (f, lugar) => {
    const p = agebs(vista)[f.properties.i].properties, {cvegeo} = p
    const valor = p.valor ?? p.valor_choropleth
    vista.pushEvent("tabla_elegir", {clave: cvegeo, plano: true})
    if (f.properties.k === "elegida") return map._fichaMapo?.remove()
    const cifra = valor == null ? "sin dato" : valor.toLocaleString(localeCifras(), {maximumFractionDigits: 1})
    const minutos = p.minutos == null ? "" : `<br>Minutos en auto: ${p.minutos.toLocaleString(localeCifras(), {maximumFractionDigits: 1})}`
    const etiqueta = vista.datos.zonas.etiqueta || vista.datos.coropleta.etiqueta
    ficha(map, vista.ml, lugar, `<strong>AGEB ${escapar(cvegeo)}</strong><br>${escapar(etiqueta)}: ${cifra}${minutos}`)
  })
}
