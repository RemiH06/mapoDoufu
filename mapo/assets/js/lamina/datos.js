import {limpio} from "./leyenda"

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

const RUTA_VACIA = new Set(["geojson", "datos", "plano", "capas", "features"])

export function tablasPuestas(servidor) {
  const acetatos = document.getElementById("mapa-tecnico")?.acetatosMapo?.()
  if (!acetatos) return []
  const tablas = []
  for (const pestana of document.querySelectorAll("#charola .pestana[data-capa][aria-pressed=true]")) {
    const id = pestana.dataset.capa
    const titulo = limpio(document.querySelector(`#cinta-${id} .cinta-titulo h2`)?.textContent) || id
    if (id === "propios") {
      tablas.push({id, titulo, propia: true, objetos: 0})
      continue
    }
    for (const {ruta, fc} of coleccionesDe(acetatos[id])) {
      const parte = ruta.filter(r => !RUTA_VACIA.has(r))
      tablas.push({
        id,
        nombre: [id, ...parte].join("_"),
        titulo: parte.length ? `${titulo}: ${parte.join(", ")}` : titulo,
        fuentes: servidor?.fuentes_por_capa?.[id] || [],
        objetos: fc.features.length,
        fc,
      })
    }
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
