import {css, fuente} from "./plano"
import {datosDeTabla} from "./servicios_capa"
import {alcanzarZona} from "./zonas_plano"

// Los municipios de la tabla de Riesgos o de Servicios en el plano, ligados a su
// matriz (docs/producto/tablas.md, MapoWeb.MapaLive.Municipios). Los límites ya
// vinieron con la tabla (mapas_chicos.js): aquí llegan solo las claves. Va encima
// de los acetatos, porque un municipio oculto se tapa con papel: los peligros no
// dicen de qué municipio son, y los polígonos cruzan de uno a otro.

const anillos = g => g?.type === "Polygon" ? [g.coordinates] : g?.type === "MultiPolygon" ? g.coordinates : []

// Punto en polígono (par o impar), con los huecos de cada polígono.
export function contiene(geometria, [x, y]) {
  return anillos(geometria).some(poligono => {
    let dentro = false
    for (const anillo of poligono)
      for (let i = 0, j = anillo.length - 1; i < anillo.length; j = i++) {
        const [xi, yi] = anillo[i], [xj, yj] = anillo[j]
        if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) dentro = !dentro
      }
    return dentro
  })
}

const limitesDe = ({tipo, claves}) => {
  const suyos = new Set(claves)
  return (datosDeTabla(tipo)?.limites?.features || []).filter(f => suyos.has(f.properties.cvegeo))
}

export function conMunicipios(vista, cuando) {
  vista.handleEvent("municipios_tabla", cuando(({enfocar, ...datos}) => {
    // Sin tabla antes ni ahora no hay nada que repintar.
    if (!datos.activa && !vista.datos.municipios) return
    vista.datos.municipios = datos.activa ? datos : null
    vista._dibujar("municipios")
    if (enfocar) alcanzarZona(vista, limitesDe(datos).find(f => f.properties.cvegeo === enfocar))
  }))
}

// Cada toque del plano, después de su ficha. Si el toque abrió una, elige el
// municipio pero no lo suelta: recorrer puntos no debe prender y apagar el renglón.
export function tocarMunicipio(vista, {lng, lat}, conFicha) {
  const d = vista.datos.municipios
  if (!d?.elegible || vista._dibujando()) return
  const clave = limitesDe(d).find(f => contiene(f.geometry, [lng, lat]))?.properties.cvegeo
  if (clave && !d.ocultas.includes(clave)) vista.pushEvent("muni_elegir", {clave, plano: true, solo: conFicha})
}

export function pintarMunicipios(vista, d, p) {
  const {map} = vista
  const elegidas = new Set(d.elegible ? d.elegidas : []), ocultas = new Set(d.ocultas)
  const features = limitesDe(d).map(f => {
    const c = f.properties.cvegeo
    return {...f, properties: {k: ocultas.has(c) ? "oculta" : elegidas.has(c) ? "elegida" : "normal"}}
  })
  const es = k => ["==", ["get", "k"], k]
  fuente(map, `${p}f`, {type: "FeatureCollection", features})
  map.addLayer({id: `${p}velo`, type: "fill", source: `${p}f`, filter: es("oculta"),
    paint: {"fill-color": css("--bg"), "fill-opacity": d.tenues ? 0.65 : 1}})
  map.addLayer({id: `${p}tenue`, type: "line", source: `${p}f`, filter: es("oculta"),
    paint: {"line-color": css("--text"), "line-width": 1.2, "line-opacity": d.tenues ? 0.6 : 0.25, "line-dasharray": [3, 3]}})
  if (d.elegible) map.addLayer({id: `${p}normal`, type: "line", source: `${p}f`, filter: es("normal"),
    paint: {"line-color": css("--text"), "line-width": 0.8, "line-opacity": 0.5}})
  map.addLayer({id: `${p}halo`, type: "line", source: `${p}f`, filter: es("elegida"),
    paint: {"line-color": css("--bg"), "line-width": 6.4, "line-opacity": 0.95}})
  map.addLayer({id: `${p}elegida`, type: "line", source: `${p}f`, filter: es("elegida"),
    paint: {"line-color": css("--accent"), "line-width": 4}})
}

// Para "Descargar" (lamina/datos.js): si un renglón de Riesgos o de Servicios es de
// un municipio oculto. Un AGEB, una localidad y la gente por peligro lo dicen en su
// clave; un punto, por dónde cae. Un polígono (un acuífero) cruza municipios: se queda.
export function deMunicipioOculto(d, acetato) {
  if (!d?.ocultas.length || d.tipo !== acetato) return null
  const ocultas = new Set(d.ocultas)
  const limites = limitesDe(d).filter(f => ocultas.has(f.properties.cvegeo))
  return ({geometry, properties: q}) => {
    const clave = q.cvegeo || q.clave || q.c
    if (/^\d{5}/.test(clave || "")) return ocultas.has(clave.slice(0, 5))
    return geometry?.type === "Point" && limites.some(f => contiene(f.geometry, geometry.coordinates))
  }
}
