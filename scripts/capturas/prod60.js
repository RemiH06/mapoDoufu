// Sesión 60 en producción, sin cuenta: la lista de metas por grupos y las diez metas nuevas
// en /mapa, con lo que suma cada una, sus fuentes y los errores de la página. /buscador pide
// cuenta: se revisa con buscador60.js en pruebas.
//   MAPO_URL=https://mapo.remlam.dev node prod60.js <corrida> [clave...]
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const METAS = ["sin_auto", "arboles", "guarderia", "noche", "consultorio", "rentar", "mayores", "biblioteca", "agua", "escuela"];
const ZONA = process.env.ZONA || "zm:14.1.01";

(async () => {
  const dir = carpeta(process.argv[2] || "prod60");
  const metas = process.argv.length > 3 ? process.argv.slice(3) : METAS;
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const abrir = async (ruta, n) => {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => console.log("ERROR", tn, n, String(e)));
      p.on("console", (m) => { if (m.type() === "error") console.log("CONSOLA", tn, n, m.text(), JSON.stringify(m.location())); });
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      return p;
    };
    const lista = await abrir(`/mapa?zona=${ZONA}&ver=meta`, "lista");
    await quieto(lista, 3000);
    const grupos = await lista.locator("#meta_form optgroup").evaluateAll((gs) => gs.map((g) => `${g.label}: ${[...g.children].map((o) => o.text).join(", ")}`));
    console.log(grupos.join("\n") || "SIN GRUPOS");
    await lista.close();

    for (const meta of metas) {
      const t = Date.now();
      const p = await abrir(`/mapa?zona=${ZONA}&meta=${meta}&ver=meta`, meta);
      const suma = await p.locator(".meta-suma").innerText({ timeout: 60000 }).catch(() => "SIN SUMA");
      const s = ((Date.now() - t) / 1000).toFixed(1);
      await quieto(p, 5000);
      const criterios = await p.locator(".meta-criterios > li").evaluateAll((ls) => ls.map((l) => l.innerText.replace(/\s+/g, " ").replace(" Resaltar", "")));
      const avisos = await p.locator("#flash-error, .meta-aviso").allInnerTexts().catch(() => []);
      console.log(`\n${meta} ${tn} (${s} s): ${suma}\n  ${criterios.join("\n  ")}${avisos.length ? "\n  AVISO " + avisos.join(" | ") : ""}`);
      await p.screenshot({ path: path.join(dir, `${meta}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  await browser.close();
})();
