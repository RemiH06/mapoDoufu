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
const CELDA = 4 // m de la rejilla de obstáculos del viento
const ACELERADO = 60 // de cerca, el viento va 60 veces más rápido: a 1 m/s casi no se movería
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
  let opacidadSuelo = 0.42
  let opacidadEdificios = 0.42
  let bajo = 1
  const opacarSuelo = () => {
    sombraSuelo.opacity = opacidadSuelo * bajo
    sombraEdificios.opacity = opacidadEdificios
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
    if (origen) viento.mover((x - origen.x) / origen.s, (origen.y - y) / origen.s)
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

  // La nubosidad de ERA5 solo va en la leyenda (sesión 55): aclarar la sombra casi no se notaba.
  const ponerSol = ({azimut, elevacion}) => {
    encendida = elevacion > 0
    bajo = Math.min(1, Math.max(0, elevacion / 6))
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

  const centroLocal = () => {
    const {lng, lat} = map.getCenter()
    const [x, y] = mercator(lng, lat)
    return [(x - origen.x) / origen.s, (origen.y - y) / origen.s]
  }
  // Metros del centro a la orilla de lo que se ve; inclinado, el plano llega más lejos.
  const alcanceVisto = () => {
    const {clientWidth: w, clientHeight: h} = map.getContainer()
    const metros = 40075016.686 * Math.cos(map.getCenter().lat * Math.PI / 180) / (512 * 2 ** map.getZoom())
    return Math.hypot(w, h) / 2 * metros * (1 + map.getPitch() / 75)
  }
  // La sombra y la rejilla del viento salen de las huellas alrededor del origen: si el centro se
  // fue de ahí, hay que rehacerlas aunque no llegue ningún mosaico nuevo.
  const lejos = () => !origen || Math.hypot(...centroLocal()) > RADIO / 4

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
      viento.ver(...centroLocal(), alcanceVisto())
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
  return {capa, tema, edificios: ponerEdificios, sol: ponerSol, viento: ponerViento, lejos}
}

// Partículas que cubren lo que se ve del plano y lo siguen al moverlo, todas con el rumbo de la
// zona (ERA5 da uno por zona y hora). De lejos van más rápido, para que se muevan lo mismo en la
// pantalla. Cerca, al tener un edificio enfrente giran hacia el lado más libre y luego regresan a
// su rumbo. Dibujo, no física: el viento de cada calle no se conoce. Van en los metros locales de
// la sombra; `cx, cy` es el centro del plano ahí y `alcance`, hasta dónde se reparten.
function crearViento(escena) {
  const n = celular() ? 1500 : 4000
  const lado = Math.ceil(2 * RADIO / CELDA)
  let ocupado = new Uint8Array(lado * lado)
  const px = new Float32Array(n)
  const py = new Float32Array(n)
  const dx = new Float32Array(n)
  const dy = new Float32Array(n)
  const edad = new Float32Array(n)
  const vida = new Float32Array(n)
  const posiciones = new Float32Array(n * 6)
  const colores = new Float32Array(n * 8).fill(1)
  const g = new THREE.BufferGeometry()
  g.setAttribute("position", new THREE.BufferAttribute(posiciones, 3))
  g.setAttribute("color", new THREE.BufferAttribute(colores, 4))
  const material = new THREE.LineBasicMaterial({transparent: true, opacity: 0.95, vertexColors: true, depthWrite: false})
  const lineas = new THREE.LineSegments(g, material)
  lineas.frustumCulled = false
  lineas.visible = false
  escena.add(lineas)
  let base = null // {bx, by, rapidez}
  let cx = 0, cy = 0, alcance = 1000
  let entreCasas = false

  // Fuera de la rejilla no hay huellas leídas: nada que esquivar.
  const libre = (x, y) => {
    const i = Math.floor((x + RADIO) / CELDA)
    const j = Math.floor((y + RADIO) / CELDA)
    return i < 0 || j < 0 || i >= lado || j >= lado || !ocupado[j * lado + i]
  }
  // Más juntas hacia el centro, que es lo que se mira.
  const nacer = k => {
    for (let intento = 0; intento < 8; intento++) {
      const r = alcance * Math.random() ** 0.7
      const a = Math.random() * 2 * Math.PI
      px[k] = cx + r * Math.cos(a)
      py[k] = cy + r * Math.sin(a)
      if (libre(px[k], py[k])) break
    }
    dx[k] = base.bx; dy[k] = base.by
    edad[k] = 0
    vida[k] = 3 + Math.random() * 5
  }
  const sembrar = () => {
    for (let k = 0; k < n; k++) {
      nacer(k)
      edad[k] = Math.random() * vida[k]
    }
  }
  const girar = (x, y, a) => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)]
  const ANGULOS = [25, -25, 50, -50, 75, -75, 100, -100].map(g => g * Math.PI / 180)

  // Rellena la rejilla con cada huella (por renglones, regla par-impar). Las que queden dentro
  // de un edificio vuelven a nacer en el siguiente paso.
  const obstaculos = anillos => {
    ocupado = new Uint8Array(lado * lado)
    entreCasas = anillos.length > 0
    for (const p of anillos) {
      let y0 = Infinity, y1 = -Infinity
      for (const [, y] of p) { y0 = Math.min(y0, y); y1 = Math.max(y1, y) }
      for (let j = Math.max(0, Math.floor((y0 + RADIO) / CELDA)); j <= Math.min(lado - 1, Math.floor((y1 + RADIO) / CELDA)); j++) {
        const yc = (j + 0.5) * CELDA - RADIO
        const cortes = []
        for (let i = 0; i < p.length; i++) {
          const [xa, ya] = p[i]
          const [xb, yb] = p[(i + 1) % p.length]
          if ((ya <= yc) !== (yb <= yc)) cortes.push(xa + (yc - ya) / (yb - ya) * (xb - xa))
        }
        cortes.sort((a, b) => a - b)
        for (let c = 0; c + 1 < cortes.length; c += 2) {
          const i0 = Math.max(0, Math.round((cortes[c] + RADIO) / CELDA))
          const i1 = Math.min(lado - 1, Math.round((cortes[c + 1] + RADIO) / CELDA) - 1)
          for (let i = i0; i <= i1; i++) ocupado[j * lado + i] = 1
        }
      }
    }
  }

  // Otro origen de los metros locales: las partículas se quedan donde estaban en el plano.
  const mover = (x, y) => {
    for (let k = 0; k < n; k++) { px[k] -= x; py[k] -= y }
    cx -= x
    cy -= y
  }

  // Cada cuadro: dónde está el centro y cuánto se ve. Con otro zoom se reparten de nuevo.
  const ver = (x, y, radio) => {
    cx = x
    cy = y
    const otro = radio > alcance * 1.25 || radio < alcance / 1.25
    if (otro || !base) alcance = radio
    if (otro && base) sembrar()
  }

  // `v`: {de, ms} de ERA5 (de dónde viene, en grados desde el norte) o nulo.
  const poner = v => {
    lineas.visible = !!v
    if (!v) {
      base = null
      return
    }
    const hacia = (v.de + 180) * Math.PI / 180
    base = {bx: Math.sin(hacia), by: Math.cos(hacia), rapidez: v.ms * ACELERADO}
    sembrar()
    avanzar(0)
  }

  const avanzar = dt => {
    if (!base) return false
    const escala = Math.max(1, alcance / 1000)
    const rapidez = base.rapidez * escala
    const paso = rapidez * dt
    const mira = Math.max(CELDA * 2, rapidez * 0.15)
    const cola = Math.max(rapidez * 0.12, alcance * 0.016)
    // Sin huellas que esquivar (de lejos), por encima de las azoteas, que las taparían.
    const alto = entreCasas ? ALTO_VIENTO : 25 * escala
    for (let k = 0; k < n; k++) {
      edad[k] += dt
      if (edad[k] > vida[k] || Math.hypot(px[k] - cx, py[k] - cy) > alcance) nacer(k)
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
      posiciones.set([px[k], py[k], alto, px[k] - dx[k] * cola, py[k] - dy[k] * cola, alto], k * 6)
      // Se desvanecen hacia la orilla, para que no se vea un corte, y al nacer y al morir.
      const orilla = Math.min(1, 4 * Math.max(0, 1 - Math.hypot(px[k] - cx, py[k] - cy) / alcance))
      // Quietas (movimiento reducido) no envejecen: sin esto, las recién nacidas no se verían.
      const brote = dt > 0 ? Math.min(1, edad[k] / 0.4, Math.max(0, vida[k] - edad[k]) / 0.4) : 1
      const alfa = orilla * brote
      colores[k * 8 + 3] = alfa
      colores[k * 8 + 7] = alfa * 0.15
    }
    g.attributes.position.needsUpdate = true
    g.attributes.color.needsUpdate = true
    return dt > 0 || !reducido()
  }

  const tema = oscuro => material.color.set(oscuro ? 0xdde8ff : 0x1f4e9c)
  return {obstaculos, mover, ver, poner, avanzar, tema}
}
