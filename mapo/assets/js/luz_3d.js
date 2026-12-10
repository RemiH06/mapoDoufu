// La luz y el viento de los edificios en 3D (docs/producto/caminabilidad.md, "Sombra y viento
// en 3D"): una capa propia de MapLibre que dibuja con Three.js en el mismo contexto y con la
// misma profundidad que las extrusiones. Los edificios y las copas de Three no se ven: solo tapan el sol
// (mapa de sombras) y reciben la sombra de los vecinos, en el suelo y en muros y azoteas. Los
// colores siguen siendo los de MapLibre. El viento son partículas con el rumbo y la velocidad de
// ERA5 que rodean los edificios sin física. Three.js (r186, MIT) se baja solo al prender el 3D.

let THREE = null
export const cargarThree = () =>
  THREE ? Promise.resolve() : import("../vendor/three/three.module.min.js").then(m => { THREE = m })

const RADIO = 1500 // m alrededor del centro con sombra (el mapa de sombras lo cubre)
const RADIO_VIENTO = 1000 // m con partículas
const CELDA = 4 // m de la rejilla de obstáculos del viento
const ACELERADO = 60 // el viento se dibuja 60 veces más rápido: a 1 m/s casi no se movería
const ALTO_VIENTO = 6 // m sobre el suelo
const celular = () => matchMedia("(pointer: coarse)").matches
const reducido = () => matchMedia("(prefers-reduced-motion: reduce)").matches

// Coordenadas de Mercator de MapLibre (0 a 1) y metros locales alrededor de un origen: x al
// este, y al norte, z arriba.
const mercator = (lng, lat) => [(180 + lng) / 360,
  (180 - 180 / Math.PI * Math.log(Math.tan(Math.PI / 4 + lat * Math.PI / 360))) / 360]

