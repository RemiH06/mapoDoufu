import {css, oscuro, escapar, fuente, indexar, ficha, cifraFicha} from "./plano"
import {alcanzarZona} from "./zonas_plano"

// Prender, apagar o resaltar un criterio, y elegir u ocultar en su tabla, repinta
// sin reencuadrar: el plano ya tiene el sí y el no de cada lugar.
export function conMeta(vista, cuando) {
  vista.handleEvent("meta_estado", cuando(({enfocar, ...estado}) => {
    const {meta} = vista.datos
    if (!meta) return
    Object.assign(meta, estado)
    vista._dibujar("meta")
    if (!estado.elegidas.length) vista.map._fichaMapo?.remove()
    if (enfocar) alcanzarZona(vista, meta.geojson.features.find(f => f.properties.c === enfocar))
  }))
}

// Meta guiada (docs/producto/metas.md): cada lugar trae sí, no o sin dato en
// cada criterio (`k`). Relleno donde se cumplen todos los prendidos; borde
// punteado donde ninguno falla pero falta un dato; con un criterio
// resaltado, contorno de tinta de texto en los que lo cumplen. Las
// localidades sin AGEB van como punto.
// Lo elegido en su tabla (docs/producto/tablas.md) lleva contorno grueso; lo
// oculto no se dibuja, salvo tenue con "Oculto" desplegado.
export function pintarMeta(vista, {geojson, criterios, activos, resalte, punto, elegidas = [], ocultas = [], tenues = false}, color, p) {
  const {map} = vista
  const marcadas = new Set(elegidas), fuera = new Set(ocultas)
  const estado = k => {
    const vs = activos.map(id => k?.[id])
    if (!vs.length || vs.some(v => v === false)) return 0
    return vs.every(v => v === true) ? 2 : 1
  }
  // 2 cumple, 1 no se sabe, 0 no cumple; -1 oculto y tenue, -2 oculto del todo.
  fuente(map, `${p}f`, indexar(geojson, q => {
    if (fuera.has(q.c)) return {e: tenues ? -1 : -2, r: 0, x: 0}
    return {e: estado(q.k), r: resalte && q.k?.[resalte] === true ? 1 : 0, x: marcadas.has(q.c) ? 1 : 0}
  }))
  const poligono = ["!=", ["geometry-type"], "Point"], esPunto = ["==", ["geometry-type"], "Point"]
  const e = n => ["==", ["get", "e"], n]
  map.addLayer({id: `${p}relleno`, type: "fill", source: `${p}f`, filter: poligono,
    paint: {"fill-color": color, "fill-opacity": ["case", e(2), oscuro() ? 0.5 : 0.6, 0]}})
  map.addLayer({id: `${p}borde`, type: "line", source: `${p}f`, filter: ["all", poligono, e(2)],
    paint: {"line-color": color, "line-width": 0.6, "line-opacity": 0.8}})
  map.addLayer({id: `${p}falta`, type: "line", source: `${p}f`, filter: ["all", poligono, e(1)],
    paint: {"line-color": color, "line-width": 1.2, "line-dasharray": [2, 2]}})
  map.addLayer({id: `${p}resalte`, type: "line", source: `${p}f`, filter: ["all", poligono, ["==", ["get", "r"], 1]],
    paint: {"line-color": css("--text"), "line-width": 1, "line-opacity": 0.85}})
  map.addLayer({id: `${p}tenue`, type: "line", source: `${p}f`, filter: ["all", poligono, e(-1)],
    paint: {"line-color": css("--text"), "line-width": 1.2, "line-opacity": 0.45, "line-dasharray": [3, 3]}})
  for (const [capa, tinta, ancho] of [["elegida-halo", "--bg", 6.4], ["elegida", "--accent", 4]])
    map.addLayer({id: `${p}${capa}`, type: "line", source: `${p}f`, filter: ["all", poligono, ["==", ["get", "x"], 1]],
      paint: {"line-color": css(tinta), "line-width": ancho}})
  map.addLayer({id: `${p}puntos`, type: "circle", source: `${p}f`, filter: esPunto,
    paint: {
      "circle-radius": ["interpolate", ["linear"], ["zoom"], 8, 2, 11, 5],
      "circle-color": color,
      "circle-opacity": ["case", e(2), 0.85, 0],
      "circle-stroke-color": ["case", ["==", ["get", "x"], 1], css("--accent"), ["==", ["get", "r"], 1], css("--text"), color],
      "circle-stroke-opacity": ["case", e(-1), 0.45, 1],
      // Una localidad que no cumple no se dibuja, como un AGEB que no cumple.
      "circle-stroke-width": ["case", ["==", ["get", "x"], 1], 3, ["==", ["get", "r"], 1], 1.2, e(0), 0, e(-2), 0, 1],
    }})
  if (punto) {
    fuente(map, `${p}punto-f`, {type: "Feature", properties: {}, geometry: {type: "Point", coordinates: [punto.lon, punto.lat]}})
    map.addLayer({id: `${p}punto`, type: "circle", source: `${p}punto-f`,
      paint: {"circle-radius": 7, "circle-color": css("--text"), "circle-stroke-color": css("--bg"), "circle-stroke-width": 2}})
  }
  const abrir = (f, lugar) => {
    // Solo los que cumplen tienen renglón; soltar uno cierra su ficha.
    if (f.properties.e === 2) vista.pushEvent("meta_tabla_elegir", {clave: geojson.features[f.properties._i].properties.c, plano: true})
    if (f.properties.x) return map._fichaMapo?.remove()
    const q = geojson.features[f.properties._i].properties
    const tipo = q.t === "ageb" ? `AGEB ${escapar(q.c.slice(-4))}` : escapar(q.n || `Localidad ${q.c}`)
    const renglon = c => {
      const k = q.k?.[c.id], v = q.v?.[c.id]
      const marca = k === true ? "sí" : k === false ? "no" : "sin dato"
      const cifra = v === null || v === undefined ? "" : ` (${cifraFicha(v)} ${escapar(c.unidad)})`
      const apagado = activos.includes(c.id) ? "" : " · apagado"
      return `<dt>${escapar(c.texto)}</dt><dd>${marca}${cifra}${apagado}</dd>`
    }
    const oculto = fuera.has(q.c) ? "<br>Oculto en la tabla" : ""
    ficha(map, vista.ml, lugar, `<div class="ficha-alta"><b>${tipo}</b><br>${cifraFicha(q.p)} personas${oculto}` +
      `<dl class="ficha-datos ficha-meta">${criterios.map(renglon).join("")}</dl></div>`)
  }
  // Todos los lugares toman clic: el que no cumple también dice por qué.
  map.addLayer({id: `${p}toque`, type: "fill", source: `${p}f`, filter: poligono, paint: {"fill-color": color, "fill-opacity": 0}})
  vista.clic.en(`${p}toque`, abrir)
  vista.clic.en(`${p}puntos`, abrir)
}
