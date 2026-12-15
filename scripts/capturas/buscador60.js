// Sesión 60: las preguntas nuevas de /buscador (ordenar, comparar, colonia, otro estado,
// metas) y las diez metas nuevas de /mapa. Junta en textos.md lo que contesta cada una,
// su enlace y los errores de la página.
//
//   node buscador60.js <corrida> [preguntas|metas [clave...]|texto <pregunta>]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const PREGUNTAS = {
  delincuencia: "¿en qué municipios hay mayor delincuencia per cápita?",
  descargas: "¿en qué colonias de la ZMG hay más descargas de agua?",
  condiciones: "municipios con más de 50 mil habitantes y menos robos",
  comparar: "compara Zapopan, Guadalajara y Tlaquepaque",
  colonia: "¿cuántas cafeterías hay en la colonia Americana de Guadalajara?",
  repetidas: "¿cuántas farmacias hay en Chapalita?",
  giro: "¿en qué colonias de Zapopan hay más farmacias?",
  oaxaca: "¿en qué municipios de Oaxaca llueve más?",
  seguro: "¿cuál es el municipio más seguro de Jalisco?",
  arboles: "¿dónde plantar árboles en Zapopan?",
  guarderia: "¿dónde pongo una guardería en Tonalá?",
  cerraron: "¿cuántas farmacias cerraron en Zapopan?",
};
const METAS = ["sin_auto", "arboles", "guarderia", "noche", "consultorio", "rentar", "mayores", "biblioteca", "agua", "escuela"];

(async () => {
  const dir = carpeta(process.argv[2] || "buscador60");
  const cual = process.argv[3] || "preguntas";
  const preguntas = cual === "texto" ? { libre: process.argv.slice(4).join(" ") } : PREGUNTAS;
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => textos.push(`## error ${tn} ${modo}: ${e.stack || e}`));
    const foto = (nombre) => p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });

    if (cual === "metas") {
      for (const meta of process.argv.length > 4 ? process.argv.slice(4) : METAS) {
        await p.goto(`${BASE}/mapa?zona=zm:14.1.01&meta=${meta}&ver=meta`);
        await conectado(p);
        await p.locator(".meta-suma").waitFor({ timeout: 120000 }).catch(() => textos.push(`## sin suma: ${meta}`));
        await quieto(p, 6000);
        await foto(`meta-${meta}`);
        textos.push(`## ${meta}: criterios\n` + await p.locator(".meta-criterios").innerText().catch(() => ""));
        textos.push(`## ${meta} ${tn} ${modo}\n` + await p.locator(".meta-suma").innerText().catch(() => ""));
      }
      await p.close();
      return;
    }

    await p.goto(`${BASE}/buscador`);
    await conectado(p);
    await quieto(p, 1500);
    if (cual !== "texto") await foto("vacio");
    for (const [nombre, texto] of Object.entries(preguntas)) {
      await p.goto(`${BASE}/buscador?q=${encodeURIComponent(texto)}`);
      await conectado(p);
      await Promise.race([
        p.locator("#respuesta").waitFor({ timeout: 25000 }),
        p.locator("#abrir-meta, .opciones-colonia, .pregunta .avisos").first().waitFor({ timeout: 25000 })
          .then(() => quieto(p, 4000)),
      ]).catch(() => textos.push(`## sin respuesta: ${nombre}`));
      await quieto(p, 3500);
      await foto(nombre);
      const r = await p.locator("#respuesta").innerText({ timeout: 500 }).catch(() => "(sin respuesta)");
      const q = await p.locator("#pregunta").innerText().catch(() => "");
      textos.push(`## ${nombre} ${tn} ${modo}\n${p.url()}\n\n${tn === "escritorio" ? q.slice(0, 900) : ""}\n---\n${r.slice(0, 1500)}`);
    }
    await p.close();
  });
  fs.writeFileSync(path.join(dir, `textos-${cual}.md`), textos.join("\n\n") + "\n");
  await browser.close();
})();
