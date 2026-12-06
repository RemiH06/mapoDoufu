import {relleno} from "./plano"

// Cuánto margen dejar al encuadrar para que lo encuadrado quede a la vista: en
// /buscador, entre la pregunta y la respuesta; en /mapa, junto a la cinta.

// Caja en pantalla de un papel encima del plano, o null si no se ve.
const caja = sel => {
  const r = document.querySelector(sel)?.getBoundingClientRect()
  return r && r.width > 0 ? r : null
}

// /buscador (data-margen) trae papeles fijos encima del plano: la pregunta
// y la respuesta. Se miden al encuadrar para que lo encuadrado quede en el
// hueco entre ellos: a los lados en escritorio y acostado, arriba y abajo
// en celular. Si el hueco queda muy chico, se ignora la respuesta.
export function margenPapeles() {
  const W = window.innerWidth, H = window.innerHeight
  const pregunta = caja(".pregunta"), respuesta = caja(".respuesta")
  const cabecera = caja(".membrete")
  const arriba = (cabecera ? cabecera.bottom : 0) + 12
  if (W <= 760) {
    const tope = pregunta ? pregunta.bottom + 12 : arriba
    let abajo = respuesta ? H - respuesta.top + 12 : 20
    if (H - tope - abajo < 160) abajo = 20
    return relleno([20, tope], [20, abajo])
  }
  // Cada papel empuja el margen del lado donde está su centro.
  let izq = 20, der = 20
  for (const r of [pregunta, respuesta]) {
    if (!r) continue
    if ((r.left + r.right) / 2 < W / 2) izq = Math.max(izq, r.right + 20)
    else der = Math.max(der, W - r.left + 20)
  }
  if (W - izq - der < 200) der = 20
  return relleno([izq, arriba], [der, 20])
}

// /mapa: lo encuadrado queda entre la cabecera y la cinta abierta (o la
// charola). Acostado, la cinta va a la izquierda y empuja ese lado.
// Con una cinta ancha y alta (leyendas, escala) hay dos huecos, arriba y a su
// derecha: se usa en el que los datos (`recuadro`) salen más grandes.
export function margenMesa(el, map, recuadro) {
  // Todo se mide desde la caja del plano: en escritorio empieza a la derecha
  // de la cinta, así que la cinta ya no le quita espacio.
  const plano = el.getBoundingClientRect()
  const W = plano.width, H = plano.height
  const desde = r => r && {left: r.left - plano.left, right: r.right - plano.left, top: r.top - plano.top, bottom: r.bottom - plano.top, width: r.width}
  const cabecera = desde(caja(".membrete")), cinta = desde(caja(".cinta:not([hidden])"))
  const charola = desde(caja(".charola"))
  const tope = Math.max(20, (cabecera ? cabecera.bottom : 0) + 20)
  const piso = charola ? Math.min(H, charola.top) : H
  let izq = 20, abajo = H - piso + 20
  if (cinta && cinta.right > 0 && cinta.width < W * 0.6) izq = cinta.right + 20
  else if (cinta && cinta.right > 0) {
    const huecos = []
    if (cinta.top - tope >= 140) huecos.push({izq, abajo: H - cinta.top + 20})
    if (W - cinta.right - 80 >= 200) huecos.push({izq: cinta.right + 20, abajo})
    const zoom = h => recuadro ? map.cameraForBounds(recuadro, {padding: relleno([h.izq, tope], [60, h.abajo])})?.zoom ?? 0 : 0
    const mejor = huecos.reduce((a, b) => !a || zoom(b) > zoom(a) ? b : a, null)
    if (mejor) ({izq, abajo} = mejor)
  }
  if (H - tope - abajo < 120) abajo = 20
  if (W - izq - 60 < 200) izq = 20
  return relleno([izq, tope], [60, abajo])
}