export function crearLuz(map) {
  const escena = new THREE.Scene()
  const camara = new THREE.Camera()
  const sol = new THREE.DirectionalLight(0xffffff, 1)
  sol.castShadow = true
  const tam = celular() ? 2048 : 4096
  sol.shadow.mapSize.set(tam, tam)
  Object.assign(sol.shadow.camera, {left: -RADIO, right: RADIO, top: RADIO, bottom: -RADIO, near: 1, far: 8000})
  sol.shadow.camera.updateProjectionMatrix()
  sol.shadow.bias = -0.0003
  sol.shadow.normalBias = 0.6
  escena.add(sol, sol.target)
  // Solo oscurece donde hay sombra. Desfase de polígono: la copia cae justo sobre la extrusión
  // de MapLibre y sin él se pelean por la profundidad.
  const sombraEdificios = new THREE.ShadowMaterial({transparent: true, depthWrite: false, side: THREE.DoubleSide,
    polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -8})
  const sombraSuelo = new THREE.ShadowMaterial({transparent: true, depthWrite: false})
  const suelo = new THREE.Mesh(new THREE.PlaneGeometry(2 * RADIO, 2 * RADIO), sombraSuelo)
  suelo.receiveShadow = true
  escena.add(suelo)
  let edificios = null
  let origen = null // {x, y, s, lng, lat}
  let renderer = null
  let sucia = true
  let encendida = false
  const viento = crearViento(escena)

  // Con el sol casi en el horizonte todo el suelo queda en sombra y se vería el borde del plano
  // de 3 km: bajo 6° de elevación, la sombra del suelo se desvanece.
  // Con nubes, la sombra se aclara en la misma proporción: es el promedio de ERA5 de esa hora,
  // y con el 70 % del cielo cubierto el sol pega directo, más o menos, 3 de cada 10 días.
  let opacidadSuelo = 0.42
  let opacidadEdificios = 0.42
  let bajo = 1
  let cielo = 1
  const opacarSuelo = () => {
    sombraSuelo.opacity = opacidadSuelo * bajo * cielo
    sombraEdificios.opacity = opacidadEdificios * cielo
  }
  const tema = oscuro => {
    // En oscuro, negra no se ve sobre el plano: en el suelo va en azul apagado (como en la
    // leyenda); sobre los edificios, claros, sí se ve negra, y azul los tiñe.
    sombraSuelo.color.set(oscuro ? 0x4a5a9c : 0x1d1b2e)
    opacidadSuelo = oscuro ? 0.6 : 0.42
    opacidadEdificios = oscuro ? 0.45 : 0.42
    opacarSuelo()
    sombraEdificios.color.set(oscuro ? 0x000000 : 0x1d1b2e)
    viento.tema(oscuro)
    map.triggerRepaint()
  }

  // Los edificios y los árboles (de huellasAltas) en metros alrededor del centro: muros y azotea
  // de cada uno. Las copas son columnas desde el suelo, como en la sombra de "todo junto"
  // (arboles_relieve.py): tapan el sol pero no al viento, que pasa bajo ellas.
  const ponerEdificios = (huellas, centro, arboles = []) => {
    const [x, y] = mercator(centro.lng, centro.lat)
    origen = {x, y, s: 1 / (40075016.686 * Math.cos(centro.lat * Math.PI / 180)), lng: centro.lng, lat: centro.lat}
    const local = ([lng, lat]) => {
      const [mx, my] = mercator(lng, lat)
      return [(mx - origen.x) / origen.s, (origen.y - my) / origen.s]
    }
    const anillo = r => {
      const p = r.map(local)
      if (p.length > 1 && p[0][0] === p.at(-1)[0] && p[0][1] === p.at(-1)[1]) p.pop()
      return p.length < 3 ? null : p
    }
    const pos = []
    const nor = []
    const anillos = []
    const prisma = (a, rs, obstaculo) => {
      const [fuera, ...huecos] = rs.map(anillo)
      if (!fuera) return
      if (obstaculo) anillos.push(fuera)
      const todos = [fuera, ...huecos.filter(Boolean)]
      for (const p of todos) {
        for (let i = 0; i < p.length; i++) {
          const [x1, y1] = p[i]
          const [x2, y2] = p[(i + 1) % p.length]
          const l = Math.hypot(x2 - x1, y2 - y1) || 1
          const n = [(y2 - y1) / l, -(x2 - x1) / l, 0]
          pos.push(x1, y1, 0, x2, y2, 0, x2, y2, a, x1, y1, 0, x2, y2, a, x1, y1, a)
          for (let k = 0; k < 6; k++) nor.push(...n)
        }
      }
      const v2 = p => p.map(([px, py]) => new THREE.Vector2(px, py))
      const plano = todos.flat()
      for (const t of THREE.ShapeUtils.triangulateShape(v2(fuera), todos.slice(1).map(v2)))
        for (const i of t) { pos.push(plano[i][0], plano[i][1], a); nor.push(0, 0, 1) }
    }
    for (const {a, poligonos} of huellas) for (const rs of poligonos) prisma(a, rs, true)
    for (const {a, poligonos} of arboles) for (const rs of poligonos) prisma(a, rs, false)
    if (edificios) {
      escena.remove(edificios)
      edificios.geometry.dispose()
    }
    const g = new THREE.BufferGeometry()
    g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3))
    g.setAttribute("normal", new THREE.Float32BufferAttribute(nor, 3))
    edificios = new THREE.Mesh(g, sombraEdificios)
    edificios.castShadow = edificios.receiveShadow = true
    edificios.frustumCulled = false
    escena.add(edificios)
    viento.obstaculos(anillos)
    sucia = true
    map.triggerRepaint()
  }

  // nubes: % del cielo cubierto, o nulo si no se sabe (y entonces cielo despejado).
  const ponerSol = ({azimut, elevacion}, nubes = null) => {
    encendida = elevacion > 0
    bajo = Math.min(1, Math.max(0, elevacion / 6))
    cielo = 1 - Math.min(100, Math.max(0, nubes ?? 0)) / 100
    opacarSuelo()
    const az = azimut * Math.PI / 180
    const el = elevacion * Math.PI / 180
    sol.position.set(Math.sin(az) * Math.cos(el) * 4000, Math.cos(az) * Math.cos(el) * 4000, Math.sin(el) * 4000)
    sol.target.position.set(0, 0, 0)
    sol.updateMatrixWorld()
    sol.target.updateMatrixWorld()
    sucia = true
    map.triggerRepaint()
  }

  let antes = 0
  const capa = {
    id: "e3d:luz", type: "custom", renderingMode: "3d",
    onAdd(_map, gl) {
      renderer = new THREE.WebGLRenderer({canvas: map.getCanvas(), context: gl, antialias: true})
      renderer.autoClear = false
      renderer.shadowMap.enabled = true
      renderer.shadowMap.type = THREE.PCFShadowMap
      renderer.shadowMap.autoUpdate = false
      sucia = true
    },
    onRemove() {
      renderer?.dispose()
      renderer = null
    },
    render(_gl, args) {
      if (!renderer || !origen) return
      const m = new THREE.Matrix4().fromArray(args.defaultProjectionData.mainMatrix)
      const l = new THREE.Matrix4().makeTranslation(origen.x, origen.y, 0)
        .scale(new THREE.Vector3(origen.s, -origen.s, origen.s))
      camara.projectionMatrix = m.multiply(l)
      camara.projectionMatrixInverse.copy(camara.projectionMatrix).invert()
      edificios && (edificios.visible = encendida)
      suelo.visible = encendida
      const ahora = performance.now()
      const dt = Math.min(Math.max((ahora - antes) / 1000, 0), 0.1)
      antes = ahora
      const anima = viento.avanzar(reducido() ? 0 : dt)
      renderer.resetState()
      if (sucia) {
        renderer.shadowMap.needsUpdate = true
        sucia = false
      }
      renderer.render(escena, camara)
      if (anima && !document.hidden) map.triggerRepaint()
    },
  }

  let vientoPuesto = null
  const ponerViento = v => {
    const clave = v ? `${v.de}:${v.ms}` : null
    if (clave === vientoPuesto) return
    vientoPuesto = clave
    viento.poner(v)
    map.triggerRepaint()
  }
  return {capa, tema, edificios: ponerEdificios, sol: ponerSol, viento: ponerViento}
}

