import {limpio} from "./leyenda"
import {tablasDeTabla} from "../mapas_chicos"

// Los datos de los acetatos puestos, para descargarlos (docs/producto/descargas.md).

// ------------------------------------------------------------- datos

// Los GeoJSON que el plano tiene de cada acetato puesto, tal como se dibujaron.
// "Tus datos" no: ya son del equipo y el plano solo tiene su ubicación.
function coleccionesDe(v, ruta = [], salida = []) {
  if (!v || typeof v !== "object") return salida
  if (v.type === "FeatureCollection" && Array.isArray(v.features)) {
    if (v.features.length) salida.push({ruta, fc: v})
    return salida
  }
  if (Array.isArray(v)) v.forEach((x, i) => coleccionesDe(x, [...ruta, x?.clave || x?.nombre || String(i)], salida))
  else for (const [k, x] of Object.entries(v)) coleccionesDe(x, [...ruta, k], salida)
  return salida
}

// Lo oculto de una tabla ligada (docs/producto/tablas.md) no se baja, salvo que se
// pida, y el archivo dice cuántos renglones eran: va en las fuentes de su tabla.
function conOcultas(fc, claves, incluir) {
  const fuera = new Set(claves)
  const visibles = fc.features.filter(f => !fuera.has(f.properties.cvegeo))
  const n = fc.features.length - visibles.length
  if (!n) return {fc, ocultas: 0}
  const una = n === 1
  return {
    fc: incluir
      ? {...fc, features: fc.features.map(f => ({...f, properties: {...f.properties, oculta: fuera.has(f.properties.cvegeo)}}))}
      : {...fc, features: visibles},
    ocultas: n,
    nota: incluir
      ? `Incluye ${n} ${una ? "renglón oculto" : "renglones ocultos"} (columna "oculta").`
      : `Sin ${n} ${una ? "renglón oculto" : "renglones ocultos"} por quien lo descargó.`,
  }
}

const RUTA_VACIA = new Set(["geojson", "datos", "plano", "capas", "features"])

export function tablasPuestas(servidor, incluirOculto = false) {
  const acetatos = document.getElementById("mapa-tecnico")?.acetatosMapo?.()
  if (!acetatos) return []
  const tablas = []
  const ids = [...document.querySelectorAll("#charola .pestana[data-capa][aria-pressed=true]")].map(p => p.dataset.capa)
  // Una tabla abierta (Riesgos, Servicios) cuenta aunque su acetato no pinte nada.
  const abierta = document.getElementById("mapas-chicos")?.datosTabla?.tipo
  if (abierta && !ids.includes(abierta)) ids.push(abierta)
  for (const id of ids) {
    const titulo = limpio(document.querySelector(`#cinta-${id} .cinta-titulo h2`)?.textContent) || id
    if (id === "propios") {
      tablas.push({id, titulo, propia: true, objetos: 0})
      continue
    }
    // Con su tabla abierta (Riesgos, Servicios), también lo que bajaba su vista.
    const deTabla = tablasDeTabla(id)
    const fuentes = servidor?.fuentes_por_capa?.[id] || []
    for (const {ruta, fc: todo} of coleccionesDe(acetatos[id])) {
      if (deTabla.some(t => ruta.includes(t.reemplaza))) continue
      const {fc, ocultas, nota} = conOcultas(todo, acetatos[id].ocultas || [], incluirOculto)
      const parte = ruta.filter(r => !RUTA_VACIA.has(r))
      tablas.push({
        id,
        nombre: [id, ...parte].join("_"),
        titulo: parte.length ? `${titulo}: ${parte.join(", ")}` : titulo,
        fuentes: nota ? [...fuentes, nota] : fuentes,
        objetos: fc.features.length,
        ocultas,
        fc,
      })
    }
    for (const t of deTabla)
      tablas.push({id, nombre: `${id}_${t.nombre}`, titulo: `${titulo}: ${t.titulo}`, fuentes, objetos: t.fc.features.length, fc: t.fc})
  }
  return tablas
}

export async function pedirDatos(formato, elegidas, servidor) {
  const cuerpo = JSON.stringify({
    titulo: servidor.lugar,
    zona: servidor.lugar,
    fecha: servidor.fecha,
    enlace: servidor.enlace,
    tablas: elegidas.map(t => ({nombre: t.nombre, titulo: t.titulo, fuentes: t.fuentes, objetos: t.fc.features})),
  })
  const token = document.querySelector("meta[name='csrf-token']")?.content
  const r = await fetch(`/mapa/descarga?formato=${encodeURIComponent(formato)}&nombre=${encodeURIComponent(servidor.lugar || "mapo")}`, {
    method: "POST",
    headers: {"content-type": "application/octet-stream", "x-csrf-token": token},
    body: cuerpo,
  })
  if (!r.ok) throw new Error((await r.text()) || `el servidor respondió ${r.status}`)
  const nombre = (r.headers.get("content-disposition") || "").match(/filename="?([^";]+)"?/)?.[1] || `mapo-${formato}`
  return {blob: await r.blob(), nombre: decodeURIComponent(nombre)}
}
