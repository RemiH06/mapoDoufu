// A dónde acercar el plano con un acetato por manzana o AGEB: en un municipio enorme (Ensenada), lo
// construido es tan poco que de lejos el color no se ve (docs/producto/caminabilidad.md).
import {bordes} from "./plano"

// La gente se junta en cuadros de unos 2 km, como en el botón de 3D (caminabilidad.py); los que se
// tocan, aun por la esquina, son la misma mancha.
const CUADRO = 0.02
// La mancha debe juntar a esta parte de la gente: con varias ciudades ninguna es "la" de la zona.
const MAYORIA = 2 / 3
// Y medir menos que esta parte de la zona: un nivel de zoom. Por menos no vale esconder el resto.
const CHICA = 0.5
// Una zona de menos de unos 25 km (en grados) cabe entera con sus manzanas a la vista.
const LEGIBLE = 0.25

const lado = ([[o, s], [e, n]]) => Math.max(e - o, n - s)

// El recuadro de la mancha donde vive la mayoría, o el de todo si no hay una así.
export function dondeVive(geojson) {
  const todo = bordes(geojson)
  if (!todo || lado(todo) < LEGIBLE) return todo
  const {features} = geojson
  // Por AGEB no viene la gente: cada una cuenta igual.
  const conGente = features.some(f => f.properties.pobtot > 0)
  const cuadros = new Map()
  let total = 0
  for (const f of features) {
    const gente = conGente ? f.properties.pobtot || 0 : 1
    if (!gente) continue
    const [[o, s], [e, n]] = bordes(f)
    const x = Math.floor((o + e) / 2 / CUADRO), y = Math.floor((s + n) / 2 / CUADRO)
    const k = `${x},${y}`
    if (!cuadros.has(k)) cuadros.set(k, {x, y, gente: 0, features: []})
    const c = cuadros.get(k)
    c.gente += gente
    c.features.push(f)
    total += gente
  }
  let mayor = {gente: 0}
  while (cuadros.size) {
    const mancha = {gente: 0, features: []}, porVer = [cuadros.keys().next().value]
    while (porVer.length) {
      const k = porVer.pop(), c = cuadros.get(k)
      if (!c) continue
      cuadros.delete(k)
      mancha.gente += c.gente
      mancha.features.push(c.features)
      for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++) porVer.push(`${c.x + dx},${c.y + dy}`)
    }
    if (mancha.gente > mayor.gente) mayor = mancha
  }
  if (!mayor.gente || mayor.gente < total * MAYORIA) return todo
  const recuadro = bordes({type: "FeatureCollection", features: mayor.features.flat()})
  return lado(recuadro) < lado(todo) * CHICA ? recuadro : todo
}