// Partículas que van con el rumbo de ERA5 y, al tener un edificio enfrente, giran hacia el lado
// libre y luego regresan a su rumbo. Dibujo, no física: el viento de cada calle no se conoce.
function crearViento(escena) {
  const n = celular() ? 1200 : 3000
  const lado = Math.ceil(2 * RADIO_VIENTO / CELDA)
  let ocupado = new Uint8Array(lado * lado)
  const px = new Float32Array(n)
  const py = new Float32Array(n)
  const dx = new Float32Array(n)
  const dy = new Float32Array(n)
  const edad = new Float32Array(n)
  const vida = new Float32Array(n)
  const posiciones = new Float32Array(n * 6)
  const g = new THREE.BufferGeometry()
  g.setAttribute("position", new THREE.BufferAttribute(posiciones, 3))
  const material = new THREE.LineBasicMaterial({transparent: true, opacity: 0.75})
  const lineas = new THREE.LineSegments(g, material)
  lineas.frustumCulled = false
  lineas.visible = false
  escena.add(lineas)
  let base = null // {bx, by, rapidez}

  const celdaDe = (x, y) => {
    const i = Math.floor((x + RADIO_VIENTO) / CELDA)
    const j = Math.floor((y + RADIO_VIENTO) / CELDA)
    return i < 0 || j < 0 || i >= lado || j >= lado ? -1 : j * lado + i
  }
  const libre = (x, y) => {
    const c = celdaDe(x, y)
    return c >= 0 && !ocupado[c]
  }
  const nacer = k => {
    for (let intento = 0; intento < 8; intento++) {
      const x = (Math.random() * 2 - 1) * RADIO_VIENTO
      const y = (Math.random() * 2 - 1) * RADIO_VIENTO
      if (libre(x, y)) {
        px[k] = x; py[k] = y
        break
      }
    }
    dx[k] = base.bx; dy[k] = base.by
    edad[k] = 0
    vida[k] = 3 + Math.random() * 5
  }
  const girar = (x, y, a) => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)]
  const ANGULOS = [25, -25, 50, -50, 75, -75, 100, -100].map(g => g * Math.PI / 180)

  // Rellena la rejilla con cada huella (por renglones, regla par-impar).
  const obstaculos = anillos => {
    ocupado = new Uint8Array(lado * lado)
    for (const p of anillos) {
      let y0 = Infinity, y1 = -Infinity
      for (const [, y] of p) { y0 = Math.min(y0, y); y1 = Math.max(y1, y) }
      for (let j = Math.max(0, Math.floor((y0 + RADIO_VIENTO) / CELDA)); j <= Math.min(lado - 1, Math.floor((y1 + RADIO_VIENTO) / CELDA)); j++) {
        const yc = (j + 0.5) * CELDA - RADIO_VIENTO
        const cortes = []
        for (let i = 0; i < p.length; i++) {
          const [xa, ya] = p[i]
          const [xb, yb] = p[(i + 1) % p.length]
          if ((ya <= yc) !== (yb <= yc)) cortes.push(xa + (yc - ya) / (yb - ya) * (xb - xa))
        }
        cortes.sort((a, b) => a - b)
        for (let c = 0; c + 1 < cortes.length; c += 2) {
          const i0 = Math.max(0, Math.round((cortes[c] + RADIO_VIENTO) / CELDA))
          const i1 = Math.min(lado - 1, Math.round((cortes[c + 1] + RADIO_VIENTO) / CELDA) - 1)
          for (let i = i0; i <= i1; i++) ocupado[j * lado + i] = 1
        }
      }
    }
    if (base) for (let k = 0; k < n; k++) nacer(k)
  }

  // `v`: {de, ms} de ERA5 (de dónde viene, en grados desde el norte) o nulo.
  const poner = v => {
    if (!v) {
      base = null
      lineas.visible = false
      return
    }
    const hacia = (v.de + 180) * Math.PI / 180
    base = {bx: Math.sin(hacia), by: Math.cos(hacia), rapidez: v.ms * ACELERADO}
    for (let k = 0; k < n; k++) {
      nacer(k)
      edad[k] = Math.random() * vida[k]
    }
    lineas.visible = true
    avanzar(0)
  }

  const avanzar = dt => {
    if (!base) return false
    const paso = base.rapidez * dt
    const mira = Math.max(CELDA * 2, base.rapidez * 0.15)
    for (let k = 0; k < n; k++) {
      edad[k] += dt
      if (edad[k] > vida[k]) nacer(k)
      let ux = dx[k], uy = dy[k]
      if (!libre(px[k] + ux * mira, py[k] + uy * mira)) {
        // El lado más cercano a su rumbo primero.
        const giros = ANGULOS.map(a => girar(ux, uy, a))
          .sort((p, q) => (q[0] * base.bx + q[1] * base.by) - (p[0] * base.bx + p[1] * base.by))
        const salida = giros.find(([gx, gy]) => libre(px[k] + gx * mira, py[k] + gy * mira))
        if (salida) [ux, uy] = salida
      } else {
        ux += (base.bx - ux) * 0.06
        uy += (base.by - uy) * 0.06
      }
      const l = Math.hypot(ux, uy) || 1
      dx[k] = ux / l; dy[k] = uy / l
      px[k] += dx[k] * paso
      py[k] += dy[k] * paso
      if (!libre(px[k], py[k])) nacer(k)
      const cola = Math.max(base.rapidez * 0.12, 6)
      posiciones.set([px[k], py[k], ALTO_VIENTO, px[k] - dx[k] * cola, py[k] - dy[k] * cola, ALTO_VIENTO], k * 6)
    }
    g.attributes.position.needsUpdate = true
    return dt > 0 || !reducido()
  }

  const tema = oscuro => material.color.set(oscuro ? 0xdde8ff : 0x1f4e9c)
  return {obstaculos, poner, avanzar, tema}
}
