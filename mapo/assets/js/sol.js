// La posición del sol y la sombra ilustrativa de los edificios en 3D
// (docs/producto/caminabilidad.md, "Sombra en 3D"). Las mismas seis horas que la sombra por
// manzana (scripts/caminabilidad/edificios.py): 21 de junio y de diciembre de 2025, a las 9,
// 12 y 15 h, hora local; Tijuana y Juárez, con horario de verano en junio. El sol, con las
// fórmulas de la NOAA y su refracción (difiere de pvlib en centésimas de grado).

const rad = g => g * Math.PI / 180
const grados = r => r * 180 / Math.PI

// Las zonas de ZONA_HORARIA de edificios.py, por dónde cae el punto: Baja California, Juárez,
// Sonora y, lo demás, la del centro (Mérida tiene el mismo desfase todo el año).
export function zonaHoraria(lng, lat) {
  if (lng < -114.7 && lat > 28) return "America/Tijuana"
  if (lat > 30.5 && lng > -107.5 && lng < -105.5) return "America/Ciudad_Juarez"
  if (lng < -108.4 && lat > 26.2) return "America/Hermosillo"
  return "America/Mexico_City"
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

// "dic_09" → el instante UTC de esa hora local en la zona.
export function instante(hora, zona) {
  const [mes, h] = hora.split("_")
  const local = Date.UTC(2025, mes === "jun" ? 5 : 11, 21, Number(h))
  let utc = local - desfase(zona, local)
  const otra = desfase(zona, utc)
  if (local - otra !== utc) utc = local - otra
  return utc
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

// Una vez por lectura de mosaicos: los `tope` edificios más altos con altura medida, cada uno
// con el contorno exterior de sus partes. Lo que no cambia con la hora no se repite.
export function huellasAltas(features, tope) {
  return features.filter(f => f.properties.a > 0)
    .sort((p, q) => q.properties.a - p.properties.a).slice(0, tope)
    .map(f => {
      const g = f.geometry
      const poligonos = g.type === "Polygon" ? [g.coordinates] : g.type === "MultiPolygon" ? g.coordinates : []
      return {a: f.properties.a, anillos: poligonos.map(p => p[0]).filter(r => r?.length > 2)}
    })
}

// La sombra de cada huella (de huellasAltas): la huella y su copia corrida
// d = altura / tan(elevación) en contra del sol, y la envolvente convexa de las dos (de más en
// huellas en L; es ilustrativa). Hasta `largo` metros.
export function sombras(huellas, {azimut, elevacion}, largo) {
  if (elevacion <= 0) return []
  const tan = Math.tan(rad(elevacion))
  const sx = -Math.sin(rad(azimut))
  const sy = -Math.cos(rad(azimut))
  const salida = []
  for (const {a, anillos} of huellas) {
    const d = Math.min(a / tan, largo)
    for (const anillo of anillos) {
      const dx = sx * d / (111320 * Math.cos(rad(anillo[0][1])))
      const dy = sy * d / 110574
      const casco = envolvente(anillo.concat(anillo.map(([x, z]) => [x + dx, z + dy])))
      if (casco.length > 2)
        salida.push({type: "Feature", properties: {}, geometry: {type: "Polygon", coordinates: [[...casco, casco[0]]]}})
    }
  }
  return salida
}

// Cadena monótona de Andrew.
function envolvente(puntos) {
  const p = puntos.slice().sort((a, b) => a[0] - b[0] || a[1] - b[1])
  const cruz = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
  const media = lista => {
    const h = []
    for (const q of lista) {
      while (h.length >= 2 && cruz(h[h.length - 2], h[h.length - 1], q) <= 0) h.pop()
      h.push(q)
    }
    h.pop()
    return h
  }
  return media(p).concat(media(p.reverse()))
}
