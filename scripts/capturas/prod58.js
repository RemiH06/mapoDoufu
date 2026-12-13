// Sesión 58 en producción, sin cuenta: dos alcances en /mapa, uno muy corto, con el
// tope de acercamiento nuevo. /buscador pide cuenta: se revisa con puntos58.js en pruebas.
//   MAPO_URL=https://mapo.remlam.dev node prod58.js <corrida>
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "prod58");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    for (const [n, alcance] of [["corto", "20.6865,-103.43859,2"], ["dos", "20.6865,-103.43859,5;20.6767,-103.3475,10"]]) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => console.log("ERROR", tn, n, String(e)));
      p.on("console", (m) => { if (m.type() === "error") console.log("CONSOLA", tn, n, m.text(), JSON.stringify(m.location())) });
      await p.goto(`${BASE}/mapa?zona=mun:14120&alcance=${encodeURIComponent(alcance)}`, { timeout: 120000 });
      await conectado(p);
      await quieto(p, 10000);
      await p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  await browser.close();
  console.log(dir);
})();
