// Sesión 62: cuánto tarda en salir la leyenda del calor por manzana en cada municipio, sin cuenta,
// y una captura de cada uno. Sirve contra producción para comprobar que cargar más lugares no frena.
//
//   node abre62.js <corrida> 14039,14022,04003
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, carpeta } = require("./comun");

const MUNS = (process.argv[3] || "14039,14022").split(",");

(async () => {
  const dir = carpeta(process.argv[2] || "abre62");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  for (const mun of MUNS) {
    const tiempos = [];
    for (let i = 0; i < 3; i++) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => console.log("ERROR", mun, e.message));
      const t0 = Date.now();
      await p.goto(`${BASE}/mapa?zona=mun:${mun}&ver=calle&calle=temperatura`, { timeout: 180000 });
      await conectado(p);
      await p.locator("#cinta-calle .cinta-clases").first().waitFor({ timeout: 180000 });
      tiempos.push(((Date.now() - t0) / 1000).toFixed(1));
      if (i === 2) {
        await quieto(p, 3000);
        await p.screenshot({ path: path.join(dir, `${mun}.png`) });
      }
      await p.close();
    }
    console.log(mun, "segundos:", tiempos.join(" "));
  }
  await browser.close();
})();
