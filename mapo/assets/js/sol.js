// La posición del sol de los edificios en 3D y las huellas que tapan su luz
// (docs/producto/caminabilidad.md, "Sombra y viento en 3D"). El día 21 de cada mes de 2025 a
// cualquier hora local, como la sombra por manzana (scripts/caminabilidad/edificios.py), que
// solo existe en junio y diciembre a las 9, 12 y 15 h; la frontera norte, con su horario de
// verano. El sol, con las fórmulas de la NOAA y su refracción (difiere de pvlib en centésimas
// de grado).

import husos from "./husos"

const rad = g => g * Math.PI / 180
const grados = r => r * 180 / Math.PI

// El huso donde cae el punto, de los polígonos de husos.js (los mismos de la sombra por manzana y
// del clima); fuera de ellos, la hora del centro.
export function zonaHoraria(lng, lat) {
  const caja = husos.find(([, anillo]) => dentro(anillo, lng, lat))
  return caja ? caja[0] : "America/Mexico_City"
}

// Si el punto cae en el anillo: cuántos lados cruza un rayo hacia el este.
function dentro(anillo, lng, lat) {
  let adentro = false
  for (let i = 0, j = anillo.length - 1; i < anillo.length; j = i++) {
    const [[x1, y1], [x2, y2]] = [anillo[i], anillo[j]]
    if ((y1 > lat) !== (y2 > lat) && lng < (x2 - x1) * (lat - y1) / (y2 - y1) + x1) adentro = !adentro
  }
  return adentro
}

// Milisegundos que la zona va adelante de UTC en ese instante, con los datos de zonas del
// navegador (Intl), sin tabla propia.
function desfase(zona, ms) {
  const partes = new Intl.DateTimeFormat("en-US", {
    timeZone: zona, hourCycle: "h23", year: "numeric", month: "numeric", day: "numeric",
    hour: "numeric", minute: "numeric", second: "numeric",
  }).formatToParts(new Date(ms))
  const p = Object.fromEntries(partes.map(x => [x.type, Number(x.value)]))
  return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute, p.second) - ms
}

export const MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

// "dic_09" o "jul_1530" (el minuto puede ser cualquiera al recorrer el día) → mes y minutos.
export function partir(hora) {
  const [mes, hm] = hora.split("_")
  return {mes, minuto: Number(hm.slice(0, 2)) * 60 + Number(hm.slice(2) || 0)}
}

// La hora del clima de ERA5, que va por hora entera: la más cercana.
export function horaClima(hora) {
  const {mes, minuto} = partir(hora)
  return `${mes}_${String(Math.floor((minuto + 30) / 60)).padStart(2, "0")}`
}

// "dic_09" → el instante UTC de esa hora local en la zona, el día 21 del mes.
export function instante(hora, zona) {
  const {mes, minuto} = partir(hora)
  return reloj(mes, zona)(minuto)
}

// Minutos locales del día 21 del mes → instante UTC. El 21 de junio y de diciembre no cambia el
// horario, así que basta un desfase. Con minutos fraccionarios (al recorrer el día).
function reloj(mes, zona) {
  const dia = Date.UTC(2025, MESES.indexOf(mes), 21)
  const d = desfase(zona, dia + 12 * 3600000)
  return minuto => dia + minuto * 60000 - d
}

// La salida y la puesta del sol del 21 del mes en ese punto, en minutos de la hora local: cuando
// el borde de arriba del sol (16' sobre el centro, con la refracción ya en la elevación) cruza el
// horizonte. Cada 10 minutos y luego por bisección. Nulos si no sale o no se pone.
export function diaSolar(mes, lng, lat) {
  const ms = reloj(mes, zonaHoraria(lng, lat))
  const alto = m => posicionSol(ms(m), lng, lat).elevacion + 0.27
  const cruce = (a, b) => {
    const arriba = alto(b) > 0
    for (let i = 0; i < 12; i++) {
      const c = (a + b) / 2
      if ((alto(c) > 0) === arriba) b = c
      else a = c
    }
    return (a + b) / 2
  }
  let sale = null
  let pone = null
  for (let m = 0; m < 1440; m += 10) {
    const [p, q] = [alto(m), alto(m + 10)]
    if (p <= 0 && q > 0) sale = cruce(m, m + 10)
    if (p > 0 && q <= 0) pone = cruce(m, m + 10)
  }
  return {sale, pone}
}

// Azimut (desde el norte, en el sentido del reloj) y elevación aparente, en grados.
export function posicionSol(ms, lng, lat) {
  const t = (ms / 86400000 + 2440587.5 - 2451545) / 36525
  const l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360
  const m = rad(357.52911 + t * (35999.05029 - 0.0001537 * t))
  const e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
  const c = Math.sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
    Math.sin(2 * m) * (0.019993 - 0.000101 * t) + Math.sin(3 * m) * 0.000289
  const omega = rad(125.04 - 1934.136 * t)
  const lambda = rad(l0 + c - 0.00569 - 0.00478 * Math.sin(omega))
  const eps0 = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
  const eps = rad(eps0 + 0.00256 * Math.cos(omega))
  const decl = Math.asin(Math.sin(eps) * Math.sin(lambda))
  const y = Math.tan(eps / 2) ** 2
  const L = rad(l0)
  const ecuacion = 4 * grados(y * Math.sin(2 * L) - 2 * e * Math.sin(m) +
    4 * e * y * Math.sin(m) * Math.cos(2 * L) - 0.5 * y * y * Math.sin(4 * L) -
    1.25 * e * e * Math.sin(2 * m))
  const minutos = ((ms % 86400000) + 86400000) % 86400000 / 60000
  const solar = ((minutos + ecuacion + 4 * lng) % 1440 + 1440) % 1440
  const angulo = rad(solar / 4 < 0 ? solar / 4 + 180 : solar / 4 - 180)
  const phi = rad(lat)
  const cenit = Math.acos(Math.min(1, Math.max(-1,
    Math.sin(phi) * Math.sin(decl) + Math.cos(phi) * Math.cos(decl) * Math.cos(angulo))))
  const a = grados(Math.acos(Math.min(1, Math.max(-1,
    (Math.sin(phi) * Math.cos(cenit) - Math.sin(decl)) / (Math.cos(phi) * Math.sin(cenit))))))
  const azimut = angulo > 0 ? (a + 180) % 360 : (540 - a) % 360
  const elev = 90 - grados(cenit)
  return {azimut, elevacion: elev + refraccion(elev)}
}

function refraccion(e) {
  const tn = Math.tan(rad(e))
  const s = e > 85 ? 0
    : e > 5 ? 58.1 / tn - 0.07 / tn ** 3 + 0.000086 / tn ** 5
    : e > -0.575 ? 1735 + e * (-518.2 + e * (103.4 + e * (-12.79 + e * 0.711)))
    : -20.774 / tn
  return s / 3600
}

// Una vez por lectura de mosaicos: las `tope` huellas más altas con altura medida (edificios o
// manchas de copa), cada una con sus polígonos: el contorno exterior y sus huecos (una copa
// que rodea un edificio). Lo que no cambia con la hora no se repite.
export function huellasAltas(features, tope) {
  return features.filter(f => f.properties.a > 0)
    .sort((p, q) => q.properties.a - p.properties.a).slice(0, tope)
    .map(f => {
      const g = f.geometry
      const poligonos = g.type === "Polygon" ? [g.coordinates] : g.type === "MultiPolygon" ? g.coordinates : []
      return {a: f.properties.a, poligonos: poligonos.map(p => p.filter(r => r?.length > 2)).filter(p => p.length)}
    })
}
